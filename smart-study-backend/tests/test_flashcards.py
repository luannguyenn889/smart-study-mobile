from __future__ import annotations

import os
from datetime import datetime, timezone

os.environ["DATABASE_URL"] = "sqlite:///./test_smart_study.db"
os.environ["LLM_PROVIDER"] = "none"

import pytest
from fastapi.testclient import TestClient

from app.core.database import Base, SessionLocal, engine
from app.main import app
from app.models.document import Document, DocumentChunk, DocumentStatus
from app.services.flashcards import flashcard_service as fc_module
from app.services.rag.llm_client import LLMError


class _FakeFlashcardLLM:
    def __init__(self, response: str | Exception) -> None:
        self._response = response
        self.last_user_prompt: str | None = None

    async def generate(self, system_prompt: str, user_prompt: str, **kwargs) -> str:
        self.last_user_prompt = user_prompt
        if isinstance(self._response, Exception):
            raise self._response
        return self._response


@pytest.fixture()
def client():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as c:
        yield c


def _register_and_login(client: TestClient, email: str, name: str) -> tuple[dict[str, str], str]:
    reg = client.post(
        "/api/v1/auth/register",
        json={"email": email, "full_name": name, "password": "secret123"},
    )
    assert reg.status_code == 201
    user_id = reg.json()["id"]
    login = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "secret123"},
    )
    assert login.status_code == 200
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
    return headers, user_id


def _seed_document_with_chunk(
    user_id: str,
    course_id: str,
    filename: str,
    doc_status: DocumentStatus,
    page: int = 12,
    content: str = "Encapsulation hides internal fields behind private modifiers and public getters.",
) -> str:
    db = SessionLocal()
    try:
        doc = Document(
            user_id=user_id,
            course_id=course_id,
            filename=filename,
            storage_path=f"/tmp/{filename}",
            file_size_bytes=1024,
            page_count=20,
            chunk_count=1,
            status=doc_status,
        )
        db.add(doc)
        db.flush()
        db.add(
            DocumentChunk(
                document_id=doc.id,
                page_number=page,
                chunk_index=0,
                content=content,
            )
        )
        db.commit()
        return doc.id
    finally:
        db.close()


