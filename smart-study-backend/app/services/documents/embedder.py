from __future__ import annotations

import logging
import math
import time
from concurrent.futures import ThreadPoolExecutor
from typing import Protocol

import httpx

from app.core.config import get_settings

logger = logging.getLogger(__name__)

SUPPORTED_EMBEDDING_PROVIDERS: tuple[str, ...] = ("e5-small", "local", "gemini")


class Embedder(Protocol):
    def embed_texts(self, texts: list[str]) -> list[list[float]]: ...
    def embed_query(self, text: str) -> list[float]: ...


def _l2_normalize(vector: list[float]) -> list[float]:
    norm = math.sqrt(sum(v * v for v in vector))
    if norm <= 0.0:
        return vector
    return [v / norm for v in vector]


def _detect_cuda() -> bool:
    try:
        import torch

        return bool(torch.cuda.is_available())
    except Exception:
        return False


class E5SmallEmbedder:
    """
    Default local multilingual embedder: `intfloat/multilingual-e5-small`.
    - Automatically prepends `query: ` for queries and `passage: ` for passages.
    - Uses CUDA FP16 when a GPU is available, or ONNX on CPU (with PyTorch CPU fallback).
    """

    def __init__(
        self,
        model_name: str | None = None,
        use_onnx_cpu: bool | None = None,
    ) -> None:
        settings = get_settings()
        self.model_name = model_name or settings.embedding_model
        self.use_onnx_cpu = (
            settings.embedding_use_onnx_cpu if use_onnx_cpu is None else use_onnx_cpu
        )
        self._model = None

    def _get_model(self):
        if self._model is not None:
            return self._model

        from sentence_transformers import SentenceTransformer

        if _detect_cuda():
            import torch

            logger.info("Loading E5 embedder %s on CUDA FP16", self.model_name)
            self._model = SentenceTransformer(
                self.model_name,
                device="cuda",
                model_kwargs={"torch_dtype": torch.float16},
            )
            return self._model

        if self.use_onnx_cpu:
            try:
                logger.info("Loading E5 embedder %s with ONNX backend on CPU", self.model_name)
                self._model = SentenceTransformer(
                    self.model_name,
                    device="cpu",
                    backend="onnx",
                )
                return self._model
            except Exception as exc:
                logger.warning(
                    "ONNX backend unavailable for %s (%s); falling back to PyTorch CPU.",
                    self.model_name,
                    exc,
                )

        self._model = SentenceTransformer(self.model_name, device="cpu")
        return self._model

    @staticmethod
    def format_passage(text: str) -> str:
        stripped = text.strip()
        return stripped if stripped.startswith("passage:") else f"passage: {stripped}"

    @staticmethod
    def format_query(text: str) -> str:
        stripped = text.strip()
        return stripped if stripped.startswith("query:") else f"query: {stripped}"

    def embed_texts(self, texts: list[str]) -> list[list[float]]:
        if not texts:
            return []
        model = self._get_model()
        prefixed = [self.format_passage(t) for t in texts]
        vectors = model.encode(prefixed, normalize_embeddings=True, convert_to_numpy=True)
        return [vec.tolist() for vec in vectors]

    def embed_query(self, text: str) -> list[float]:
        model = self._get_model()
        vector = model.encode(
            [self.format_query(text)],
            normalize_embeddings=True,
            convert_to_numpy=True,
        )[0]
        return vector.tolist()


class SentenceTransformerEmbedder:
    """Optional local embedder: `paraphrase-multilingual-MiniLM-L12-v2`."""

    def __init__(self, model_name: str | None = None) -> None:
        settings = get_settings()
        self.model_name = model_name or settings.embedding_local_model
        self._model = None

    def _get_model(self):
        if self._model is None:
            from sentence_transformers import SentenceTransformer

            self._model = SentenceTransformer(self.model_name)
        return self._model

    def embed_texts(self, texts: list[str]) -> list[list[float]]:
        if not texts:
            return []
        model = self._get_model()
        vectors = model.encode(texts, normalize_embeddings=True, convert_to_numpy=True)
        return [vec.tolist() for vec in vectors]

    def embed_query(self, text: str) -> list[float]:
        return self.embed_texts([text])[0]


