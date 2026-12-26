from __future__ import annotations

import asyncio
import hashlib
import json
import math
import os
from pathlib import Path

os.environ["DATABASE_URL"] = "sqlite:///./test_quiz_service.db"
os.environ["LLM_PROVIDER"] = "none"

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app.core import vector_store as vs_module
from app.core.database import Base, SessionLocal, engine
from app.main import app
from app.models.course import Course
from app.models.document import Document, DocumentChunk, DocumentStatus
from app.models.quiz import Quiz
from app.models.user import User
from app.services.documents.embedder import set_embedder
from app.services.quiz.quiz_service import QuizService, _sample_evenly
from app.services.rag.llm_client import LLMError


class _StubEmbedder:
    dim = 16

    def _vec(self, text: str) -> list[float]:
        digest = hashlib.sha256(text.lower().encode("utf-8")).digest()
        raw = [((b / 255.0) * 2.0 - 1.0) for b in digest[: self.dim]]
        norm = math.sqrt(sum(x * x for x in raw)) or 1.0
        return [x / norm for x in raw]

    def embed_texts(self, texts: list[str]) -> list[list[float]]:
        return [self._vec(t) for t in texts]

    def embed_query(self, text: str) -> list[float]:
        return self._vec(text)


class _StubLLM:
    def __init__(self, response: str | None = None, error: Exception | None = None):
        self.response = response
        self.error = error
        self.last_user_prompt = ""

    async def generate(self, system_prompt: str, user_prompt: str) -> str:
        self.last_user_prompt = user_prompt
        if self.error is not None:
            raise self.error
        return self.response or "[]"


@pytest.fixture()
def db_session(tmp_path: Path):
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    vs_module._vector_store = vs_module.ChromaVectorStore(
        persist_dir=str(tmp_path / "chroma"),
        collection_name="test_quiz_chunks",
    )
    set_embedder(_StubEmbedder())
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()
        set_embedder(None)
        vs_module._vector_store = None


def _seed_user_and_course(db, email: str = "quiz_user@example.com"):
    user = User(email=email, full_name="Quiz Tester", hashed_password="hashed-password")
    db.add(user)
    db.flush()
    course = Course(user_id=user.id, name="Java OOP", description="OOP Course")
    db.add(course)
    db.commit()
    db.refresh(user)
    db.refresh(course)
    return user, course


def _add_document(
    db,
    user_id: str,
    course_id: str,
    filename: str,
    status: DocumentStatus,
    pages: list[int],
):
    doc = Document(
        user_id=user_id,
        course_id=course_id,
        filename=filename,
        storage_path=f"/tmp/{filename}",
        file_size_bytes=1024,
        page_count=len(pages),
        chunk_count=len(pages),
        status=status,
    )
    db.add(doc)
    db.flush()
    embedder = _StubEmbedder()
    chunks = []
    for idx, page in enumerate(pages):
        content = f"Content for {filename} page {page} polymorphism"
        ch = DocumentChunk(
            document_id=doc.id,
            page_number=page,
            chunk_index=idx,
            content=content,
        )
        db.add(ch)
        chunks.append(ch)
    db.commit()
    db.refresh(doc)
    if chunks:
        vs_module.get_vector_store().upsert_chunks(
            ids=[c.id for c in chunks],
            documents=[c.content for c in chunks],
            embeddings=embedder.embed_texts([c.content for c in chunks]),
            metadatas=[
                {
                    "user_id": user_id,
                    "course_id": course_id,
                    "document_id": doc.id,
                    "document_name": doc.filename,
                    "page_number": c.page_number,
                    "chunk_index": c.chunk_index,
                }
                for c in chunks
            ],
        )
    return doc


def _build_valid_questions(count: int, chunk_ref: int = 0) -> str:
    items = [
        {
            "prompt": f"Question {i + 1}?",
            "options": ["A", "B", "C", "D"],
            "correct_index": i % 4,
            "explanation": f"Explanation {i + 1}",
            "topic": "Polymorphism",
            "chunk_ref": chunk_ref,
        }
        for i in range(count)
    ]
    return json.dumps(items)


def test_sample_evenly_covers_start_middle_and_end():
    items = list(range(1, 21))
    sampled = _sample_evenly(items, 6)
    assert len(sampled) == 6
    assert sampled[0] == 1
    assert sampled[-1] == 20
    assert len(set(sampled)) == 6