def test_flashcards_generate_range_ready_filter_503_and_sm2_review(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
):
    headers_a, user_a = _register_and_login(client, "fc_a@example.com", "Student A")
    headers_b, _user_b = _register_and_login(client, "fc_b@example.com", "Student B")

    course_resp = client.post(
        "/api/v1/courses",
        headers=headers_a,
        json={"name": "Java OOP", "description": "OOP basics"},
    )
    assert course_resp.status_code == 201
    course_id = course_resp.json()["id"]

    # 1. Out-of-range num_cards (<1 or >20) must be rejected (422)
    bad_low = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "num_cards": 0},
    )
    assert bad_low.status_code == 422

    bad_high = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "num_cards": 21},
    )
    assert bad_high.status_code == 422

    # 2. Non-READY document must NOT be used to generate flashcards (400)
    processing_doc_id = _seed_document_with_chunk(
        user_a, course_id, "processing.pdf", DocumentStatus.PROCESSING, page=5
    )
    not_ready = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "document_ids": [processing_doc_id], "num_cards": 2},
    )
    assert not_ready.status_code == 400

    # 3. Seed READY document; when LLM fails or returns invalid JSON -> 503 and 0 cards saved
    ready_doc_id = _seed_document_with_chunk(
        user_a, course_id, "java_oop.pdf", DocumentStatus.READY, page=28
    )
    monkeypatch.setattr(
        fc_module,
        "LLMClient",
        lambda: _FakeFlashcardLLM(LLMError("Provider unavailable")),
    )
    err_503 = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "document_ids": [ready_doc_id], "num_cards": 2},
    )
    assert err_503.status_code == 503
    assert client.get("/api/v1/flashcards/review", headers=headers_a).json() == []

    # Invalid/blank card payload also returns 503 without persisting blank cards
    monkeypatch.setattr(
        fc_module,
        "LLMClient",
        lambda: _FakeFlashcardLLM('[{"front": " ", "back": "", "chunk_ref": 0}]'),
    )
    blank_503 = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "document_ids": [ready_doc_id], "num_cards": 1},
    )
    assert blank_503.status_code == 503
    assert client.get("/api/v1/flashcards/review", headers=headers_a).json() == []

    # 4. Valid generation from READY source succeeds (201) and attaches source_document_id + source_page
    valid_json = (
        '[{"front": "Encapsulation là gì?", "back": "Ẩn dữ liệu với private.", "chunk_ref": 0},'
        ' {"front": "Getter dùng để làm gì?", "back": "Đọc thuộc tính private.", "chunk_ref": 0}]'
    )
    monkeypatch.setattr(fc_module, "LLMClient", lambda: _FakeFlashcardLLM(valid_json))
    gen = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={"course_id": course_id, "document_ids": [ready_doc_id], "num_cards": 2},
    )
    assert gen.status_code == 201
    cards = gen.json()
    assert len(cards) == 2
    assert cards[0]["source_document_id"] == ready_doc_id
    assert cards[0]["source_page"] == 28

    # 5. GET /review returns due cards for user A only (isolated from user B)
    due_a = client.get(f"/api/v1/flashcards/review?course_id={course_id}", headers=headers_a)
    assert due_a.status_code == 200
    assert len(due_a.json()) == 2

    due_b = client.get("/api/v1/flashcards/review", headers=headers_b)
    assert due_b.status_code == 200
    assert due_b.json() == []

    # 6. Cross-user review is blocked with 404
    card_id_1 = cards[0]["id"]
    card_id_2 = cards[1]["id"]
    idor = client.post(
        f"/api/v1/flashcards/{card_id_1}/review",
        headers=headers_b,
        json={"rating": "good"},
    )
    assert idor.status_code == 404

    # 7. SM-2 review updates schedule for all ratings (again -> +10m, easy -> +4d)
    now = datetime.now(timezone.utc)
    rev_again = client.post(
        f"/api/v1/flashcards/{card_id_1}/review",
        headers=headers_a,
        json={"rating": "again"},
    )
    assert rev_again.status_code == 200
    data_again = rev_again.json()
    assert data_again["repetitions"] == 0
    assert data_again["ease_factor"] == 2.3
    parsed_next = datetime.fromisoformat(data_again["next_review_at"].replace("Z", "+00:00"))
    if parsed_next.tzinfo is None:
        parsed_next = parsed_next.replace(tzinfo=timezone.utc)
    assert parsed_next > now

    rev_easy = client.post(
        f"/api/v1/flashcards/{card_id_2}/review",
        headers=headers_a,
        json={"rating": "easy"},
    )
    assert rev_easy.status_code == 200
    data_easy = rev_easy.json()
    assert data_easy["repetitions"] == 1
    assert data_easy["interval_days"] == 4
    assert data_easy["ease_factor"] == 2.65

    # 8. Optional topic focuses retrieval & LLM prompt on requested topic
    topic_llm = _FakeFlashcardLLM(
        '[{"front": "Encapsulation dùng từ khóa nào?", "back": "private", "chunk_ref": 0}]'
    )
    monkeypatch.setattr(fc_module, "LLMClient", lambda: topic_llm)
    topic_gen = client.post(
        "/api/v1/flashcards/generate",
        headers=headers_a,
        json={
            "course_id": course_id,
            "document_ids": [ready_doc_id],
            "num_cards": 1,
            "topic": "Encapsulation",
        },
    )
    assert topic_gen.status_code == 201
    assert len(topic_gen.json()) == 1
    assert topic_llm.last_user_prompt is not None
    assert "focused on 'Encapsulation'" in topic_llm.last_user_prompt
