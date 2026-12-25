from __future__ import annotations

import logging
import math
from typing import Protocol

from app.core.config import get_settings
from app.core.vector_store import RetrievedChunk
from app.services.rag.bm25_retriever import compute_lexical_overlap

logger = logging.getLogger(__name__)

SUPPORTED_RERANKER_PROVIDERS: tuple[str, ...] = ("bge-m3", "minilm", "none")


class Reranker(Protocol):
    @property
    def is_neural(self) -> bool: ...

    def rerank(
        self,
        query: str,
        chunks: list[RetrievedChunk],
        top_k: int,
        *,
        extra_queries: list[str] | None = None,
    ) -> list[RetrievedChunk]: ...


def _detect_cuda() -> bool:
    try:
        import torch

        return bool(torch.cuda.is_available())
    except Exception:
        return False


class RRFLexicalFallbackReranker:
    """Deterministic lightweight reranker combining RRF score and lexical overlap."""

    @property
    def is_neural(self) -> bool:
        return False

    def rerank(
        self,
        query: str,
        chunks: list[RetrievedChunk],
        top_k: int,
        *,
        extra_queries: list[str] | None = None,
    ) -> list[RetrievedChunk]:
        if not chunks or top_k <= 0:
            return []

        queries = [q for q in (query, *(extra_queries or ())) if q and q.strip()]
        scored: list[RetrievedChunk] = []
        for rank_idx, ch in enumerate(chunks):
            overlap = max(
                (compute_lexical_overlap(q, ch.content) for q in queries),
                default=0.0,
            )
            rrf_part = ch.rrf_score if ch.rrf_score > 0.0 else (1.0 / (60.0 + rank_idx + 1))
            # Scale overlap gently alongside RRF so exact terminology floats cleanly to the top
            ch.rerank_score = round((rrf_part * 30.0) + (overlap * 0.65), 6)
            scored.append(ch)

        scored.sort(key=lambda c: c.rerank_score or 0.0, reverse=True)
        return scored[:top_k]


class CrossEncoderReranker:
    """
    Multilingual Cross-Encoder reranker supporting:
    - `bge-m3` (default): `BAAI/bge-reranker-v2-m3`
    - `minilm` (lightweight): `cross-encoder/ms-marco-MiniLM-L-6-v2`
    Automatically falls back to `RRFLexicalFallbackReranker` if loading/scoring fails.
    """

    def __init__(self, provider: str | None = None) -> None:
        settings = get_settings()
        self.provider = (provider or settings.reranker_provider).strip().lower()
        has_cuda = _detect_cuda()
        if self.provider in ("minilm", "ms-marco-minilm-l-6-v2"):
            self.model_name = settings.reranker_minilm_model
        elif not has_cuda and self.provider in ("bge-m3", "bge"):
            logger.info(
                "No CUDA GPU detected; using lightweight reranker '%s' on CPU instead of '%s'.",
                settings.reranker_minilm_model,
                settings.reranker_bge_model,
            )
            self.provider = "minilm"
            self.model_name = settings.reranker_minilm_model
        else:
            self.model_name = settings.reranker_bge_model
        self._model = None
        self._load_failed = False
        self._fallback = RRFLexicalFallbackReranker()

    @property
    def is_neural(self) -> bool:
        return self._model is not None and not self._load_failed

    @staticmethod
    def _normalize_score(raw: float) -> float:
        """Normalize raw logits outside [0, 1] via sigmoid so all models share [0, 1]."""
        if 0.0 <= raw <= 1.0:
            return raw
        clamped = max(-50.0, min(50.0, raw))
        return 1.0 / (1.0 + math.exp(-clamped))

    def _get_model(self):
        if self._load_failed:
            return None
        if self._model is not None:
            return self._model

        try:
            from sentence_transformers import CrossEncoder

            if _detect_cuda():
                import torch

                logger.info("Loading CrossEncoder %s on CUDA FP16", self.model_name)
                self._model = CrossEncoder(
                    self.model_name,
                    device="cuda",
                    automodel_args={"torch_dtype": torch.float16},
                )
            else:
                logger.info("Loading CrossEncoder %s on CPU", self.model_name)
                self._model = CrossEncoder(self.model_name, device="cpu")
            return self._model
        except Exception as exc:
            logger.warning(
                "Unable to load CrossEncoder %s (%s); falling back to RRF+lexical reranker.",
                self.model_name,
                exc,
            )
            self._load_failed = True
            return None

    def rerank(
        self,
        query: str,
        chunks: list[RetrievedChunk],
        top_k: int,
        *,
        extra_queries: list[str] | None = None,
    ) -> list[RetrievedChunk]:
        if not chunks or top_k <= 0:
            return []

        model = self._get_model()
        if model is None:
            return self._fallback.rerank(
                query, chunks, top_k, extra_queries=extra_queries
            )

        try:
            all_queries = list(
                dict.fromkeys(
                    q.strip()
                    for q in (query, *(extra_queries or ()))
                    if q and q.strip()
                )
            )
            best_scores = [-1.0] * len(chunks)
            for q_text in all_queries:
                pairs = [(q_text, ch.content) for ch in chunks]
                scores = model.predict(pairs)
                for idx, score in enumerate(scores):
                    norm_score = self._normalize_score(float(score))
                    if norm_score > best_scores[idx]:
                        best_scores[idx] = norm_score
            for ch, score in zip(chunks, best_scores):
                ch.rerank_score = score
            ranked = sorted(chunks, key=lambda c: c.rerank_score or -1e9, reverse=True)
            return ranked[:top_k]
        except Exception as exc:
            logger.warning("CrossEncoder scoring failed (%s); using RRF fallback.", exc)
            return self._fallback.rerank(
                query, chunks, top_k, extra_queries=extra_queries
            )


_reranker_override: Reranker | None = None
_reranker_instance: Reranker | None = None


def get_reranker(provider: str | None = None) -> Reranker:
    if _reranker_override is not None:
        return _reranker_override

    settings = get_settings()
    resolved = (provider or settings.reranker_provider).strip().lower()
    # Skip heavy model downloads in offline test mode (`LLM_PROVIDER=none`) or when disabled
    if (
        not settings.reranker_enabled
        or resolved == "none"
        or settings.llm_provider.strip().lower() == "none"
    ):
        return RRFLexicalFallbackReranker()

    global _reranker_instance
    if _reranker_instance is None:
        _reranker_instance = CrossEncoderReranker(provider=resolved)
    return _reranker_instance


def set_reranker(reranker: Reranker | None) -> None:
    """Allow tests to inject a deterministic reranker."""
    global _reranker_override, _reranker_instance
    _reranker_override = reranker
    if reranker is None:
        _reranker_instance = None
