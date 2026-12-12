from __future__ import annotations

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.vector_store import RetrievedChunk, get_vector_store
from app.models.chat import ChatMessage, ChatSession
from app.repositories.course_repo import CourseRepository
from app.schemas.chat import ChatResponse, CitationItem
from app.services.documents.embedder import get_embedder
from app.services.rag.llm_client import LLMClient, LLMError

SYSTEM_PROMPT = (
    "You are Smart Study AI Tutor. Answer the student's question strictly based on the "
    "provided textbook excerpts. If the excerpts do not contain enough information, clearly "
    "state that the uploaded study materials do not cover this topic. Do NOT invent page "
    "numbers or citations—citations are attached automatically by the system. "
    "Reply in the same language as the student's question."
)


class RAGService:
    def __init__(self, db: Session, llm_client: LLMClient | None = None) -> None:
        self.db = db
        self.settings = get_settings()
        self.course_repo = CourseRepository(db)
        self.llm = llm_client or LLMClient()

    def _build_citations(self, chunks: list[RetrievedChunk]) -> list[CitationItem]:
        """Always construct citations strictly from chunk metadata, never from LLM text."""
        citations: list[CitationItem] = []
        for ch in chunks:
            excerpt = ch.content[:280].strip()
            if len(ch.content) > 280:
                excerpt += "..."
            citations.append(
                CitationItem(
                    document_id=ch.document_id,
                    document_name=ch.document_name,
                    page=ch.page_number,
                    chunk_id=ch.chunk_id,
                    excerpt=excerpt,
                )
            )
        return citations

    def _build_user_prompt(self, question: str, chunks: list[RetrievedChunk]) -> str:
        context_blocks = []
        for idx, ch in enumerate(chunks, start=1):
            context_blocks.append(
                f"[Source {idx} | {ch.document_name} | Page {ch.page_number}]\n{ch.content}"
            )
        context_str = "\n\n".join(context_blocks)
        return f"Study material excerpts:\n{context_str}\n\nStudent question:\n{question}"

    async def ask(
        self,
        user_id: str,
        course_id: str,
        question: str,
        document_ids: list[str] | None = None,
        session_id: str | None = None,
        top_k: int | None = None,
    ) -> ChatResponse:
        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        # 1. Resolve or create chat session
        session: ChatSession | None = None
        if session_id:
            session = (
                self.db.query(ChatSession)
                .filter(ChatSession.id == session_id, ChatSession.user_id == user_id)
                .first()
            )
            if not session:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Chat session not found")
        else:
            session = ChatSession(
                user_id=user_id,
                course_id=course_id,
                title=question.strip()[:80],
            )
            self.db.add(session)
            self.db.commit()
            self.db.refresh(session)

        # Save user message
        user_msg = ChatMessage(session_id=session.id, role="user", content=question.strip())
        self.db.add(user_msg)
        self.db.commit()

        # 2. Preprocess & embed query -> ChromaDB retrieval
        cleaned_question = " ".join(question.strip().split())
        query_vector = get_embedder().embed_query(cleaned_question)
        k = top_k or self.settings.rag_top_k
        chunks = get_vector_store().query(
            query_embedding=query_vector,
            user_id=user_id,
            course_id=course_id,
            document_ids=document_ids,
            top_k=k,
        )

        citations = self._build_citations(chunks)
        fallback = False

        if not chunks:
            answer = (
                "Chưa tìm thấy đoạn tài liệu phù hợp trong môn học này. "
                "Vui lòng kiểm tra tài liệu PDF đã ở trạng thái READY chưa."
            )
        else:
            user_prompt = self._build_user_prompt(cleaned_question, chunks)
            try:
                answer = await self.llm.generate(SYSTEM_PROMPT, user_prompt)
                if not answer:
                    raise LLMError("Empty LLM answer")
            except LLMError:
                fallback = True
                answer = (
                    "Hiện không thể kết nối tới mô hình AI (hết quota hoặc mất kết nối). "
                    "Dưới đây là các đoạn trích liên quan nhất tìm thấy trong giáo trình của bạn để tham khảo."
                )

        assistant_msg = ChatMessage(
            session_id=session.id,
            role="assistant",
            content=answer,
            citations=[c.model_dump() for c in citations],
        )
        self.db.add(assistant_msg)
        self.db.commit()
        self.db.refresh(assistant_msg)

        return ChatResponse(
            session_id=session.id,
            message_id=assistant_msg.id,
            answer=answer,
            citations=citations,
            fallback=fallback,
        )
