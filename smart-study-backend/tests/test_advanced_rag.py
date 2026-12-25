from __future__ import annotations

import hashlib
import math
import os
import time
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

os.environ.setdefault("DATABASE_URL", "sqlite:///./test_smart_study.db")
os.environ.setdefault("LLM_PROVIDER", "none")

import fitz
import httpx
import pytest
from fastapi.testclient import TestClient

from app.core import vector_store as vs_module
from app.core.config import get_settings
from app.core.database import Base, engine
from app.main import app
from app.services.documents.embedder import (
    E5SmallEmbedder,
    GeminiEmbedder,
    SentenceTransformerEmbedder,
    create_embedder,
    set_embedder,
)
from app.services.documents.pdf_extractor import (
    extract_pdf_pages,
    load_ocr_coordinate_cache,
)
from app.services.rag.bm25_retriever import (
    bm25_score_documents,
    strip_vietnamese_accents,
    tokenize_vietnamese,
)
from app.services.rag.corrective_retriever import (
    CorrectiveRetriever,
    decompose_multi_intent,
    rewrite_query_with_history,
    rrf_fuse,
)
from app.services.rag.llm_client import LLMClient, LLMError
from app.services.rag.reranker import CrossEncoderReranker, set_reranker


class _HashEmbedder:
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


def _create_pdf_bytes(pages: list[str]) -> bytes:
    doc = fitz.open()
    for text in pages:
        page = doc.new_page()
        page.insert_text((72, 72), text)
    data = doc.tobytes()
    doc.close()
    return data


def _register_and_auth(client: TestClient, email: str, name: str) -> dict[str, str]:
    assert (
        client.post(
            "/api/v1/auth/register",
            json={"email": email, "full_name": name, "password": "secret123"},
        ).status_code
        == 201
    )
    login = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "secret123"},
    )
    assert login.status_code == 200
    return {"Authorization": f"Bearer {login.json()['access_token']}"}


def _upload_ready_pdf(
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
    st = client.get(f"/api/v1/documents/{doc_id}/status", headers=headers)
    assert st.status_code == 200
    assert st.json()["status"] == "READY"
    return doc_id


@pytest.fixture()
def client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)

    settings = get_settings()
    uploads = tmp_path / "uploads"
    ocr_cache = tmp_path / "ocr_cache"
    uploads.mkdir(parents=True, exist_ok=True)
    ocr_cache.mkdir(parents=True, exist_ok=True)
    monkeypatch.setattr(settings, "upload_dir", str(uploads))
    monkeypatch.setattr(settings, "ocr_cache_dir", str(ocr_cache))

    vs_module._vector_store = vs_module.ChromaVectorStore(
        persist_dir=str(tmp_path / "chroma"),
        collection_name="test_s2_advanced_rag",
    )
    set_embedder(_HashEmbedder())
    set_reranker(None)

    with TestClient(app) as c:
        yield c

    set_embedder(None)
    set_reranker(None)
    vs_module._vector_store = None


def test_vector_store_empty_collection_and_small_count_guard(tmp_path: Path):
    store = vs_module.ChromaVectorStore(
        persist_dir=str(tmp_path / "empty_chroma"),
        collection_name="empty_col",
    )
    # Must return [] cleanly when collection has 0 documents
    assert store.query([1.0, 0.0, 0.0], user_id="u1", top_k=5) == []

    # Add 2 vectors and ask for top_k=10 -> must NOT crash
    store.upsert_chunks(
        ids=["c1", "c2"],
        documents=["Polymorphism in Java", "Normalization 3NF"],
        embeddings=[[1.0, 0.0, 0.0], [0.0, 1.0, 0.0]],
        metadatas=[
            {
                "document_id": "d1",
                "document_name": "java.pdf",
                "course_id": "course1",
                "user_id": "u1",
                "page_number": 10,
                "chunk_index": 0,
            },
            {
                "document_id": "d2",
                "document_name": "db.pdf",
                "course_id": "course1",
                "user_id": "u1",
                "page_number": 20,
                "chunk_index": 1,
            },
        ],
    )
    hits = store.query([1.0, 0.0, 0.0], user_id="u1", top_k=10, max_distance=0.3)
    assert len(hits) == 1
    assert hits[0].chunk_id == "c1"


