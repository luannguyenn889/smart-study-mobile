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

    embedding_model: str = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
    chunk_size: int = 700
    chunk_overlap: int = 120
    rag_top_k: int = 5

    llm_provider: str = "gemini"  # gemini | ollama | openai | none
    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.5-flash"

    ollama_base_url: str = "http://localhost:11434"
    ollama_model: str = "qwen2.5:7b"

    llm_api_base_url: str = "https://api.openai.com/v1"
    llm_api_key: str = ""
    llm_api_model: str = "gpt-4o-mini"
    llm_timeout_seconds: float = 45.0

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

    def ensure_storage_dirs(self) -> None:
        Path(self.upload_dir).mkdir(parents=True, exist_ok=True)
        Path(self.chroma_persist_dir).mkdir(parents=True, exist_ok=True)


@lru_cache
def get_settings() -> Settings:
    settings = Settings()
    settings.ensure_storage_dirs()
    return settings
