from datetime import datetime
from typing import Literal
from pydantic import BaseModel, ConfigDict, Field


class CitationItem(BaseModel):
    document_id: str
    document_name: str
    page: int
    chunk_id: str
    excerpt: str


class ChatRequest(BaseModel):
    question: str = Field(min_length=1, max_length=4000)
    course_id: str
    document_ids: list[str] | None = None
    session_id: str | None = None
    top_k: int | None = Field(default=None, ge=1, le=15)
    model: str | None = None
    embedding_provider: str | None = None


class RAGConfigResponse(BaseModel):
    embedding_provider: str
    available_embedding_providers: list[str]
    reranker_provider: str
    available_reranker_providers: list[str]
    llm_provider: str
    gemini_model: str
    available_gemini_models: list[str]
    ollama_model: str
    available_ollama_models: list[str]
    hybrid_enabled: bool
    crag_enabled: bool
    ocr_enabled: bool


class ChatResponse(BaseModel):
    session_id: str
    message_id: str
    answer: str
    citations: list[CitationItem]
    fallback: bool = False


class ChatSessionResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    course_id: str | None
    title: str
    last_message_preview: str | None = None
    message_count: int = 0
    created_at: datetime
    updated_at: datetime


class ChatSessionUpdateRequest(BaseModel):
    title: str = Field(min_length=1, max_length=255)


class ChatMessageResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    session_id: str
    role: str
    content: str
    citations: list[CitationItem] | None = None
    feedback: str | None = None
    created_at: datetime


class ChatFeedbackRequest(BaseModel):
    feedback: Literal["helpful", "unhelpful"]
