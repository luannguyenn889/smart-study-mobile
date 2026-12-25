from __future__ import annotations

import math
import re
import unicodedata
from collections import Counter

from sqlalchemy.orm import Session

from app.core.vector_store import RetrievedChunk
from app.models.document import Document, DocumentChunk, DocumentStatus

_WORD_RE = re.compile(r"[^\W_]+", re.UNICODE)

# Pure grammatical Vietnamese & English stopwords (both accented & accent-stripped forms).
# Content-bearing academic terms (e.g., "học", "phân", "câu", "bài", "trang") are kept
# so retrieval works accurately across all disciplines.
STOPWORDS: frozenset[str] = frozenset(
    {
        "va", "và", "la", "là", "cua", "của", "cho", "co", "có", "khong", "không",
        "cac", "các", "mot", "một", "nhung", "những", "nay", "này", "do", "đó",
        "trong", "khi", "thi", "thì", "de", "để", "duoc", "được", "boi", "bởi",
        "voi", "với", "nhu", "như", "tu", "từ", "den", "đến", "ve", "về", "hay",
        "hoac", "hoặc", "nen", "nên", "ma", "mà", "con", "còn", "se", "sẽ", "da",
        "đã", "dang", "đang", "bi", "bị", "theo", "tren", "trên", "duoi", "dưới",
        "ban", "bạn", "toi", "tôi", "gi", "gì", "sao", "nao",
        "nào", "the", "thế", "nhe", "nhé",
        "o", "ở", "tai", "tại", "ra", "vao", "vào", "len", "lên", "xuong", "xuống",
        "is", "are", "was", "were", "be", "been", "being", "a", "an", "the",
        "and", "or", "but", "if", "then", "else", "when", "what", "how", "why",
        "which", "who", "whom", "in", "on", "at", "to", "for", "of", "with",
        "by", "from", "as", "into", "about", "can", "could", "should", "would",
        "do", "does", "did", "it", "its", "this", "that", "these", "those",
    }
)


def strip_vietnamese_accents(text: str) -> str:
    """Convert Vietnamese accented text into lowercase ASCII-friendly text."""
    replaced = text.replace("đ", "d").replace("Đ", "D")
    decomposed = unicodedata.normalize("NFKD", replaced)
    return "".join(ch for ch in decomposed if not unicodedata.combining(ch)).lower()


def tokenize_vietnamese(
    text: str,
    *,
    include_unaccented: bool = True,
    filter_stopwords: bool = True,
) -> list[str]:
    """
    Tokenize multilingual text (Vietnamese accented/unaccented & other languages) for BM25:
    - Keeps accented tokens AND optional accent-stripped equivalents.
    - Preserves numeric, acronym, and domain terminology tokens across any subject.
    - Filters pure grammatical stopwords.
    """
    tokens: list[str] = []
    for raw in _WORD_RE.findall(text.lower()):
        if len(raw) <= 1 and not raw.isdigit():
            continue
        plain = strip_vietnamese_accents(raw)
        if filter_stopwords and (raw in STOPWORDS or plain in STOPWORDS):
            continue
        tokens.append(raw)
        if include_unaccented and plain != raw:
            tokens.append(plain)
    return tokens


def compute_lexical_overlap(query: str, text: str) -> float:
    """Return fraction of meaningful query tokens appearing in `text` (0.0..1.0)."""
    q_tokens = set(tokenize_vietnamese(query, include_unaccented=True))
    if not q_tokens:
        return 0.0
    d_tokens = set(tokenize_vietnamese(text, include_unaccented=True))
    # Group accented/unaccented pairs by comparing unaccented canonical roots
    q_roots = {strip_vietnamese_accents(t) for t in q_tokens}
    d_roots = {strip_vietnamese_accents(t) for t in d_tokens}
    matched = len(q_roots & d_roots)
    return matched / len(q_roots) if q_roots else 0.0


def bm25_score_documents(
    query: str,
    documents: list[tuple[str, str]],
    *,
    k1: float = 1.5,
    b: float = 0.75,
) -> list[tuple[str, float]]:
    """
    Score `(doc_id, content)` pairs using pure-Python Okapi BM25.
    Returns `(doc_id, score)` sorted descending, omitting zero-score docs.
    """
    q_tokens = tokenize_vietnamese(query, include_unaccented=True)
    if not q_tokens or not documents:
        return []

    tokenized_docs: list[tuple[str, list[str]]] = [
        (doc_id, tokenize_vietnamese(content, include_unaccented=True))
        for doc_id, content in documents
    ]
    n_docs = len(tokenized_docs)
    avgdl = sum(len(toks) for _, toks in tokenized_docs) / max(1, n_docs)

    doc_freqs: Counter[str] = Counter()
    for _, toks in tokenized_docs:
        for unique_tok in set(toks):
            doc_freqs[unique_tok] += 1

    unique_q = list(dict.fromkeys(q_tokens))
    scored: list[tuple[str, float]] = []
    for doc_id, toks in tokenized_docs:
        if not toks:
            continue
        tf_map = Counter(toks)
        dl = len(toks)
        score = 0.0
        for term in unique_q:
            tf = tf_map.get(term, 0)
            if tf == 0:
                continue
            df = doc_freqs.get(term, 0)
            idf = math.log(((n_docs - df + 0.5) / (df + 0.5)) + 1.0)
            denom = tf + k1 * (1.0 - b + b * (dl / max(avgdl, 1e-6)))
            score += idf * ((tf * (k1 + 1.0)) / denom)
        if score > 0.0:
            scored.append((doc_id, score))

    scored.sort(key=lambda item: item[1], reverse=True)
    return scored