class GeminiEmbedder:
    """
    Optional cloud embedder: `gemini-embedding-001`.
    Outputs L2-normalized 768-dim vectors and distributes requests across
    multiple API keys in parallel when configured.
    """

    def __init__(
        self,
        model_name: str | None = None,
        output_dim: int | None = None,
        api_keys: list[str] | None = None,
        timeout_seconds: float | None = None,
    ) -> None:
        settings = get_settings()
        self.model_name = model_name or settings.gemini_embedding_model
        self.output_dim = output_dim or settings.gemini_embedding_dim
        self.api_keys = api_keys if api_keys is not None else settings.allowed_gemini_api_keys
        self.timeout_seconds = timeout_seconds or settings.llm_timeout_seconds
        self.max_retries = settings.llm_max_retries

    def _embed_single(self, text: str, api_key: str, task_type: str) -> list[float]:
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.model_name}:embedContent"
        )
        payload = {
            "model": f"models/{self.model_name}",
            "content": {"parts": [{"text": text}]},
            "taskType": task_type,
            "outputDimensionality": self.output_dim,
        }
        last_exc: Exception | None = None
        for attempt in range(self.max_retries + 1):
            try:
                with httpx.Client(timeout=self.timeout_seconds) as client:
                    resp = client.post(url, params={"key": api_key}, json=payload)
                    if resp.status_code in (429, 502, 503, 504) and attempt < self.max_retries:
                        time.sleep(0.4 * (2 ** attempt))
                        continue
                    resp.raise_for_status()
                    data = resp.json()
                    values = (data.get("embedding") or {}).get("values") or []
                    if not values:
                        raise RuntimeError("Empty embedding values returned from Gemini API")
                    return _l2_normalize([float(v) for v in values])
            except Exception as exc:
                last_exc = exc
                if attempt < self.max_retries:
                    time.sleep(0.4 * (2 ** attempt))
                    continue
                break
        raise RuntimeError(f"Gemini embedding request failed: {last_exc}") from last_exc

    def embed_texts(self, texts: list[str]) -> list[list[float]]:
        if not texts:
            return []
        if not self.api_keys:
            raise RuntimeError("GEMINI_API_KEY / GEMINI_API_KEYS is not configured")

        if len(texts) == 1 or len(self.api_keys) == 1:
            key = self.api_keys[0]
            return [
                self._embed_single(text, key, "RETRIEVAL_DOCUMENT")
                for text in texts
            ]

        max_workers = min(len(self.api_keys), len(texts), 8)
        with ThreadPoolExecutor(max_workers=max_workers) as executor:
            futures = [
                executor.submit(
                    self._embed_single,
                    text,
                    self.api_keys[idx % len(self.api_keys)],
                    "RETRIEVAL_DOCUMENT",
                )
                for idx, text in enumerate(texts)
            ]
            return [future.result() for future in futures]

    def embed_query(self, text: str) -> list[float]:
        if not self.api_keys:
            raise RuntimeError("GEMINI_API_KEY / GEMINI_API_KEYS is not configured")
        return self._embed_single(text, self.api_keys[0], "RETRIEVAL_QUERY")


def create_embedder(provider: str | None = None) -> Embedder:
    settings = get_settings()
    resolved = (provider or settings.embedding_provider).strip().lower()
    if resolved in ("e5-small", "e5", "multilingual-e5-small"):
        return E5SmallEmbedder()
    if resolved in ("local", "minilm", "sentence-transformers"):
        return SentenceTransformerEmbedder()
    if resolved in ("gemini", "gemini-embedding-001"):
        return GeminiEmbedder()
    raise ValueError(
        f"Unsupported embedding provider '{resolved}'. "
        f"Choose one of: {', '.join(SUPPORTED_EMBEDDING_PROVIDERS)}."
    )


_embedder_override: Embedder | None = None
_embedder_cache: dict[str, Embedder] = {}


def get_embedder(provider: str | None = None) -> Embedder:
    if _embedder_override is not None:
        return _embedder_override
    settings = get_settings()
    key = (provider or settings.embedding_provider).strip().lower()
    if key not in _embedder_cache:
        _embedder_cache[key] = create_embedder(key)
    return _embedder_cache[key]


def set_embedder(embedder: Embedder | None) -> None:
    """Allow tests to inject a lightweight fake embedder."""
    global _embedder_override
    _embedder_override = embedder
    if embedder is None:
        _embedder_cache.clear()