def test_generate_quiz_rejects_non_ready_documents_with_and_without_topic(db_session):
    user, course = _seed_user_and_course(db_session)
    _add_document(db_session, user.id, course.id, "uploaded.pdf", DocumentStatus.UPLOADED, [1])
    _add_document(db_session, user.id, course.id, "processing.pdf", DocumentStatus.PROCESSING, [2])
    _add_document(db_session, user.id, course.id, "failed.pdf", DocumentStatus.FAILED, [3])

    svc = QuizService(db_session, llm_client=_StubLLM(_build_valid_questions(2)))

    with pytest.raises(HTTPException) as exc_no_topic:
        asyncio.run(svc.generate_quiz(user_id=user.id, course_id=course.id, num_questions=2))
    assert exc_no_topic.value.status_code == 400

    with pytest.raises(HTTPException) as exc_topic:
        asyncio.run(
            svc.generate_quiz(
                user_id=user.id,
                course_id=course.id,
                num_questions=2,
                topic="polymorphism",
            )
        )
    assert exc_topic.value.status_code == 400
    assert db_session.query(Quiz).count() == 0


def test_generate_quiz_filters_only_ready_docs_with_topic(db_session):
    user, course = _seed_user_and_course(db_session)
    _add_document(db_session, user.id, course.id, "not_ready.pdf", DocumentStatus.PROCESSING, [1])
    ready_doc = _add_document(
        db_session, user.id, course.id, "ready_book.pdf", DocumentStatus.READY, [10]
    )

    llm = _StubLLM(_build_valid_questions(2, chunk_ref=0))
    svc = QuizService(db_session, llm_client=llm)
    quiz = asyncio.run(
        svc.generate_quiz(
            user_id=user.id,
            course_id=course.id,
            num_questions=2,
            topic="polymorphism",
        )
    )
    assert len(quiz.questions) == 2
    assert "not_ready.pdf" not in llm.last_user_prompt
    assert "ready_book.pdf" in llm.last_user_prompt
    assert all(q.source_document_id == ready_doc.id for q in quiz.questions)


def test_generate_quiz_without_topic_samples_evenly_across_pages(db_session):
    user, course = _seed_user_and_course(db_session)
    _add_document(
        db_session,
        user.id,
        course.id,
        "big_book.pdf",
        DocumentStatus.READY,
        list(range(1, 31)),
    )

    llm = _StubLLM(_build_valid_questions(3, chunk_ref=0))
    svc = QuizService(db_session, llm_client=llm)
    asyncio.run(svc.generate_quiz(user_id=user.id, course_id=course.id, num_questions=3))

    assert "Page 1]" in llm.last_user_prompt
    assert "Page 30]" in llm.last_user_prompt


def test_generate_quiz_zero_valid_questions_returns_503_without_empty_quiz(db_session):
    user, course = _seed_user_and_course(db_session)
    _add_document(db_session, user.id, course.id, "ready.pdf", DocumentStatus.READY, [1, 2])

    bad_payload = json.dumps(
        [
            {"prompt": "Only two options?", "options": ["A", "B"], "correct_index": 0},
            {"prompt": "", "options": ["A", "B", "C", "D"], "correct_index": 0},
        ]
    )
    svc = QuizService(db_session, llm_client=_StubLLM(bad_payload))

    with pytest.raises(HTTPException) as exc:
        asyncio.run(svc.generate_quiz(user_id=user.id, course_id=course.id, num_questions=2))

    assert exc.value.status_code == 503
    assert db_session.query(Quiz).count() == 0


def test_generate_quiz_llm_error_returns_503_without_saving(db_session):
    user, course = _seed_user_and_course(db_session)
    _add_document(db_session, user.id, course.id, "ready.pdf", DocumentStatus.READY, [1])

    svc = QuizService(db_session, llm_client=_StubLLM(error=LLMError("timeout")))

    with pytest.raises(HTTPException) as exc:
        asyncio.run(svc.generate_quiz(user_id=user.id, course_id=course.id, num_questions=1))

    assert exc.value.status_code == 503
    assert db_session.query(Quiz).count() == 0