def test_vietnamese_bm25_and_rrf_boost_exact_terms():
    assert strip_vietnamese_accents("Tính đa hình & Đóng gói") == "tinh da hinh & dong goi"
    toks = tokenize_vietnamese("Học máy về phân số và câu của đoạn văn đã học")
    # Academic content words must be preserved across disciplines
    assert "hoc" in toks
    assert "phan" in toks
    assert "cau" in toks
    # Pure grammatical stopwords must be stripped
    assert "va" not in toks
    assert "cua" not in toks
    assert "da" not in toks

    docs = [
        ("doc-a", "Macroeconomics examines aggregate supply and fiscal policy."),
        ("doc-b", "Photosynthesis converts sunlight into chemical energy inside chloroplasts."),
        ("doc-c", "Chuẩn hóa dữ liệu loại bỏ phụ thuộc bắc cầu."),
    ]
    ranked = bm25_score_documents("Photosynthesis chloroplasts", docs)
    assert ranked[0][0] == "doc-b"

    # RRF fusion merges overlapping chunks
    c_a = vs_module.RetrievedChunk("c1", "A", "d1", "a.pdf", "c", "u", 1, 0, 0.2)
    c_b = vs_module.RetrievedChunk("c2", "B", "d1", "a.pdf", "c", "u", 2, 1, 0.5)
    c_a_dup = vs_module.RetrievedChunk("c1", "A", "d1", "a.pdf", "c", "u", 1, 0, 0.2, bm25_score=3.2)
    fused = rrf_fuse([[c_b, c_a], [c_a_dup]])
    assert fused[0].chunk_id == "c1"
    assert fused[0].bm25_score == 3.2


def test_structural_fallback_rewrite_and_decompose():
    rewritten = rewrite_query_with_history(
        "Cho ví dụ thêm về nó",
        ["Lạm phát ảnh hưởng thế nào tới lãi suất?"],
    )
    assert "Lạm phát" in rewritten
    assert "ví dụ thêm" in rewritten

    # Longer standalone question is NOT merged with previous turn
    standalone = rewrite_query_with_history(
        "Cơ chế quang hợp ở thực vật diễn ra như thế nào trong điều kiện thiếu sáng",
        ["Lạm phát ảnh hưởng thế nào tới lãi suất?"],
    )
    assert "Lạm phát" not in standalone

    # Purely punctuation-based decomposition works in any language
    parts = decompose_multi_intent("What is inflation? How does interest rate respond; give examples")
    assert len(parts) == 3


def test_embedder_factory_and_gemini_768d_normalization():
    e5 = create_embedder("e5-small")
    assert isinstance(e5, E5SmallEmbedder)
    assert e5.format_query("đa hình") == "query: đa hình"
    assert e5.format_passage("nội dung") == "passage: nội dung"

    local = create_embedder("local")
    assert isinstance(local, SentenceTransformerEmbedder)

    gem = create_embedder("gemini")
    assert isinstance(gem, GeminiEmbedder)
    assert gem.output_dim == 768

    fake_resp = MagicMock()
    fake_resp.status_code = 200
    fake_resp.raise_for_status = MagicMock()
    fake_resp.json.return_value = {"embedding": {"values": [3.0, 4.0] + [0.0] * 766}}

    gem_with_key = GeminiEmbedder(api_keys=["k1", "k2"])
    with patch("app.services.documents.embedder.httpx.Client") as mock_client_cls:
        mock_client = mock_client_cls.return_value.__enter__.return_value
        mock_client.post.return_value = fake_resp
        vecs = gem_with_key.embed_texts(["passage 1", "passage 2"])
        assert len(vecs) == 2
        assert len(vecs[0]) == 768
        norm = math.sqrt(sum(v * v for v in vecs[0]))
        assert abs(norm - 1.0) < 1e-6


