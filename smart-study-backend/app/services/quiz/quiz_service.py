from __future__ import annotations

import json
import re

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.vector_store import get_vector_store
from app.models.document import Document, DocumentChunk
from app.models.quiz import Question, Quiz, QuizAnswer, QuizAttempt
from app.repositories.course_repo import CourseRepository
from app.schemas.quiz import (
    QuestionReviewItem,
    QuizSubmitAnswer,
    QuizSubmitResponse,
)
from app.services.documents.embedder import get_embedder
from app.services.rag.llm_client import LLMClient, LLMError


class QuizService:
    def __init__(self, db: Session, llm_client: LLMClient | None = None) -> None:
        self.db = db
        self.course_repo = CourseRepository(db)
        self.llm = llm_client or LLMClient()

    async def generate_quiz(
        self,
        user_id: str,
        course_id: str,
        num_questions: int = 5,
        topic: str | None = None,
        document_ids: list[str] | None = None,
    ) -> Quiz:
        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        # Retrieve context chunks either by topic search in ChromaDB or sampled from DB chunks
        chunks_meta: list[dict] = []
        if topic:
            q_vec = get_embedder().embed_query(topic)
            hits = get_vector_store().query(
                query_embedding=q_vec,
                user_id=user_id,
                course_id=course_id,
                document_ids=document_ids,
                top_k=min(10, max(5, num_questions * 2)),
            )
            chunks_meta = [
                {
                    "document_id": h.document_id,
                    "document_name": h.document_name,
                    "page": h.page_number,
                    "content": h.content,
                }
                for h in hits
            ]
        else:
            q = (
                self.db.query(DocumentChunk, Document)
                .join(Document, DocumentChunk.document_id == Document.id)
                .filter(Document.user_id == user_id, Document.course_id == course_id)
            )
            if document_ids:
                q = q.filter(Document.id.in_(document_ids))
            rows = q.limit(min(12, max(6, num_questions * 2))).all()
            chunks_meta = [
                {
                    "document_id": doc.id,
                    "document_name": doc.filename,
                    "page": ch.page_number,
                    "content": ch.content,
                }
                for ch, doc in rows
            ]

        if not chunks_meta:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed study material available in this course to generate a quiz.",
            )

        context_text = "\n\n".join(
            f"[Chunk {i} | {c['document_name']} | Page {c['page']}]\n{c['content']}"
            for i, c in enumerate(chunks_meta)
        )
        system_prompt = (
            "You generate multiple-choice quizzes strictly from the provided study chunks. "
            "Return ONLY valid JSON array of objects with keys: "
            "prompt (string), options (array of exactly 4 strings), correct_index (integer 0-3), "
            "explanation (string), topic (string), chunk_ref (integer index of source chunk)."
        )
        user_prompt = (
            f"Create {num_questions} multiple-choice questions"
            + (f" focused on '{topic}'" if topic else "")
            + f" based on:\n\n{context_text}"
        )

        try:
            raw = await self.llm.generate(system_prompt, user_prompt)
            match = re.search(r"\[.*\]", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if not isinstance(parsed, list) or not parsed:
                raise ValueError("LLM did not return a non-empty JSON list")
        except (LLMError, ValueError, json.JSONDecodeError) as exc:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Unable to generate quiz right now: {exc}",
            ) from exc

        quiz = Quiz(
            user_id=user_id,
            course_id=course_id,
            title=f"Quiz: {topic or course.name}",
            topic=topic,
        )
        self.db.add(quiz)
        self.db.flush()

        for item in parsed[:num_questions]:
            options = item.get("options") or []
            if len(options) != 4:
                continue
            ref_idx = int(item.get("chunk_ref", 0))
            src = chunks_meta[ref_idx] if 0 <= ref_idx < len(chunks_meta) else chunks_meta[0]
            self.db.add(
                Question(
                    quiz_id=quiz.id,
                    prompt=str(item.get("prompt", "")).strip(),
                    options=[str(o) for o in options],
                    correct_index=max(0, min(3, int(item.get("correct_index", 0)))),
                    explanation=str(item.get("explanation", "")).strip(),
                    topic=str(item.get("topic") or topic or course.name),
                    source_document_id=src["document_id"],
                    source_document_name=src["document_name"],
                    source_page=src["page"],
                )
            )

        self.db.commit()
        self.db.refresh(quiz)
        return quiz

    def submit_quiz(
        self,
        user_id: str,
        quiz_id: str,
        answers: list[QuizSubmitAnswer],
    ) -> QuizSubmitResponse:
        quiz = (
            self.db.query(Quiz)
            .filter(Quiz.id == quiz_id, Quiz.user_id == user_id)
            .first()
        )
        if not quiz:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz not found")

        answer_map = {a.question_id: a.selected_index for a in answers}
        total = len(quiz.questions)
        correct_count = 0

        attempt = QuizAttempt(
            quiz_id=quiz.id,
            user_id=user_id,
            total_questions=total,
        )
        self.db.add(attempt)
        self.db.flush()

        review_items: list[QuestionReviewItem] = []
        for q in quiz.questions:
            selected = answer_map.get(q.id, -1)
            is_correct = selected == q.correct_index
            if is_correct:
                correct_count += 1
            self.db.add(
                QuizAnswer(
                    attempt_id=attempt.id,
                    question_id=q.id,
                    selected_index=selected,
                    is_correct=is_correct,
                )
            )
            review_items.append(
                QuestionReviewItem(
                    question_id=q.id,
                    prompt=q.prompt,
                    options=q.options,
                    selected_index=selected,
                    correct_index=q.correct_index,
                    is_correct=is_correct,
                    explanation=q.explanation,
                    source_document_id=q.source_document_id,
                    source_document_name=q.source_document_name,
                    source_page=q.source_page,
                )
            )

        score = round((correct_count / total) * 100.0, 2) if total > 0 else 0.0
        attempt.correct_count = correct_count
        attempt.score = score
        self.db.commit()

        return QuizSubmitResponse(
            attempt_id=attempt.id,
            quiz_id=quiz.id,
            score=score,
            correct_count=correct_count,
            total_questions=total,
            review=review_items,
        )
