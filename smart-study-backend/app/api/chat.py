import re

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.config import get_settings
from app.core.database import get_db
from app.models.chat import ChatMessage, ChatSession
from app.models.user import User
from app.schemas.chat import (
    ChatFeedbackRequest,
    ChatMessageResponse,
    ChatRequest,
    ChatResponse,
    ChatSessionResponse,
    ChatSessionUpdateRequest,
    RAGConfigResponse,
)
from app.services.documents.embedder import SUPPORTED_EMBEDDING_PROVIDERS
from app.services.rag.llm_client import SUPPORTED_GEMINI_MODELS, SUPPORTED_OLLAMA_MODELS
from app.services.rag.rag_service import RAGService
from app.services.rag.reranker import SUPPORTED_RERANKER_PROVIDERS

router = APIRouter(prefix="/chat", tags=["RAG Tutor"])


@router.get("/config", response_model=RAGConfigResponse)
def get_rag_config(
    current_user: User = Depends(get_current_user),
):
    del current_user
    settings = get_settings()
    return RAGConfigResponse(
        embedding_provider=settings.embedding_provider,
        available_embedding_providers=list(SUPPORTED_EMBEDDING_PROVIDERS),
        reranker_provider=settings.reranker_provider,
        available_reranker_providers=list(SUPPORTED_RERANKER_PROVIDERS),
        llm_provider=settings.llm_provider,
        gemini_model=settings.gemini_model,
        available_gemini_models=list(SUPPORTED_GEMINI_MODELS),
        ollama_model=settings.ollama_model,
        available_ollama_models=list(SUPPORTED_OLLAMA_MODELS),
        hybrid_enabled=settings.rag_hybrid_enabled,
        crag_enabled=settings.rag_crag_enabled,
        ocr_enabled=settings.ocr_enabled,
    )


@router.post("", response_model=ChatResponse)
async def chat(
    payload: ChatRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return await RAGService(db).ask(
        user_id=current_user.id,
        course_id=payload.course_id,
        question=payload.question,
        document_ids=payload.document_ids,
        session_id=payload.session_id,
        top_k=payload.top_k,
        model=payload.model,
        embedding_provider=payload.embedding_provider,
    )


_MD_STRIP_RE = re.compile(r"[#*`>_~]+")


def _clean_preview(text: str | None, limit: int = 120) -> str | None:
    if not text:
        return None
    cleaned = _MD_STRIP_RE.sub("", text)
    cleaned = " ".join(cleaned.split()).strip()
    if not cleaned:
        return None
    if len(cleaned) > limit:
        return cleaned[:limit].rstrip() + "..."
    return cleaned


def _enrich_sessions(
    db: Session,
    sessions: list[ChatSession],
) -> list[ChatSessionResponse]:
    if not sessions:
        return []
    session_ids = [s.id for s in sessions]

    counts_map: dict[str, int] = {
        sid: int(cnt)
        for sid, cnt in (
            db.query(ChatMessage.session_id, func.count(ChatMessage.id))
            .filter(ChatMessage.session_id.in_(session_ids))
            .group_by(ChatMessage.session_id)
            .all()
        )
    }

    messages = (
        db.query(ChatMessage.session_id, ChatMessage.content)
        .filter(ChatMessage.session_id.in_(session_ids))
        .order_by(ChatMessage.created_at.desc())
        .all()
    )
    latest_map: dict[str, str | None] = {}
    for sid, content in messages:
        if sid not in latest_map:
            latest_map[sid] = _clean_preview(content)

    return [
        ChatSessionResponse(
            id=s.id,
            course_id=s.course_id,
            title=s.title,
            last_message_preview=latest_map.get(s.id),
            message_count=counts_map.get(s.id, 0),
            created_at=s.created_at,
            updated_at=s.updated_at,
        )
        for s in sessions
    ]


@router.get("/sessions", response_model=list[ChatSessionResponse])
def list_sessions(
    course_id: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    q = db.query(ChatSession).filter(ChatSession.user_id == current_user.id)
    if course_id:
        q = q.filter(ChatSession.course_id == course_id)
    sessions = q.order_by(ChatSession.updated_at.desc()).all()
    return _enrich_sessions(db, sessions)


@router.patch("/sessions/{session_id}", response_model=ChatSessionResponse)
def rename_session(
    session_id: str,
    payload: ChatSessionUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    session = (
        db.query(ChatSession)
        .filter(ChatSession.id == session_id, ChatSession.user_id == current_user.id)
        .first()
    )
    if not session:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Chat session not found",
        )
    cleaned_title = " ".join(payload.title.strip().split())
    if not cleaned_title:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Session title cannot be blank",
        )
    session.title = cleaned_title[:255]
    db.commit()
    db.refresh(session)
    return _enrich_sessions(db, [session])[0]


@router.delete("/sessions/{session_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_session(
    session_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    session = (
        db.query(ChatSession)
        .filter(ChatSession.id == session_id, ChatSession.user_id == current_user.id)
        .first()
    )
    if not session:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Chat session not found",
        )
    db.delete(session)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/sessions/{session_id}/messages", response_model=list[ChatMessageResponse])
def list_session_messages(
    session_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    session = (
        db.query(ChatSession)
        .filter(ChatSession.id == session_id, ChatSession.user_id == current_user.id)
        .first()
    )
    if not session:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Chat session not found")
    return (
        db.query(ChatMessage)
        .filter(ChatMessage.session_id == session.id)
        .order_by(ChatMessage.created_at.asc())
        .all()
    )


@router.post("/messages/{message_id}/feedback", response_model=ChatMessageResponse)
def submit_feedback(
    message_id: str,
    payload: ChatFeedbackRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    msg = (
        db.query(ChatMessage)
        .join(ChatSession, ChatMessage.session_id == ChatSession.id)
        .filter(ChatMessage.id == message_id, ChatSession.user_id == current_user.id)
        .first()
    )
    if not msg:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Message not found")
    msg.feedback = payload.feedback
    db.commit()
    db.refresh(msg)
    return msg
