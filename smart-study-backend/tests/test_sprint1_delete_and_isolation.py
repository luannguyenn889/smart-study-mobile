from __future__ import annotations

import hashlib
import math
import os
from pathlib import Path

os.environ.setdefault("DATABASE_URL", "sqlite:///./test_smart_study.db")
os.environ.setdefault("LLM_PROVIDER", "none")

import fitz
import pytest
from fastapi.testclient import TestClient

from app.core import vector_store as vs_module
from app.core.config import get_settings
from app.core.database import Base, SessionLocal, engine
from app.main import app
from app.models.document import Document, DocumentChunk
from app.services.documents.embedder import set_embedder


class _DeterministicEmbedder:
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


def _create_pdf_bytes(text_pages: list[str]) -> bytes:
    doc = fitz.open()
    for text in text_pages:
        page = doc.new_page()
        page.insert_text((72, 72), text)
    data = doc.tobytes()
    doc.close()
    return data


def _register_and_auth(client: TestClient, email: str, full_name: str) -> dict[str, str]:
    reg = client.post(
        "/api/v1/auth/register",
        json={"email": email, "full_name": full_name, "password": "secret123"},
    )
    assert reg.status_code == 201
    login = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "secret123"},
    )
    assert login.status_code == 200
    token = login.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}


def _upload_pdf(
    client: TestClient,
    headers: dict[str, str],
    course_id: str,
    filename: str,
    pages: list[str],
) -> str:
    resp = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": (filename, _create_pdf_bytes(pages), "application/pdf")},
    )
    assert resp.status_code == 202
    doc_id = resp.json()["id"]
    status_resp = client.get(f"/api/v1/documents/{doc_id}/status", headers=headers)
    assert status_resp.status_code == 200
    assert status_resp.json()["status"] == "READY"
    return doc_id


def _get_doc_storage_path(doc_id: str) -> str:
    with SessionLocal() as db:
        doc = db.query(Document).filter(Document.id == doc_id).first()
        assert doc is not None
        return doc.storage_path


def _count_doc_chunks(doc_id: str) -> int:
    with SessionLocal() as db:
        return db.query(DocumentChunk).filter(DocumentChunk.document_id == doc_id).count()


def _doc_exists(doc_id: str) -> bool:
    with SessionLocal() as db:
        return db.query(Document).filter(Document.id == doc_id).first() is not None


def _count_vectors_for(where_filter: dict[str, str]) -> int:
    result = vs_module.get_vector_store().collection.get(where=where_filter)
    return len(result.get("ids") or [])


@pytest.fixture()
def client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)

    uploads_dir = tmp_path / "uploads"
    uploads_dir.mkdir(parents=True, exist_ok=True)
    settings = get_settings()
    monkeypatch.setattr(settings, "upload_dir", str(uploads_dir))

    vs_module._vector_store = vs_module.ChromaVectorStore(
        persist_dir=str(tmp_path / "chroma"),
        collection_name="test_s1_delete_isolation",
    )
    set_embedder(_DeterministicEmbedder())

    with TestClient(app, raise_server_exceptions=False) as c:
        yield c

    set_embedder(None)
    vs_module._vector_store = None


def test_delete_single_document_cleans_file_chunks_vectors_and_preserves_others(
    client: TestClient,
):
    headers = _register_and_auth(client, "tv4_single@example.com", "Nguyen TV4")
    c1 = client.post("/api/v1/courses", headers=headers, json={"name": "Java OOP"}).json()["id"]
    c2 = client.post("/api/v1/courses", headers=headers, json={"name": "CSDL"}).json()["id"]

    doc1 = _upload_pdf(client, headers, c1, "java_ch1.pdf", ["Page 1: Encapsulation in Java."])
    doc2 = _upload_pdf(client, headers, c1, "java_ch2.pdf", ["Page 1: Polymorphism in Java."])
    doc_other = _upload_pdf(client, headers, c2, "db_3nf.pdf", ["Page 1: Third normal form."])

    path1 = _get_doc_storage_path(doc1)
    path2 = _get_doc_storage_path(doc2)
    path_other = _get_doc_storage_path(doc_other)
    assert os.path.exists(path1)
    assert os.path.exists(path2)
    assert os.path.exists(path_other)

    del_resp = client.delete(f"/api/v1/documents/{doc1}", headers=headers)
    assert del_resp.status_code == 204

    assert not os.path.exists(path1)
    assert not _doc_exists(doc1)
    assert _count_doc_chunks(doc1) == 0
    assert _count_vectors_for({"document_id": doc1}) == 0

    # Sibling document and other course remain completely intact
    assert os.path.exists(path2)
    assert _doc_exists(doc2)
    assert _count_doc_chunks(doc2) >= 1
    assert _count_vectors_for({"document_id": doc2}) >= 1

    assert os.path.exists(path_other)
    assert _doc_exists(doc_other)
    assert _count_doc_chunks(doc_other) >= 1
    assert _count_vectors_for({"document_id": doc_other}) >= 1


