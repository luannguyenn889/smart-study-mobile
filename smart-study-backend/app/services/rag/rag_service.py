from __future__ import annotations

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.vector_store import RetrievedChunk
from app.models.chat import ChatMessage, ChatSession
from app.repositories.course_repo import CourseRepository
from app.schemas.chat import ChatResponse, CitationItem
from app.services.rag.corrective_retriever import CorrectiveRetriever, clean_query
from app.services.rag.llm_client import LLMClient, LLMError

SYSTEM_PROMPT = (
    "You are Smart Study AI Tutor. Prioritize the provided study material excerpts "
    "(any academic subject, format, or language) as your primary source, and supplement "
    "them with your own general knowledge to give clearer explanations, examples, "
    "background context, or fill minor gaps. Clearly distinguish between information "
    "from the uploaded study materials and your supplementary explanation. "
    "If the excerpts do NOT contain relevant information to answer the question, "
    "start your reply with the exact token [NO_GROUNDING], briefly note that the "
    "uploaded study materials do not cover this topic, and then still answer the "
    "student's question helpfully using your general knowledge. "
    "Do NOT invent page numbers or citations—citations are attached automatically by the system. "
    "Reply in the same language as the student's question."
)

GENERAL_KNOWLEDGE_SYSTEM_PROMPT = (
    "You are Smart Study AI Tutor. No matching excerpts were found in the student's "
    "uploaded study materials for this course. Briefly note that the uploaded study "
    "materials do not contain matching content for this question, then answer the "
    "student's question helpfully using your own general knowledge. "
    "Do NOT invent page numbers or citations. "
    "Reply in the same language as the student's question."
)


class RAGService:
    def __init__(
        self,
        db: Session,
        llm_client: LLMClient | None = None,
        retriever: CorrectiveRetriever | None = None,
    ) -> None:
        self.db = db
        self.settings = get_settings()
        self.course_repo = CourseRepository(db)
        self.llm = llm_client or LLMClient()
        self.retriever = retriever or CorrectiveRetriever(db=db, llm_client=self.llm)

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

    def _build_user_prompt(
        self,
        question: str,
        chunks: list[RetrievedChunk],
        history_messages: list[ChatMessage],
    ) -> str:
        history_block = ""
        if history_messages:
            lines = [
                f"{'Student' if m.role == 'user' else 'Tutor'}: {m.content[:300]}"
                for m in history_messages
            ]
            history_block = "Recent conversation context:\n" + "\n".join(lines) + "\n\n"

        if not chunks:
            return f"{history_block}Student question:\n{question}"

        context_blocks = [
            f"[Source {idx} | {ch.document_name} | Page {ch.page_number}]\n{ch.content}"
            for idx, ch in enumerate(chunks, start=1)
        ]
        context_str = "\n\n".join(context_blocks)
        return (
            f"{history_block}"
            f"Study material excerpts:\n{context_str}\n\n"
            f"Student question:\n{question}"
        )

    async def ask(
        self,
        user_id: str,
        course_id: str,
        question: str,
        document_ids: list[str] | None = None,
        session_id: str | None = None,
        top_k: int | None = None,
        model: str | None = None,
        embedding_provider: str | None = None,
    ) -> ChatResponse:
        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Course not found",
            )

        # 1. Resolve or create chat session
        session: ChatSession | None = None
        prior_messages: list[ChatMessage] = []
        if session_id:
            session = (
                self.db.query(ChatSession)
                .filter(ChatSession.id == session_id, ChatSession.user_id == user_id)
                .first()
            )
            if not session:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Chat session not found",
                )
            limit = max(0, self.settings.rag_history_turns * 2)
            if limit > 0:
                recent = (
                    self.db.query(ChatMessage)
                    .filter(ChatMessage.session_id == session.id)
                    .order_by(ChatMessage.created_at.desc())
                    .limit(limit)
                    .all()
                )
                prior_messages = list(reversed(recent))
        else:
            session = ChatSession(
                user_id=user_id,
                course_id=course_id,
                title=clean_query(question)[:80],
            )
            self.db.add(session)
            self.db.commit()
            self.db.refresh(session)

        # Save user message
        cleaned_question = clean_query(question)
        user_msg = ChatMessage(
            session_id=session.id,
            role="user",
            content=cleaned_question,
        )
        self.db.add(user_msg)
        self.db.commit()

        # 2. Hybrid Advanced RAG + CRAG retrieval + reranking
        history_user_questions = [m.content for m in prior_messages if m.role == "user"]
        retrieval = await self.retriever.retrieve(
            question=cleaned_question,
            user_id=user_id,
            course_id=course_id,
            document_ids=document_ids,
            history_user_questions=history_user_questions,
            top_k=top_k or self.settings.rag_top_k,
            embedding_provider=embedding_provider,
            model_override=model,
        )
        chunks = retrieval.chunks

        citations = self._build_citations(chunks)
        fallback = False

        user_prompt = self._build_user_prompt(
            retrieval.rewritten_query,
            chunks,
            prior_messages,
        )
        system_prompt = SYSTEM_PROMPT if chunks else GENERAL_KNOWLEDGE_SYSTEM_PROMPT
        try:
            answer = await self.llm.generate(
                system_prompt,
                user_prompt,
                model_override=model,
            )
            if not answer:
                raise LLMError("Empty LLM answer")
            if answer.lstrip().startswith("[NO_GROUNDING]"):
                stripped = answer.lstrip()[len("[NO_GROUNDING]") :].strip()
                answer = stripped or (
                    "Tài liệu hiện tại chưa có đủ thông tin để trả lời câu hỏi này."
                )
                citations = []
        except LLMError:
            fallback = True
            if not chunks:
                answer = (
                    "Chưa tìm thấy đoạn tài liệu phù hợp trong giáo trình của môn học này "
                    "và hiện không thể kết nối tới mô hình AI để trả lời bổ sung. "
                    "Vui lòng thử lại sau hoặc kiểm tra tài liệu PDF đã ở trạng thái READY chưa."
                )
            else:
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
