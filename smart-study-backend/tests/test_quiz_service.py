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