def test_two_accounts_strict_data_isolation(client: TestClient):
    headers_a = _register_and_auth(client, "user_a@example.com", "User A")
    headers_b = _register_and_auth(client, "user_b@example.com", "User B")

    course_a = client.post(
        "/api/v1/courses",
        headers=headers_a,
        json={"name": "Mon rieng cua A", "description": "Private"},
    ).json()["id"]
    doc_a = _upload_pdf(client, headers_a, course_a, "secret_a.pdf", ["Private lecture note A"])

    file_resp = client.get(f"/api/v1/documents/{doc_a}/file", headers=headers_a)
    assert file_resp.status_code == 200
    assert file_resp.headers["content-type"] == "application/pdf"
    assert file_resp.content.startswith(b"%PDF-")
    assert client.get(f"/api/v1/documents/{doc_a}/file").status_code == 401
    assert client.get(f"/api/v1/documents/{doc_a}/file", headers=headers_b).status_code == 404

    page_resp = client.get(f"/api/v1/documents/{doc_a}/pages/1/pdf", headers=headers_a)
    assert page_resp.status_code == 200
    assert page_resp.headers["content-type"] == "application/pdf"
    assert page_resp.content.startswith(b"%PDF-")
    with fitz.open(stream=page_resp.content, filetype="pdf") as preview_pdf:
        assert preview_pdf.page_count == 1
    assert client.get(f"/api/v1/documents/{doc_a}/pages/0/pdf", headers=headers_a).status_code == 400
    assert client.get(f"/api/v1/documents/{doc_a}/pages/1/pdf").status_code == 401
    assert client.get(f"/api/v1/documents/{doc_a}/pages/1/pdf", headers=headers_b).status_code == 404

    # User B lists must be empty
    assert client.get("/api/v1/courses", headers=headers_b).json() == []
    assert client.get("/api/v1/documents", headers=headers_b).json() == []

    # Every cross-account access must be rejected with 404
    assert client.get(f"/api/v1/courses/{course_a}", headers=headers_b).status_code == 404
    assert (
        client.patch(f"/api/v1/courses/{course_a}", headers=headers_b, json={"name": "Hacked"})
        .status_code
        == 404
    )
    assert client.delete(f"/api/v1/courses/{course_a}", headers=headers_b).status_code == 404
    assert (
        client.post(
            "/api/v1/documents/upload",
            headers=headers_b,
            data={"course_id": course_a},
            files={"file": ("inject.pdf", _create_pdf_bytes(["Bad"]), "application/pdf")},
        ).status_code
        == 404
    )
    assert client.get(f"/api/v1/documents/{doc_a}/status", headers=headers_b).status_code == 404
    assert client.delete(f"/api/v1/documents/{doc_a}", headers=headers_b).status_code == 404
    assert (
        client.post(
            "/api/v1/chat",
            headers=headers_b,
            json={"course_id": course_a, "question": "Read A's note"},
        ).status_code
        == 404
    )

    # Data of A must still exist untouched
    assert _doc_exists(doc_a)


def test_pdf_file_endpoint_returns_not_found_when_storage_file_is_missing(
    client: TestClient,
):
    headers = _register_and_auth(client, "missing_pdf@example.com", "Missing PDF")
    course_id = client.post(
        "/api/v1/courses",
        headers=headers,
        json={"name": "Missing file test"},
    ).json()["id"]
    document_id = _upload_pdf(
        client,
        headers,
        course_id,
        "missing.pdf",
        ["PDF file will be removed before download."],
    )
    Path(_get_doc_storage_path(document_id)).unlink()

    response = client.get(
        f"/api/v1/documents/{document_id}/file",
        headers=headers,
    )

    assert response.status_code == 404
    assert response.json()["detail"] == "PDF file not found"


def test_upload_enforces_pdf_header_empty_and_exact_size_limit(client: TestClient):
    headers = _register_and_auth(client, "tv3_upload_limit@example.com", "TV3 Upload")
    course_id = client.post(
        "/api/v1/courses",
        headers=headers,
        json={"name": "PDF validation"},
    ).json()["id"]

    empty = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("empty.pdf", b"", "application/pdf")},
    )
    assert empty.status_code == 400

    invalid_header = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("invalid.pdf", b"not-a-pdf", "application/pdf")},
    )
    assert invalid_header.status_code == 400

    max_size = get_settings().max_upload_size_bytes
    valid_pdf = _create_pdf_bytes(["PDF size boundary"])
    exact_size_pdf = valid_pdf + b" " * (max_size - len(valid_pdf))
    exact = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("exact.pdf", exact_size_pdf, "application/pdf")},
    )
    assert exact.status_code == 202
    assert exact.json()["file_size_bytes"] == max_size

    too_large = client.post(
        "/api/v1/documents/upload",
        headers=headers,
        data={"course_id": course_id},
        files={"file": ("too_large.pdf", exact_size_pdf + b" ", "application/pdf")},
    )
    assert too_large.status_code == 413

    assert client.delete(
        f"/api/v1/documents/{exact.json()['id']}",
        headers=headers,
    ).status_code == 204


