from __future__ import annotations

import asyncio
import json
import logging
import re
from dataclasses import dataclass

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.vector_store import ChromaVectorStore, RetrievedChunk, get_vector_store
from app.models.document import Document, DocumentChunk, DocumentStatus
from app.services.documents.embedder import Embedder, get_embedder
from app.services.rag.bm25_retriever import (
    BM25Index,
    BM25Retriever,
    compute_lexical_overlap,
    strip_vietnamese_accents,
)
from app.services.rag.llm_client import LLMClient, LLMError
from app.services.rag.reranker import Reranker, get_reranker

logger = logging.getLogger(__name__)


@dataclass
class QueryPlan:
    rewritten_query: str
    sub_queries: list[str]
    cross_lingual_query: str | None = None
    intent: str = "specific"  # "specific" | "overview"


@dataclass
class RetrievalResult:
    chunks: list[RetrievedChunk]
    rewritten_query: str
    sub_queries: list[str]
    crag_round_2_triggered: bool = False
    intent: str = "specific"


def clean_query(text: str) -> str:
    return " ".join(text.strip().split())


def rewrite_query_with_history(
    question: str,
    history_user_questions: list[str],
) -> str:
    """
    Domain-agnostic structural fallback rewrite when LLM planning is unavailable.
    Combines short follow-up turns (<= 6 words) with the previous user question.
    """
    cleaned = clean_query(question)
    if not history_user_questions:
        return cleaned
    if len(cleaned.split()) > 6:
        return cleaned
    previous = clean_query(history_user_questions[-1])
    if not previous or previous.lower() == cleaned.lower():
        return cleaned
    return f"{previous} — {cleaned}"


def decompose_multi_intent(question: str, max_parts: int = 3) -> list[str]:
    """Language-agnostic structural split on punctuation (`?`, `;`)."""
    cleaned = clean_query(question)
    if not cleaned:
        return []
    segments = [clean_query(s) for s in re.split(r"[?;]+", cleaned) if clean_query(s)]
    return segments[:max_parts] if segments else [cleaned]


def rrf_fuse(
    ranked_lists: list[list[RetrievedChunk]],
    *,
    rrf_k: int = 60,
) -> list[RetrievedChunk]:
    """Reciprocal Rank Fusion merging Dense + BM25 + multi-query channels."""
    scores: dict[str, float] = {}
    best_chunk: dict[str, RetrievedChunk] = {}

    for ranked in ranked_lists:
        for rank_idx, chunk in enumerate(ranked):
            cid = chunk.chunk_id
            scores[cid] = scores.get(cid, 0.0) + (1.0 / (rrf_k + rank_idx + 1))
            existing = best_chunk.get(cid)
            if existing is None:
                best_chunk[cid] = chunk
            else:
                # Keep the best observed dense distance and BM25 score across channels
                existing.distance = min(existing.distance, chunk.distance)
                existing.bm25_score = max(existing.bm25_score, chunk.bm25_score)

    fused: list[RetrievedChunk] = []
    for cid, score in scores.items():
        ch = best_chunk[cid]
        ch.rrf_score = round(score, 6)
        fused.append(ch)

    fused.sort(key=lambda c: c.rrf_score, reverse=True)
    return fused