def test_cross_encoder_reranker_falls_back_cleanly():
    reranker = CrossEncoderReranker(provider="minilm")
    reranker._load_failed = True  # simulate missing/offline model
    chunks = [
        vs_module.RetrievedChunk("c1", "Unrelated text about cooking", "d1", "a.pdf", "c", "u", 1, 0, 0.5, rrf_score=0.015),
        vs_module.RetrievedChunk("c2", "Dynamic Method Dispatch polymorphism Java", "d1", "a.pdf", "c", "u", 42, 1, 0.25, rrf_score=0.016),
    ]
    ranked = reranker.rerank("Dynamic Method Dispatch", chunks, top_k=2)
    assert ranked[0].chunk_id == "c2"
    assert ranked[0].rerank_score is not None


@pytest.mark.anyio
async def test_llm_client_retry_429_and_404_model_fallback(monkeypatch: pytest.MonkeyPatch):
    settings = get_settings()
    monkeypatch.setattr(settings, "llm_provider", "gemini")
    monkeypatch.setattr(settings, "gemini_api_key", "key-a")
    monkeypatch.setattr(settings, "gemini_api_keys", "key-a,key-b")
    monkeypatch.setattr(settings, "gemini_model", "gemini-3.5-flash-lite")
    monkeypatch.setattr(settings, "gemini_fallback_model", "gemini-2.5-flash")
    monkeypatch.setattr(settings, "llm_max_retries", 2)
    monkeypatch.setattr(settings, "llm_retry_base_delay", 0.0)

    req = httpx.Request("POST", "https://generativelanguage.googleapis.com")
    resp_429 = httpx.Response(429, request=req)
    resp_404 = httpx.Response(404, request=req)
    resp_ok = httpx.Response(
        200,
        request=req,
        json={"candidates": [{"content": {"parts": [{"text": "OK fallback"}]}}]},
    )

    client = LLMClient()
    called_urls: list[str] = []

    async def fake_post(url, params=None, json=None):
        called_urls.append(url)
        if len(called_urls) == 1:
            raise httpx.HTTPStatusError("rate limited", request=req, response=resp_429)
        if len(called_urls) == 2:
            raise httpx.HTTPStatusError("model not found", request=req, response=resp_404)
        return resp_ok

    with patch("app.services.rag.llm_client.httpx.AsyncClient") as mock_async:
        mock_http = mock_async.return_value.__aenter__.return_value
        mock_http.post = AsyncMock(side_effect=fake_post)
        result = await client.generate("sys", "user")

    assert result == "OK fallback"
    assert len(called_urls) == 3
    assert "gemini-2.5-flash" in called_urls[-1]

    # Non-retryable 400 raises LLMError immediately
    async def fail_400(url, params=None, json=None):
        raise httpx.HTTPStatusError("bad request", request=req, response=httpx.Response(400, request=req))

    with patch("app.services.rag.llm_client.httpx.AsyncClient") as mock_async:
        mock_http = mock_async.return_value.__aenter__.return_value
        mock_http.post = AsyncMock(side_effect=fail_400)
        with pytest.raises(LLMError):
            await client.generate("sys", "user")