def test_delete_course_cleans_all_physical_files_and_preserves_other_courses(
    client: TestClient,
):
    headers = _register_and_auth(client, "tv4_course@example.com", "Nguyen Course")
    c1 = client.post("/api/v1/courses", headers=headers, json={"name": "Java OOP"}).json()["id"]
    c2 = client.post("/api/v1/courses", headers=headers, json={"name": "CSDL"}).json()["id"]

    doc1 = _upload_pdf(client, headers, c1, "java_1.pdf", ["OOP part 1"])
    doc2 = _upload_pdf(client, headers, c1, "java_2.pdf", ["OOP part 2"])
    doc_other = _upload_pdf(client, headers, c2, "db_1.pdf", ["SQL basics"])

    path1 = _get_doc_storage_path(doc1)
    path2 = _get_doc_storage_path(doc2)
    path_other = _get_doc_storage_path(doc_other)

    del_resp = client.delete(f"/api/v1/courses/{c1}", headers=headers)
    assert del_resp.status_code == 204

    assert not os.path.exists(path1)
    assert not os.path.exists(path2)
    assert not _doc_exists(doc1)
    assert not _doc_exists(doc2)
    assert _count_doc_chunks(doc1) == 0
    assert _count_doc_chunks(doc2) == 0
    assert _count_vectors_for({"course_id": c1}) == 0

    assert os.path.exists(path_other)
    assert _doc_exists(doc_other)
    assert _count_vectors_for({"course_id": c2}) >= 1


def test_delete_document_oserror_reports_error_and_retry_succeeds(
    client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
):
    headers = _register_and_auth(client, "tv4_oserr_doc@example.com", "Nguyen ErrDoc")
    course_id = client.post("/api/v1/courses", headers=headers, json={"name": "Java"}).json()["id"]
    doc_id = _upload_pdf(client, headers, course_id, "locked.pdf", ["Locked content"])
    target_path = _get_doc_storage_path(doc_id)

    real_remove = os.remove

    def fail_target_remove(path):
        if os.fspath(path) == os.fspath(target_path):
            raise PermissionError("Simulated file lock")
        return real_remove(path)

    monkeypatch.setattr(os, "remove", fail_target_remove)
    failed_resp = client.delete(f"/api/v1/documents/{doc_id}", headers=headers)
    assert failed_resp.status_code >= 500
    assert _doc_exists(doc_id)
    assert os.path.exists(target_path)

    # Restore os.remove and retry -> must clean everything cleanly
    monkeypatch.setattr(os, "remove", real_remove)
    retry_resp = client.delete(f"/api/v1/documents/{doc_id}", headers=headers)
    assert retry_resp.status_code == 204
    assert not os.path.exists(target_path)
    assert not _doc_exists(doc_id)
    assert _count_vectors_for({"document_id": doc_id}) == 0


def test_delete_course_oserror_reports_error_and_retry_succeeds(
    client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
):
    headers = _register_and_auth(client, "tv4_oserr_course@example.com", "Nguyen ErrCourse")
    course_id = client.post("/api/v1/courses", headers=headers, json={"name": "Java"}).json()["id"]
    doc1 = _upload_pdf(client, headers, course_id, "a.pdf", ["File A"])
    doc2 = _upload_pdf(client, headers, course_id, "b.pdf", ["File B"])
    path1 = _get_doc_storage_path(doc1)
    path2 = _get_doc_storage_path(doc2)

    real_remove = os.remove

    def fail_first_pdf(path):
        if os.fspath(path) == os.fspath(path1):
            raise PermissionError("Simulated course file lock")
        return real_remove(path)

    monkeypatch.setattr(os, "remove", fail_first_pdf)
    failed_resp = client.delete(f"/api/v1/courses/{course_id}", headers=headers)
    assert failed_resp.status_code >= 500
    assert _doc_exists(doc1)
    assert os.path.exists(path1)

    monkeypatch.setattr(os, "remove", real_remove)
    retry_resp = client.delete(f"/api/v1/courses/{course_id}", headers=headers)
    assert retry_resp.status_code == 204
    assert not os.path.exists(path1)
    assert not os.path.exists(path2)
    assert not _doc_exists(doc1)
    assert not _doc_exists(doc2)
    assert _count_vectors_for({"course_id": course_id}) == 0
