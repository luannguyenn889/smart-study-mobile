from __future__ import annotations

import hashlib
import math
import os
from pathlib import Path

# Keep pytest isolated on SQLite and offline LLM so tests never touch dev DB or spend API quota
os.environ["DATABASE_URL"] = "sqlite:///./test_smart_study.db"
os.environ["LLM_PROVIDER"] = "none"

import fitz
import pytest
from fastapi.testclient import TestClient

from app.core import vector_store as vs_module
from app.core.database import Base, engine
from app.main import app
from app.services.documents.embedder import set_embedder


class DeterministicTestEmbedder:
    """Fast deterministic embedder for tests (avoids downloading MiniLM weights during CI)."""

    dim = 32

    def _vec(self, text: str) -> list[float]:
        digest = hashlib.sha256(text.lower().encode("utf-8")).digest()
        raw = [((b / 255.0) * 2.0 - 1.0) for b in digest[: self.dim]]
        norm = math.sqrt(sum(x * x for x in raw)) or 1.0
        return [x / norm for x in raw]

    def embed_texts(self, texts: list[str]) -> list[list[float]]:
        return [self._vec(t) for t in texts]

    def embed_query(self, text: str) -> list[float]:
        return self._vec(text)


def _create_sample_pdf_bytes(text_pages: list[str]) -> bytes:
    doc = fitz.open()
    for text in text_pages:
        page = doc.new_page()
        page.insert_text((72, 72), text)
    data = doc.tobytes()
    doc.close()
    return data


@pytest.fixture()
def client(tmp_path: Path):
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)

    # Isolate ChromaDB in temporary folder for each test run
    vs_module._vector_store = vs_module.ChromaVectorStore(
        persist_dir=str(tmp_path / "chroma"),
        collection_name="test_smart_study_chunks",
    )
    set_embedder(DeterministicTestEmbedder())

    with TestClient(app) as c:
        yield c

    set_embedder(None)
    vs_module._vector_store = None


def test_health_auth_course_pdf_rag_and_delete(client: TestClient):
    # 1. Health check
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["vector_store"] == "chromadb"

    # 2. Register & Login
    reg = client.post(
        "/api/v1/auth/register",
        json={"email": "student@example.com", "full_name": "Nguyen Van A", "password": "secret123"},
    )
    assert reg.status_code == 201

    login = client.post(
        "/api/v1/auth/login",
        json={"email": "student@example.com", "password": "secret123"},
    )
    assert login.status_code == 200
    tokens = login.json()
    headers = {"Authorization": f"Bearer {tokens['access_token']}"}

    # 3. Refresh token
    ref = client.post("/api/v1/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert ref.status_code == 200

    # 4. Course CRUD
    c_resp = client.post(
        "/api/v1/courses",
        headers=headers,
        json={"name": "He dieu hanh", "description": "OS lecture notes"},
    )
    assert c_resp.status_code == 201
    course_id = c_resp.json()["id"]

    # 5. Reject non-PDF upload
    bad = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("notes.txt", b"hello world", "text/plain")},
    )
    assert bad.status_code == 400

    # 6. Upload valid PDF -> BackgroundTasks runs synchronously in TestClient
    pdf_bytes = _create_sample_pdf_bytes(
        [
            "Page 1: Deadlock occurs when four Coffman conditions hold simultaneously.",
            "Page 2: Mutual exclusion, hold and wait, no preemption, and circular wait.",
        ]
    )
    up = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("os_chapter3.pdf", pdf_bytes, "application/pdf")},
    )
    assert up.status_code == 202
    doc_id = up.json()["id"]

    # 7. Status must be READY with 2 pages and chunks stored in ChromaDB
    st = client.get(f"/api/v1/documents/{doc_id}/status", headers=headers)
    assert st.status_code == 200
    assert st.json()["status"] == "READY"
    assert st.json()["page_count"] == 2
    assert st.json()["chunk_count"] >= 2

    # 8. RAG Chat returns metadata-backed citations (fallback safe if Ollama offline)
    chat = client.post(
        "/api/v1/chat",
        headers=headers,
        json={"course_id": course_id, "question": "What are Coffman deadlock conditions?"},
    )
    assert chat.status_code == 200
    chat_data = chat.json()
    assert len(chat_data["citations"]) >= 1
    assert chat_data["citations"][0]["document_id"] == doc_id
    assert chat_data["citations"][0]["document_name"] == "os_chapter3.pdf"
    assert chat_data["citations"][0]["page"] in (1, 2)

    # 9. Progress summary
    prog = client.get("/api/v1/progress/summary", headers=headers)
    assert prog.status_code == 200
    assert prog.json()["total_courses"] == 1
    assert prog.json()["total_documents_ready"] == 1

    # 10. Delete document -> cleans up DB and ChromaDB
    del_resp = client.delete(f"/api/v1/documents/{doc_id}", headers=headers)
    assert del_resp.status_code == 204
    assert vs_module.get_vector_store().collection.count() == 0