def test_pdf_extractor_bounding_boxes_and_ocr_cache(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    settings = get_settings()
    monkeypatch.setattr(settings, "ocr_cache_dir", str(tmp_path / "ocr_cache"))

    pdf_path = tmp_path / "sample.pdf"
    pdf_path.write_bytes(_create_pdf_bytes(["Java Polymorphism Dynamic Method Dispatch"]))

    pages = extract_pdf_pages(str(pdf_path), use_cache=False, save_cache=True)
    assert len(pages) == 1
    assert "Polymorphism" in pages[0].text
    assert len(pages[0].boxes) >= 3
    assert 0.0 <= pages[0].boxes[0].x0 <= 1.0

    cached = load_ocr_coordinate_cache(str(pdf_path))
    assert cached is not None
    assert cached[0].page_number == 1
    assert len(cached[0].boxes) == len(pages[0].boxes)


def test_out_of_scope_query_config_history_feedback_and_nfr1(client: TestClient):
    headers_a = _register_and_auth(client, "tv4_s2_a@example.com", "User A")
    headers_b = _register_and_auth(client, "tv4_s2_b@example.com", "User B")

    # GET /chat/config returns configured Advanced RAG models
    cfg = client.get("/api/v1/chat/config", headers=headers_a)
    assert cfg.status_code == 200
    cfg_data = cfg.json()
    assert cfg_data["embedding_provider"] == "e5-small"
    assert cfg_data["reranker_provider"] in ("bge-m3", "minilm")
    assert "gemini-3.5-flash-lite" in cfg_data["available_gemini_models"]
    assert "gemma3:4b" in cfg_data["available_ollama_models"]

    course_a = client.post("/api/v1/courses", headers=headers_a, json={"name": "Java OOP"}).json()["id"]
    _upload_ready_pdf(
        client,
        headers_a,
        course_a,
        "Giao_trinh_Java_OOP_PTIT.pdf",
        [
            "Polymorphism allows a parent reference to invoke overridden subclass methods via Dynamic Method Dispatch.",
            "Encapsulation protects private fields and exposes controlled getter and setter methods.",
        ],
    )

    # 1. Out-of-scope query must return NO citations
    oos = client.post(
        "/api/v1/chat",
        headers=headers_a,
        json={"course_id": course_a, "question": "cong thuc nau pho bo truyen thong ha noi"},
    )
    assert oos.status_code == 200
    assert oos.json()["citations"] == []

    # 2. In-scope query returns grounded citation + fallback=True since LLM_PROVIDER=none
    in_scope = client.post(
        "/api/v1/chat",
        headers=headers_a,
        json={"course_id": course_a, "question": "Dynamic Method Dispatch polymorphism"},
    )
    assert in_scope.status_code == 200
    data = in_scope.json()
    assert data["fallback"] is True
    assert len(data["citations"]) >= 1
    assert data["citations"][0]["document_name"] == "Giao_trinh_Java_OOP_PTIT.pdf"

    session_id = data["session_id"]
    msg_id = data["message_id"]

    # 3. Feedback helpful / unhelpful
    fb = client.post(
        f"/api/v1/chat/messages/{msg_id}/feedback",
        headers=headers_a,
        json={"feedback": "helpful"},
    )
    assert fb.status_code == 200
    assert fb.json()["feedback"] == "helpful"

    # 4. Cross-account isolation
    assert client.get(f"/api/v1/chat/sessions/{session_id}/messages", headers=headers_b).status_code == 404
    assert (
        client.post(
            f"/api/v1/chat/messages/{msg_id}/feedback",
            headers=headers_b,
            json={"feedback": "unhelpful"},
        ).status_code
        == 404
    )

    # 5. NFR-1 check: vector query top_k=5 < 200ms
    q_vec = _HashEmbedder().embed_query("Polymorphism Java")
    start = time.perf_counter()
    vs_module.get_vector_store().query(q_vec, user_id="any", top_k=5)
    elapsed_ms = (time.perf_counter() - start) * 1000
    assert elapsed_ms < 200.0


def test_reindex_document_endpoint_and_user_isolation(client: TestClient):
    headers_a = _register_and_auth(client, "tv4_reindex_a@example.com", "User A")
    headers_b = _register_and_auth(client, "tv4_reindex_b@example.com", "User B")

    course_a = client.post(
        "/api/v1/courses", headers=headers_a, json={"name": "Software Design"}
    ).json()["id"]
    doc_id = _upload_ready_pdf(
        client,
        headers_a,
        course_a,
        "Design_Patterns.pdf",
        ["Strategy pattern defines a family of interchangeable algorithms."],
    )

    # Another user must not be able to re-index user A's document
    forbidden = client.post(f"/api/v1/documents/{doc_id}/reindex", headers=headers_b)
    assert forbidden.status_code == 404

    # Invalid embedding provider returns 400
    bad_provider = client.post(
        f"/api/v1/documents/{doc_id}/reindex?embedding_provider=invalid-model",
        headers=headers_a,
    )
    assert bad_provider.status_code == 400

    # Owner can re-index with supported provider -> 202 and background task finishes READY
    ok = client.post(
        f"/api/v1/documents/{doc_id}/reindex?embedding_provider=e5-small",
        headers=headers_a,
    )
    assert ok.status_code == 202
    assert ok.json()["id"] == doc_id

    st = client.get(f"/api/v1/documents/{doc_id}/status", headers=headers_a)
    assert st.status_code == 200
    assert st.json()["status"] == "READY"
    assert st.json()["chunk_count"] >= 1


def test_bilingual_relevance_gate_allows_vn_query_on_english_textbook(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
):
    from app.core.database import SessionLocal
    from app.services.rag import rag_service as rag_module

    settings = get_settings()
    monkeypatch.setattr(settings, "llm_provider", "gemini")

    headers = _register_and_auth(client, "tv4_bilingual@example.com", "User Bi")
    course_id = client.post(
        "/api/v1/courses", headers=headers, json={"name": "Economics 101"}
    ).json()["id"]
    _upload_ready_pdf(
        client,
        headers,
        course_id,
        "Macroeconomics.pdf",
        [
            "Inflation is a sustained increase in the general price level of goods and services.",
            "Central banks adjust monetary policy and interest rates to stabilize prices.",
            "Fiscal policy involves government spending and taxation decisions.",
            "GDP measures total economic output over a specific time period.",
        ],
    )

    class _FakePlannerLLM:
        def __init__(self) -> None:
            self.calls = 0

        async def generate(self, system_prompt: str, user_prompt: str, *, model_override=None, **kwargs) -> str:
            self.calls += 1
            if "plan retrieval queries" in system_prompt.lower():
                if "lạm phát" in user_prompt.lower():
                    return (
                        '{"rewritten_query": "lạm phát là gì", '
                        '"sub_queries": ["lạm phát là gì"], '
                        '"cross_lingual_query": "inflation price level", '
                        '"intent": "specific"}'
                    )
                if "tóm tắt" in user_prompt.lower():
                    return (
                        '{"rewritten_query": "tóm tắt tài liệu", '
                        '"sub_queries": ["tóm tắt tài liệu"], '
                        '"cross_lingual_query": "summary overview", '
                        '"intent": "overview"}'
                    )
                return (
                    '{"rewritten_query": "cong thuc nau pho bo", '
                    '"sub_queries": ["cong thuc nau pho bo"], '
                    '"cross_lingual_query": "pho noodle soup recipe", '
                    '"intent": "specific"}'
                )
            if "phở" in user_prompt.lower() or "pho" in user_prompt.lower():
                return "[NO_GROUNDING] Tài liệu kinh tế học này không đề cập đến công thức nấu phở."
            return "Câu trả lời dựa trên giáo trình."

    fake_llm = _FakePlannerLLM()

    # 1. Dynamic query planner enables cross-lingual retrieval on ANY subject (Economics)
    #    even with zero hardcoded glossary and even when dense retrieval returns []
    with (
        patch.object(vs_module.ChromaVectorStore, "query", return_value=[]),
        patch.object(rag_module, "LLMClient", return_value=fake_llm),
    ):
        econ_hit = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "lạm phát là gì"},
        )
        assert econ_hit.status_code == 200
        assert len(econ_hit.json()["citations"]) >= 1
        assert "Inflation" in econ_hit.json()["citations"][0]["excerpt"]

        # 2. Unrelated query returns NO citations
        unrelated = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "cong thuc nau pho bo"},
        )
        assert unrelated.status_code == 200
        assert unrelated.json()["citations"] == []

        # 3. Overview intent samples evenly across multi-page document
        overview = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "tóm tắt tài liệu", "top_k": 3},
        )
        assert overview.status_code == 200
        pages = {c["page"] for c in overview.json()["citations"]}
        assert len(pages) >= 2

    # 4. [NO_GROUNDING] marker from LLM strips marker and clears citations
    class _NoGroundingLLM:
        async def generate(self, system_prompt: str, user_prompt: str, *, model_override=None, **kwargs) -> str:
            if "plan retrieval queries" in system_prompt.lower():
                return '{"rewritten_query": "inflation", "sub_queries": ["inflation"], "cross_lingual_query": "", "intent": "specific"}'
            return "[NO_GROUNDING] Nội dung không có trong tài liệu."

    with patch.object(rag_module, "LLMClient", return_value=_NoGroundingLLM()):
        no_ground = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "inflation"},
        )
        assert no_ground.status_code == 200
        ng_data = no_ground.json()
        assert "[NO_GROUNDING]" not in ng_data["answer"]
        assert ng_data["citations"] == []

    # 5. Neural reranker Relevance Gate + logit-to-sigmoid normalization
    assert abs(CrossEncoderReranker._normalize_score(0.0) - 0.0) < 1e-6
    assert 0.99 < CrossEncoderReranker._normalize_score(6.0) <= 1.0
    assert 0.0 <= CrossEncoderReranker._normalize_score(-6.0) < 0.01

    class _FakeNeuralReranker:
        is_neural = True

        def rerank(self, query, chunks, top_k, *, extra_queries=None):
            for ch in chunks:
                ch.rerank_score = 0.012 if "Inflation" in ch.content else 0.0001
            return sorted(chunks, key=lambda c: c.rerank_score or 0.0, reverse=True)[:top_k]

    db = SessionLocal()
    try:
        retriever = CorrectiveRetriever(db=db, reranker=_FakeNeuralReranker())
        import asyncio

        res = asyncio.run(
            retriever.retrieve(
                question="Inflation",
                user_id=client.get("/api/v1/auth/me", headers=headers).json()["id"],
                course_id=course_id,
                top_k=4,
            )
        )
        assert all((c.rerank_score or 0.0) >= settings.rag_reranker_min_score for c in res.chunks)
        assert any("Inflation" in c.content for c in res.chunks)
    finally:
        db.close()