def test_generate_quiz_bounds_1_and_20_and_submit_grading(db_session):
    user, course = _seed_user_and_course(db_session)
    other_user, _ = _seed_user_and_course(db_session, email="other@example.com")
    ready_doc = _add_document(
        db_session, user.id, course.id, "oop.pdf", DocumentStatus.READY, [5, 12, 20]
    )

    svc_1 = QuizService(db_session, llm_client=_StubLLM(_build_valid_questions(1)))
    q1 = asyncio.run(svc_1.generate_quiz(user_id=user.id, course_id=course.id, num_questions=1))
    assert len(q1.questions) == 1

    svc_20 = QuizService(db_session, llm_client=_StubLLM(_build_valid_questions(20)))
    q20 = asyncio.run(svc_20.generate_quiz(user_id=user.id, course_id=course.id, num_questions=20))
    assert len(q20.questions) == 20

    svc_5 = QuizService(db_session, llm_client=_StubLLM(_build_valid_questions(5)))
    q5 = asyncio.run(svc_5.generate_quiz(user_id=user.id, course_id=course.id, num_questions=5))

    answers = [
        {"question_id": q.id, "selected_index": q.correct_index if idx < 4 else (q.correct_index + 1) % 4}
        for idx, q in enumerate(q5.questions)
    ]
    from app.schemas.quiz import QuizSubmitAnswer

    result = svc_5.submit_quiz(
        user_id=user.id,
        quiz_id=q5.id,
        answers=[QuizSubmitAnswer(**a) for a in answers],
    )
    assert result.score == 80.0
    assert result.correct_count == 4
    assert result.total_questions == 5
    assert all(r.source_document_id == ready_doc.id for r in result.review)

    with pytest.raises(HTTPException) as exc_other:
        svc_5.submit_quiz(
            user_id=other_user.id,
            quiz_id=q5.id,
            answers=[QuizSubmitAnswer(**a) for a in answers],
        )
    assert exc_other.value.status_code == 404


def test_quiz_api_schema_rejects_out_of_range_num_questions(db_session):
    with TestClient(app) as client:
        reg = client.post(
            "/api/v1/auth/register",
            json={"email": "api@example.com", "full_name": "Api User", "password": "secret123"},
        )
        assert reg.status_code == 201
        login = client.post(
            "/api/v1/auth/login",
            json={"email": "api@example.com", "password": "secret123"},
        )
        headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

        for invalid_count in (0, 21):
            resp = client.post(
                "/api/v1/quizzes/generate",
                headers=headers,
                json={"course_id": "any", "num_questions": invalid_count},
            )
            assert resp.status_code == 422


def test_extract_json_array_handles_brackets_and_code_tokens():
    from app.services.quiz.quiz_service import _extract_json_array

    raw = (
        "Dựa trên [Chunk 0] với mảng int[] trong Java, đây là câu hỏi:\n"
        '[{"prompt": "Khai báo mảng int[] nào đúng?", '
        '"options": ["int[] a = new int[3];", "int a = [];", "array a;", "list a;"], '
        '"correct_index": 0, "explanation": "Cú pháp chuẩn Java.", "chunk_ref": 0}]'
    )
    parsed = _extract_json_array(raw)
    assert len(parsed) == 1
    assert "int[]" in parsed[0]["prompt"]


def test_parse_valid_questions_dedupes_shuffles_and_fills_explanation():
    import random
    from app.services.quiz.quiz_service import _parse_valid_questions

    chunks_meta = [
        {"document_id": "d1", "document_name": "oop.pdf", "page": 7, "content": "Nội dung OOP"}
    ]
    parsed = [
        # Duplicate options -> rejected
        {
            "prompt": "Câu bị trùng đáp án?",
            "options": ["OOP", "oop ", "Functional", "Procedural"],
            "correct_index": 0,
            "explanation": "Giải thích",
            "chunk_ref": 0,
        },
        # Valid question with empty explanation -> accepted, shuffled, fallback explanation
        {
            "prompt": "Tính đóng gói (Encapsulation) là gì?",
            "options": ["Ẩn dữ liệu nội bộ", "Kế thừa lớp cha", "Đa hình lúc chạy", "Biên dịch JIT"],
            "correct_index": 0,
            "explanation": "",
            "chunk_ref": 0,
        },
        # Duplicate prompt -> rejected
        {
            "prompt": "  tính đóng gói (encapsulation) là gì? ",
            "options": ["A", "B", "C", "D"],
            "correct_index": 1,
            "explanation": "Trùng câu hỏi",
            "chunk_ref": 0,
        },
    ]

    valid = _parse_valid_questions(
        parsed=parsed,
        chunks_meta=chunks_meta,
        num_questions=5,
        default_topic="OOP",
        rng=random.Random(42),
    )
    assert len(valid) == 1
    q = valid[0]
    assert q["options"][q["correct_index"]] == "Ẩn dữ liệu nội bộ"
    assert "oop.pdf" in q["explanation"]
    assert "trang 7" in q["explanation"]


