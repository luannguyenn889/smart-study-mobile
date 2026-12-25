from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "Smart Study API"
    app_env: str = "development"
    api_v1_prefix: str = "/api/v1"

    secret_key: str = "change-me-to-a-long-random-secret-key-in-production"
    algorithm: str = "HS256"
    access_token_expire_minutes: int = 60
    refresh_token_expire_days: int = 7

    # Firebase Auth Project ID (recommended so any Gmail can sign in easily).
    firebase_project_id: str = ""

    # Comma-separated list of allowed Google OAuth Client IDs (legacy/fallback).
    google_client_id: str = ""

    database_url: str = "sqlite:///./smart_study.db"

    upload_dir: str = "./storage/uploads"
    chroma_persist_dir: str = "./storage/chroma"
    chroma_collection_name: str = "smart_study_chunks"
    max_upload_size_mb: int = 20

    # OCR (Tesseract + PyMuPDF/pypdf coordinate cache for scanned PDFs)
    ocr_enabled: bool = True
    ocr_languages: str = "vie+eng"
    ocr_min_text_chars: int = 25
    ocr_cache_dir: str = "./storage/ocr_cache"

    # Embedding providers: e5-small | local | gemini
    embedding_provider: str = "e5-small"
    embedding_model: str = "intfloat/multilingual-e5-small"
    embedding_local_model: str = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
    gemini_embedding_model: str = "gemini-embedding-001"
    gemini_embedding_dim: int = 768
    embedding_use_onnx_cpu: bool = True

    # Chunking & Hybrid Advanced RAG / CRAG
    chunk_size: int = 700
    chunk_overlap: int = 120
    rag_top_k: int = 5
    rag_hybrid_enabled: bool = True
    rag_candidate_k: int = 12
    rag_max_distance: float = 0.65
    rag_rrf_k: int = 60
    rag_crag_enabled: bool = True
    rag_crag_weak_distance: float = 0.45
    rag_rerank_top_n: int = 8
    rag_reranker_min_score: float = 0.005
    rag_history_turns: int = 2

    # Reranker: bge-m3 | minilm | none
    reranker_enabled: bool = True
    reranker_provider: str = "bge-m3"
    reranker_bge_model: str = "BAAI/bge-reranker-v2-m3"
    reranker_minilm_model: str = "cross-encoder/ms-marco-MiniLM-L-6-v2"

    # LLM Provider: gemini | ollama | openai | none
    llm_provider: str = "gemini"
    gemini_api_key: str = ""
    gemini_api_keys: str = ""  # Optional comma-separated multi-key pool
    gemini_model: str = "gemini-3.5-flash-lite"
    gemini_fallback_model: str = "gemini-2.5-flash"

    ollama_base_url: str = "http://localhost:11434"
    ollama_model: str = "gemma3:4b"

    llm_api_base_url: str = "https://api.openai.com/v1"
    llm_api_key: str = ""
    llm_api_model: str = "gpt-4o-mini"
    llm_timeout_seconds: float = 45.0
    llm_max_retries: int = 2
    llm_retry_base_delay: float = 0.8

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def max_upload_size_bytes(self) -> int:
        return self.max_upload_size_mb * 1024 * 1024

    @property
    def allowed_google_client_ids(self) -> list[str]:
        return [
            item.strip()
            for item in self.google_client_id.split(",")
            if item.strip()
        ]

    @property
    def allowed_gemini_api_keys(self) -> list[str]:
        keys: list[str] = []
        for raw in (self.gemini_api_keys, self.gemini_api_key):
            for item in raw.split(","):
                cleaned = item.strip()
                if cleaned and cleaned not in keys:
                    keys.append(cleaned)
        return keys

    def ensure_storage_dirs(self) -> None:
        Path(self.upload_dir).mkdir(parents=True, exist_ok=True)
        Path(self.chroma_persist_dir).mkdir(parents=True, exist_ok=True)
        Path(self.ocr_cache_dir).mkdir(parents=True, exist_ok=True)


@lru_cache
def get_settings() -> Settings:
    settings = Settings()
    settings.ensure_storage_dirs()
    return settings