def test_bm25_index_single_load_and_rerank_candidate_cap(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
):
    from app.core.database import SessionLocal
    from app.services.rag.bm25_retriever import BM25Index

    settings = get_settings()
    monkeypatch.setattr(settings, "rag_rerank_top_n", 3)

    entries = [
        (f"c{i}", f"Topic {i} inflation monetary policy term{i}", "d1", "doc.pdf", "crs", "u1", i + 1, i)
        for i in range(10)
    ]
    index = BM25Index(entries)
    assert len(index) == 10
    assert index.search("term7", top_k=2)[0].chunk_id == "c7"
    assert index.search("term2", top_k=2)[0].chunk_id == "c2"

    headers = _register_and_auth(client, "tv4_perf@example.com", "Perf User")
    user_id = client.get("/api/v1/auth/me", headers=headers).json()["id"]
    course_id = client.post("/api/v1/courses", headers=headers, json={"name": "Perf"}).json()["id"]
    _upload_ready_pdf(
        client,
        headers,
        course_id,
        "Perf.pdf",
        [f"Section {i} economics market equilibrium policy model {i}" for i in range(10)],
    )

    seen_pool_sizes: list[int] = []

    class _SpyReranker:
        is_neural = False

        def rerank(self, query, chunks, top_k, *, extra_queries=None):
            seen_pool_sizes.append(len(chunks))
            return chunks[:top_k]

    db = SessionLocal()
    try:
        retriever = CorrectiveRetriever(db=db, reranker=_SpyReranker())
        import asyncio

        asyncio.run(
            retriever.retrieve(
                question="economics market equilibrium policy",
                user_id=user_id,
                course_id=course_id,
                top_k=2,
            )
        )
    finally:
        db.close()

    assert seen_pool_sizes
    assert seen_pool_sizes[0] <= 3