def test_filter_noise_rows_skips_toc_cover_and_references():
    from types import SimpleNamespace
    from app.services.quiz.quiz_service import _filter_noise_rows

    rows = [
        (SimpleNamespace(page_number=1, content="ISBN 978-0-123456-78-9 All rights reserved Copyright © 2025 Nhà xuất bản Giáo dục Việt Nam"), "d"),
        (SimpleNamespace(page_number=2, content="Mục lục\nChương 1 ........ 5\nChương 2 ........ 15\nChương 3 ........ 30"), "d"),
        (SimpleNamespace(page_number=5, content="Tính đa hình trong lập trình hướng đối tượng cho phép một giao diện duy nhất biểu diễn nhiều hành vi khác nhau ở thời điểm chạy."), "d"),
        (SimpleNamespace(page_number=10, content="Tài liệu tham khảo\n[1] Gamma et al. Design Patterns, 1994. [2] Martin, Clean Code, 2008."), "d"),
    ]
    cleaned = _filter_noise_rows(rows)
    assert len(cleaned) == 1
    assert cleaned[0][0].page_number == 5


def test_delete_quiz_user_isolation_and_attempt_stats(db_session):
    from app.models.quiz import Question, QuizAttempt

    user, course = _seed_user_and_course(db_session, email="owner@example.com")
    other, _ = _seed_user_and_course(db_session, email="stranger@example.com")

    with TestClient(app) as client:
        reg1 = client.post(
            "/api/v1/auth/register",
            json={"email": "owner2@example.com", "full_name": "Owner", "password": "secret123"},
        )
        assert reg1.status_code == 201
        owner_id = reg1.json()["id"]
        token1 = client.post(
            "/api/v1/auth/login",
            json={"email": "owner2@example.com", "password": "secret123"},
        ).json()["access_token"]

        reg2 = client.post(
            "/api/v1/auth/register",
            json={"email": "other2@example.com", "full_name": "Other", "password": "secret123"},
        )
        assert reg2.status_code == 201
        token2 = client.post(
            "/api/v1/auth/login",
            json={"email": "other2@example.com", "password": "secret123"},
        ).json()["access_token"]

        owner_course = Course(user_id=owner_id, name="CS101")
        db_session.add(owner_course)
        db_session.flush()

        quiz = Quiz(user_id=owner_id, course_id=owner_course.id, title="Quiz: CS101")
        db_session.add(quiz)
        db_session.flush()
        db_session.add(
            Question(
                quiz_id=quiz.id,
                prompt="Câu 1?",
                options=["A", "B", "C", "D"],
                correct_index=0,
                explanation="Giải thích",
            )
        )
        db_session.add(
            QuizAttempt(
                quiz_id=quiz.id,
                user_id=owner_id,
                score=60.0,
                correct_count=3,
                total_questions=5,
            )
        )
        db_session.add(
            QuizAttempt(
                quiz_id=quiz.id,
                user_id=owner_id,
                score=90.0,
                correct_count=9,
                total_questions=10,
            )
        )
        db_session.commit()

        list_resp = client.get(
            "/api/v1/quizzes",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert list_resp.status_code == 200
        items = list_resp.json()
        assert len(items) == 1
        assert items[0]["attempt_count"] == 2
        assert items[0]["best_score"] == 90.0
        assert items[0]["latest_score"] in (60.0, 90.0)

        # Another user cannot delete this quiz -> 404
        del_other = client.delete(
            f"/api/v1/quizzes/{quiz.id}",
            headers={"Authorization": f"Bearer {token2}"},
        )
        assert del_other.status_code == 404

        # Owner deletes successfully -> 204
        del_owner = client.delete(
            f"/api/v1/quizzes/{quiz.id}",
            headers={"Authorization": f"Bearer {token1}"},
        )
        assert del_owner.status_code == 204
        assert db_session.query(Quiz).filter(Quiz.id == quiz.id).first() is None