class CorrectiveRetriever:
    """
    Hybrid Advanced RAG + Corrective RAG (CRAG) retriever:
    1. Contextual query rewrite + multi-intent decomposition + bilingual expansion
    2. Hybrid Round 1: Dense (ChromaDB cosine w/ distance gate) + Sparse (Vietnamese BM25)
    3. RRF Fusion
    4. Relevance Gate (drops out-of-scope queries so LLM never hallucinates citations)
    5. Round 2 CRAG expansion when Round 1 confidence is weak
    6. Cross-Encoder Reranker (`bge-m3` / `minilm`, auto-fallback to RRF+lexical)
    """

    def __init__(
        self,
        db: Session,
        llm_client: LLMClient | None = None,
        embedder: Embedder | None = None,
        vector_store: ChromaVectorStore | None = None,
        reranker: Reranker | None = None,
    ) -> None:
        self.db = db
        self.settings = get_settings()
        self.llm = llm_client
        self.embedder = embedder
        self.vector_store = vector_store
        self.reranker = reranker
        self.bm25 = BM25Retriever(db)

    def _get_embedder(self, embedding_provider: str | None = None) -> Embedder:
        return self.embedder or get_embedder(embedding_provider)

    def _get_vector_store(self) -> ChromaVectorStore:
        return self.vector_store or get_vector_store()

    def _get_reranker(self) -> Reranker:
        return self.reranker or get_reranker()

    async def _run_hybrid_round(
        self,
        queries: list[str],
        *,
        user_id: str,
        course_id: str | None,
        document_ids: list[str] | None,
        candidate_k: int,
        embedder: Embedder,
        vstore: ChromaVectorStore,
        bm25_index: BM25Index | None,
    ) -> tuple[list[list[RetrievedChunk]], list[RetrievedChunk], list[RetrievedChunk]]:
        ranked_lists: list[list[RetrievedChunk]] = []
        all_dense: list[RetrievedChunk] = []
        all_bm25: list[RetrievedChunk] = []

        for q_text in queries:
            def _dense_search(text: str) -> list[RetrievedChunk]:
                q_vec = embedder.embed_query(text)
                return vstore.query(
                    query_embedding=q_vec,
                    user_id=user_id,
                    course_id=course_id,
                    document_ids=document_ids,
                    top_k=candidate_k,
                    max_distance=self.settings.rag_max_distance,
                )

            try:
                dense_hits = await asyncio.to_thread(_dense_search, q_text)
                if dense_hits:
                    ranked_lists.append(dense_hits)
                    all_dense.extend(dense_hits)
            except Exception as exc:
                logger.warning("Dense retrieval failed for query '%s': %s", q_text[:60], exc)

            if bm25_index is not None and len(bm25_index) > 0:
                bm25_hits = await asyncio.to_thread(bm25_index.search, q_text, candidate_k)
                if bm25_hits:
                    ranked_lists.append(bm25_hits)
                    all_bm25.extend(bm25_hits)

        return ranked_lists, all_dense, all_bm25

    async def _plan_query(
        self,
        question: str,
        history_user_questions: list[str],
        *,
        model_override: str | None = None,
    ) -> QueryPlan:
        """
        Domain-agnostic LLM query planner returning:
        - `rewritten_query`: standalone query resolved against chat history
        - `sub_queries`: up to 3 focused sub-queries for multi-intent questions
        - `cross_lingual_query`: concise equivalent query in English/Vietnamese for cross-lingual matching
        - `intent`: "overview" (whole-document summary/outline) or "specific"
        Falls back cleanly to purely structural helpers when LLM is disabled or fails.
        """
        fallback_rewritten = rewrite_query_with_history(question, history_user_questions)
        fallback_plan = QueryPlan(
            rewritten_query=fallback_rewritten,
            sub_queries=decompose_multi_intent(fallback_rewritten),
            cross_lingual_query=None,
            intent="specific",
        )
        if not self.llm or self.settings.llm_provider.strip().lower() == "none":
            return fallback_plan

        recent_history = (
            "\n".join(f"- {clean_query(h)[:200]}" for h in history_user_questions[-2:])
            or "(none)"
        )
        system_prompt = (
            "You plan retrieval queries for a study assistant working on ANY academic subject "
            "and ANY language. Return ONLY a JSON object with keys:\n"
            '- "rewritten_query": standalone search query resolving pronouns/ellipsis using history.\n'
            '- "sub_queries": array of 1 to 3 concise focused search queries.\n'
            '- "cross_lingual_query": concise translation/equivalent keywords in English if the '
            "question is non-English (or Vietnamese if English), else empty string.\n"
            '- "intent": "overview" if the student asks to summarize/outline the whole document, '
            'else "specific".'
        )
        user_prompt = (
            f"Recent student turns:\n{recent_history}\n\n"
            f"Current question: {clean_query(question)}"
        )
        try:
            raw = await self.llm.generate(
                system_prompt,
                user_prompt,
                model_override=model_override,
                max_output_tokens=200,
                disable_thinking=True,
            )
            match = re.search(r"\{.*\}", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if not isinstance(parsed, dict):
                return fallback_plan

            rewritten = clean_query(str(parsed.get("rewritten_query") or "")) or fallback_rewritten
            raw_subs = parsed.get("sub_queries")
            sub_queries: list[str] = []
            if isinstance(raw_subs, list):
                for item in raw_subs:
                    s = clean_query(str(item))
                    if s and s not in sub_queries:
                        sub_queries.append(s)
            if not sub_queries:
                sub_queries = decompose_multi_intent(rewritten)
            sub_queries = sub_queries[:3]

            cross_raw = clean_query(str(parsed.get("cross_lingual_query") or ""))
            cross_lingual = cross_raw if cross_raw and cross_raw.lower() != rewritten.lower() else None

            intent_raw = str(parsed.get("intent") or "specific").strip().lower()
            intent = "overview" if intent_raw == "overview" else "specific"

            return QueryPlan(
                rewritten_query=rewritten,
                sub_queries=sub_queries,
                cross_lingual_query=cross_lingual,
                intent=intent,
            )
        except (LLMError, ValueError, json.JSONDecodeError) as exc:
            logger.debug("Query planner fell back to structural heuristics: %s", exc)
            return fallback_plan

    def _sample_document_overview(
        self,
        *,
        user_id: str,
        course_id: str | None,
        document_ids: list[str] | None,
        top_k: int,
    ) -> list[RetrievedChunk]:
        """Evenly sample chunks across the full span of selected READY documents."""
        if top_k <= 0:
            return []
        q = (
            self.db.query(DocumentChunk, Document)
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

        rows = q.order_by(Document.created_at.asc(), DocumentChunk.chunk_index.asc()).all()
        if not rows:
            return []

        if len(rows) <= top_k:
            chosen = rows
        elif top_k == 1:
            chosen = [rows[0]]
        else:
            step = (len(rows) - 1) / float(top_k - 1)
            indices = sorted({min(len(rows) - 1, round(i * step)) for i in range(top_k)})
            chosen = [rows[idx] for idx in indices]

        return [
            RetrievedChunk(
                chunk_id=chunk.id,
                content=chunk.content,
                document_id=doc.id,
                document_name=doc.filename,
                course_id=doc.course_id,
                user_id=doc.user_id,
                page_number=chunk.page_number,
                chunk_index=chunk.chunk_index,
                distance=0.5,
            )
            for chunk, doc in chosen
        ]

    async def _llm_expand_query(
        self,
        question: str,
        *,
        model_override: str | None = None,
    ) -> str | None:
        if not self.llm or self.settings.llm_provider.strip().lower() == "none":
            return None
        try:
            raw = await self.llm.generate(
                "You expand student search queries with concise domain-relevant keywords "
                "across any language matching the study material. Return ONLY a single short search query line.",
                f"Expand keywords for document retrieval: {question}",
                model_override=model_override,
                max_output_tokens=80,
                disable_thinking=True,
            )
            cleaned = clean_query(raw)
            return cleaned if cleaned and len(cleaned) <= 220 else None
        except LLMError:
            return None

    async def retrieve(
        self,
        *,
        question: str,
        user_id: str,
        course_id: str | None = None,
        document_ids: list[str] | None = None,
        history_user_questions: list[str] | None = None,
        top_k: int | None = None,
        embedding_provider: str | None = None,
        model_override: str | None = None,
    ) -> RetrievalResult:
        k = top_k or self.settings.rag_top_k
        candidate_k = max(k, self.settings.rag_candidate_k)
        history = history_user_questions or []
        cleaned_question = clean_query(question)

        # Build BM25 index ONCE per request (thread-safe plain tuples; zero DB access in worker threads)
        bm25_index: BM25Index | None = None
        if self.settings.rag_hybrid_enabled:
            bm25_index = self.bm25.build_index(
                user_id=user_id,
                course_id=course_id,
                document_ids=document_ids,
            )

        embedder = self._get_embedder(embedding_provider)
        vstore = self._get_vector_store()

        # Fast-path Round 1 using structural query before spending an LLM planner call
        initial_rewritten = rewrite_query_with_history(cleaned_question, history)
        initial_subs = decompose_multi_intent(initial_rewritten)
        round1_queries = list(dict.fromkeys([initial_rewritten, *initial_subs]))
        all_queries: list[str] = list(round1_queries)

        ranked_lists, dense_hits, bm25_hits = await self._run_hybrid_round(
            round1_queries,
            user_id=user_id,
            course_id=course_id,
            document_ids=document_ids,
            candidate_k=candidate_k,
            embedder=embedder,
            vstore=vstore,
            bm25_index=bm25_index,
        )

        has_strong_lexical_hit = (
            len(bm25_hits) >= 2
            and compute_lexical_overlap(cleaned_question, bm25_hits[0].content) >= 0.35
        )
        # Skip LLM planner when a standalone single-intent question already matches strongly
        should_plan = bool(
            self.llm
            and self.settings.llm_provider.strip().lower() != "none"
            and (
                bool(history)
                or len(initial_subs) > 1
                or not has_strong_lexical_hit
            )
        )

        plan = QueryPlan(
            rewritten_query=initial_rewritten,
            sub_queries=initial_subs,
            cross_lingual_query=None,
            intent="specific",
        )
        planner_added_queries = False
        crag_round_2 = False

        if should_plan:
            plan = await self._plan_query(
                cleaned_question,
                history,
                model_override=model_override,
            )
            planned_queries: list[str] = []
            for q_cand in [plan.rewritten_query, *plan.sub_queries, plan.cross_lingual_query or ""]:
                qc = clean_query(q_cand)
                if qc and qc not in all_queries and qc not in planned_queries:
                    planned_queries.append(qc)
            if planned_queries:
                planner_added_queries = True
                crag_round_2 = True
                all_queries.extend(planned_queries)
                p_lists, p_dense, p_bm25 = await self._run_hybrid_round(
                    planned_queries,
                    user_id=user_id,
                    course_id=course_id,
                    document_ids=document_ids,
                    candidate_k=candidate_k,
                    embedder=embedder,
                    vstore=vstore,
                    bm25_index=bm25_index,
                )
                ranked_lists.extend(p_lists)
                dense_hits.extend(p_dense)
                bm25_hits.extend(p_bm25)

        rewritten = plan.rewritten_query
        sub_queries = plan.sub_queries

        # For overview / whole-document summary queries, blend in evenly sampled chunks
        if plan.intent == "overview":
            sampled = self._sample_document_overview(
                user_id=user_id,
                course_id=course_id,
                document_ids=document_ids,
                top_k=k,
            )
            if sampled:
                ranked_lists.append(sampled)

        # Round 2 CRAG keyword expansion only if planner did not already expand Round 1
        best_dense = min((c.distance for c in dense_hits), default=1.0)
        needs_round_2 = (
            self.settings.rag_crag_enabled
            and plan.intent != "overview"
            and not planner_added_queries
            and (
                len(ranked_lists) == 0
                or (dense_hits and best_dense > self.settings.rag_crag_weak_distance)
                or (not dense_hits and len(bm25_hits) < 2)
            )
        )
        if needs_round_2:
            expanded = await self._llm_expand_query(
                rewritten,
                model_override=model_override,
            )
            if not expanded:
                # Lightweight accent-stripped fallback expansion
                plain_q = strip_vietnamese_accents(rewritten)
                expanded = plain_q if plain_q != rewritten.lower() else None
            if expanded and expanded not in all_queries:
                crag_round_2 = True
                all_queries.append(expanded)
                r2_lists, r2_dense, r2_bm25 = await self._run_hybrid_round(
                    [expanded],
                    user_id=user_id,
                    course_id=course_id,
                    document_ids=document_ids,
                    candidate_k=candidate_k,
                    embedder=embedder,
                    vstore=vstore,
                    bm25_index=bm25_index,
                )
                ranked_lists.extend(r2_lists)
                dense_hits.extend(r2_dense)
                bm25_hits.extend(r2_bm25)

        fused = rrf_fuse(ranked_lists, rrf_k=self.settings.rag_rrf_k)
        if not fused:
            return RetrievalResult(
                chunks=[],
                rewritten_query=rewritten,
                sub_queries=sub_queries,
                crag_round_2_triggered=crag_round_2,
                intent=plan.intent,
            )

        # Lexical Relevance Gate when dense retrieval returned nothing (non-overview)
        if not dense_hits and plan.intent != "overview":
            gate_queries = list(dict.fromkeys([cleaned_question, *all_queries]))
            fused = [
                ch
                for ch in fused
                if any(compute_lexical_overlap(q, ch.content) >= 0.2 for q in gate_queries)
            ]
            if not fused:
                return RetrievalResult(
                    chunks=[],
                    rewritten_query=rewritten,
                    sub_queries=sub_queries,
                    crag_round_2_triggered=crag_round_2,
                    intent=plan.intent,
                )

        # Cap candidates sent to Cross-Encoder to keep CPU reranking fast
        rerank_pool = fused[: max(k, self.settings.rag_rerank_top_n)]
        extra_queries = [plan.cross_lingual_query] if plan.cross_lingual_query else None
        reranker = self._get_reranker()
        reranked = await asyncio.to_thread(
            lambda: reranker.rerank(
                rewritten,
                rerank_pool,
                top_k=k,
                extra_queries=extra_queries,
            )
        )

        # Neural Relevance Gate: drop clearly irrelevant chunks across ANY subject/language
        if (
            getattr(reranker, "is_neural", False)
            and plan.intent != "overview"
            and self.settings.rag_reranker_min_score > 0
        ):
            reranked = [
                ch
                for ch in reranked
                if (ch.rerank_score or 0.0) >= self.settings.rag_reranker_min_score
            ]

        return RetrievalResult(
            chunks=reranked,
            rewritten_query=rewritten,
            sub_queries=sub_queries,
            crag_round_2_triggered=crag_round_2,
            intent=plan.intent,
        )


class CorrectiveRAGAssistant:
    """Advanced RAG helper utilities for 3-level questions, 2-level hints, and rubric grading."""

    def __init__(self, llm_client: LLMClient | None = None) -> None:
        self.llm = llm_client or LLMClient()

    async def generate_tiered_questions(
        self,
        excerpts: list[RetrievedChunk],
        num_questions: int = 3,
    ) -> list[dict]:
        """Generate questions across 3 levels: `nhan_biet`, `thong_hieu`, `van_dung`."""
        context = "\n\n".join(
            f"[Source {i} | Page {ch.page_number}]\n{ch.content}"
            for i, ch in enumerate(excerpts, start=1)
        )
        system_prompt = (
            "Generate study questions across 3 cognitive levels: nhan_biet (recall), "
            "thong_hieu (understand), van_dung (apply). Return ONLY a JSON array with keys: "
            "level, question, answer, source_page."
        )
        try:
            raw = await self.llm.generate(
                system_prompt,
                f"Create {num_questions} tiered questions from:\n\n{context}",
            )
            match = re.search(r"\[.*\]", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if isinstance(parsed, list):
                return parsed
        except (LLMError, ValueError, json.JSONDecodeError):
            pass
        return []

    async def generate_two_level_hints(
        self,
        question: str,
        excerpt: str,
        page_number: int,
    ) -> dict[str, str]:
        """Return Level 1 conceptual cue and Level 2 targeted citation hint."""
        try:
            raw = await self.llm.generate(
                "Return ONLY JSON with keys: hint_level_1 (conceptual clue), "
                "hint_level_2 (specific guidance pointing to the textbook page).",
                f"Question: {question}\nPage {page_number} excerpt: {excerpt}",
            )
            match = re.search(r"\{.*\}", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if isinstance(parsed, dict) and "hint_level_1" in parsed:
                return {
                    "hint_level_1": str(parsed["hint_level_1"]),
                    "hint_level_2": str(parsed.get("hint_level_2", "")),
                }
        except (LLMError, ValueError, json.JSONDecodeError):
            pass
        return {
            "hint_level_1": "Hãy nhớ lại định nghĩa và các đặc điểm cốt lõi của khái niệm này.",
            "hint_level_2": f"Xem lại đoạn giải thích liên quan tại trang {page_number} trong giáo trình.",
        }

    async def grade_reference_answer(
        self,
        question: str,
        student_answer: str,
        reference_excerpt: str,
    ) -> dict[str, object]:
        """Score a student's free-form answer against a grounded textbook excerpt."""
        try:
            raw = await self.llm.generate(
                "Grade the student answer strictly against the reference excerpt. "
                "Return ONLY JSON: {score: 0..100, feedback: string}.",
                f"Question: {question}\nReference: {reference_excerpt}\nStudent: {student_answer}",
            )
            match = re.search(r"\{.*\}", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if isinstance(parsed, dict) and "score" in parsed:
                return {
                    "score": max(0, min(100, int(parsed["score"]))),
                    "feedback": str(parsed.get("feedback", "")),
                }
        except (LLMError, ValueError, json.JSONDecodeError):
            pass
        overlap = compute_lexical_overlap(reference_excerpt, student_answer)
        return {
            "score": int(round(overlap * 100)),
            "feedback": "Chấm điểm tham khảo theo độ khớp từ khóa với đoạn trích giáo trình.",
        }