def test_chat_session_preview_rename_delete_and_isolation(client: TestClient):
    headers_a = _register_and_auth(client, "tv4_sess_a@example.com", "Sess A")
    headers_b = _register_and_auth(client, "tv4_sess_b@example.com", "Sess B")

    course_a = client.post(
        "/api/v1/courses", headers=headers_a, json={"name": "Software Design"}
    ).json()["id"]
    _upload_ready_pdf(
        client,
        headers_a,
        course_a,
        "Patterns.pdf",
        ["Observer pattern defines a one-to-many dependency between objects."],
    )

    chat_res = client.post(
        "/api/v1/chat",
        headers=headers_a,
        json={"course_id": course_a, "question": "Observer pattern"},
    )
    assert chat_res.status_code == 200
    session_id = chat_res.json()["session_id"]

    # 1. GET /chat/sessions returns message_count >= 2 & cleaned last_message_preview
    listed = client.get("/api/v1/chat/sessions", headers=headers_a)
    assert listed.status_code == 200
    sessions = listed.json()
    assert len(sessions) == 1
    assert sessions[0]["id"] == session_id
    assert sessions[0]["message_count"] >= 2
    assert sessions[0]["last_message_preview"]

    # 2. Rename requires ownership (404 for user B, 200 for user A)
    assert (
        client.patch(
            f"/api/v1/chat/sessions/{session_id}",
            headers=headers_b,
            json={"title": "Hacked Title"},
        ).status_code
        == 404
    )
    renamed = client.patch(
        f"/api/v1/chat/sessions/{session_id}",
        headers=headers_a,
        json={"title": "  Ôn tập Observer Pattern  "},
    )
    assert renamed.status_code == 200
    assert renamed.json()["title"] == "Ôn tập Observer Pattern"
    assert renamed.json()["message_count"] >= 2

    # 3. Delete requires ownership (404 for user B, 204 for user A)
    assert (
        client.delete(
            f"/api/v1/chat/sessions/{session_id}",
            headers=headers_b,
        ).status_code
        == 404
    )
    deleted = client.delete(
        f"/api/v1/chat/sessions/{session_id}",
        headers=headers_a,
    )
    assert deleted.status_code == 204
    assert (
        client.get(
            f"/api/v1/chat/sessions/{session_id}/messages",
            headers=headers_a,
        ).status_code
        == 404
    )