class BM25Index:
    """
    Thread-safe, pre-tokenized in-memory Okapi BM25 index built from a single DB query.
    Stores only plain strings/ints/counters (no SQLAlchemy Session reference) so it can
    safely run inside `asyncio.to_thread(...)` across multiple sub-queries.
    """

    def __init__(
        self,
        entries: list[tuple[str, str, str, str, str, str, int, int]],
        *,
        k1: float = 1.5,
        b: float = 0.75,
    ) -> None:
        self.k1 = k1
        self.b = b
        self._entries = entries  # (chunk_id, content, doc_id, doc_name, course_id, user_id, page, idx)
        self._tf_maps: list[Counter[str]] = []
        self._doc_lengths: list[int] = []
        self._doc_freqs: Counter[str] = Counter()

        total_len = 0
        for item in entries:
            toks = tokenize_vietnamese(item[1], include_unaccented=True)
            dl = len(toks)
            total_len += dl
            self._doc_lengths.append(dl)
            tf_map = Counter(toks)
            self._tf_maps.append(tf_map)
            for unique_tok in tf_map:
                self._doc_freqs[unique_tok] += 1

        self._n_docs = len(entries)
        self._avgdl = total_len / max(1, self._n_docs)

    def __len__(self) -> int:
        return self._n_docs

    def search(self, query: str, top_k: int = 12) -> list[RetrievedChunk]:
        if not self._entries or not query.strip() or top_k <= 0:
            return []
        q_tokens = tokenize_vietnamese(query, include_unaccented=True)
        if not q_tokens:
            return []

        unique_q = list(dict.fromkeys(q_tokens))
        scored: list[tuple[int, float]] = []
        n_docs = self._n_docs
        k1 = self.k1
        b = self.b
        avgdl = max(self._avgdl, 1e-6)

        for idx, tf_map in enumerate(self._tf_maps):
            dl = self._doc_lengths[idx]
            if dl == 0:
                continue
            score = 0.0
            for term in unique_q:
                tf = tf_map.get(term, 0)
                if tf == 0:
                    continue
                df = self._doc_freqs.get(term, 0)
                idf = math.log(((n_docs - df + 0.5) / (df + 0.5)) + 1.0)
                denom = tf + k1 * (1.0 - b + b * (dl / avgdl))
                score += idf * ((tf * (k1 + 1.0)) / denom)
            if score > 0.0:
                scored.append((idx, score))

        scored.sort(key=lambda item: item[1], reverse=True)
        results: list[RetrievedChunk] = []
        for idx, score in scored[:top_k]:
            chunk_id, content, doc_id, doc_name, course_id, user_id, page_number, chunk_index = self._entries[idx]
            results.append(
                RetrievedChunk(
                    chunk_id=chunk_id,
                    content=content,
                    document_id=doc_id,
                    document_name=doc_name,
                    course_id=course_id,
                    user_id=user_id,
                    page_number=page_number,
                    chunk_index=chunk_index,
                    distance=1.0,
                    bm25_score=score,
                )
            )
        return results


class BM25Retriever:
    """Sparse lexical retriever running Vietnamese-aware BM25 over READY `DocumentChunk`s."""

    def __init__(self, db: Session, k1: float = 1.5, b: float = 0.75) -> None:
        self.db = db
        self.k1 = k1
        self.b = b

    def build_index(
        self,
        user_id: str,
        course_id: str | None = None,
        document_ids: list[str] | None = None,
    ) -> BM25Index:
        q = (
            self.db.query(
                DocumentChunk.id,
                DocumentChunk.content,
                Document.id,
                Document.filename,
                Document.course_id,
                Document.user_id,
                DocumentChunk.page_number,
                DocumentChunk.chunk_index,
            )
            .join(Document, DocumentChunk.document_id == Document.id)
            .filter(
                Document.user_id == user_id,
                Document.status == DocumentStatus.READY,
            )
        )
        if course_id:
            q = q.filter(Document.course_id == course_id)
        if document_ids:
            q = q.filter(Document.id.in_(document_ids))

        rows = q.all()
        entries = [
            (
                str(r[0]),
                str(r[1] or ""),
                str(r[2]),
                str(r[3]),
                str(r[4]),
                str(r[5]),
                int(r[6]),
                int(r[7]),
            )
            for r in rows
        ]
        return BM25Index(entries, k1=self.k1, b=self.b)

    def search(
        self,
        query: str,
        user_id: str,
        course_id: str | None = None,
        document_ids: list[str] | None = None,
        top_k: int = 12,
    ) -> list[RetrievedChunk]:
        if not query.strip() or top_k <= 0:
            return []
        return self.build_index(
            user_id=user_id,
            course_id=course_id,
            document_ids=document_ids,
        ).search(query, top_k=top_k)