def test_empty_chunks_fall_back_to_general_knowledge_prompt(client: TestClient):
    from app.services.rag import rag_service as rag_module
    from app.services.rag.llm_client import LLMError
    from app.services.rag.rag_service import (
        GENERAL_KNOWLEDGE_SYSTEM_PROMPT,
        SYSTEM_PROMPT,
    )

    assert "general knowledge" in SYSTEM_PROMPT.lower()
    assert "[NO_GROUNDING]" in SYSTEM_PROMPT

    headers = _register_and_auth(client, "tv4_hybrid@example.com", "Hybrid User")
    course_id = client.post(
        "/api/v1/courses", headers=headers, json={"name": "Hybrid Course"}
    ).json()["id"]

    captured: list[tuple[str, str]] = []

    class _GeneralKnowledgeLLM:
        async def generate(
            self, system_prompt: str, user_prompt: str, *, model_override=None, **kwargs
        ) -> str:
            if "plan retrieval queries" in system_prompt.lower():
                return '{"rewritten_query": "quicksort la gi", "sub_queries": ["quicksort la gi"], "cross_lingual_query": "what is quicksort", "intent": "specific"}'
            captured.append((system_prompt, user_prompt))
            return "Tài liệu chưa đề cập. Quicksort là thuật toán sắp xếp chia để trị."

    with patch.object(rag_module, "LLMClient", return_value=_GeneralKnowledgeLLM()):
        resp = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "quicksort là gì?"},
        )

    assert resp.status_code == 200
    data = resp.json()
    assert data["citations"] == []
    assert data["fallback"] is False
    assert "Quicksort" in data["answer"]
    assert len(captured) == 1
    assert captured[0][0] == GENERAL_KNOWLEDGE_SYSTEM_PROMPT
    assert "Study material excerpts:" not in captured[0][1]

    class _OfflineLLM:
        async def generate(
            self, system_prompt: str, user_prompt: str, *, model_override=None, **kwargs
        ) -> str:
            raise LLMError("offline")

    with patch.object(rag_module, "LLMClient", return_value=_OfflineLLM()):
        offline_resp = client.post(
            "/api/v1/chat",
            headers=headers,
            json={"course_id": course_id, "question": "quicksort là gì?"},
        )

    assert offline_resp.status_code == 200
    offline_data = offline_resp.json()
    assert offline_data["citations"] == []
    assert offline_data["fallback"] is True
    assert "không thể kết nối" in offline_data["answer"].lower()
