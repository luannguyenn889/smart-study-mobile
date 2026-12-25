from __future__ import annotations

import json
import re

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.vector_store import get_vector_store
from app.models.document import Document, DocumentChunk, DocumentStatus
from app.models.quiz import Question, Quiz, QuizAnswer, QuizAttempt
from app.repositories.course_repo import CourseRepository
from app.schemas.quiz import (
    QuestionReviewItem,
    QuizSubmitAnswer,
    QuizSubmitResponse,
)
from app.services.documents.embedder import get_embedder
from app.services.rag.llm_client import LLMClient, LLMError


def _sample_evenly(items: list, limit: int) -> list:
    if limit <= 0 or not items:
        return []
    if len(items) <= limit:
        return list(items)
    if limit == 1:
        return [items[0]]
    max_index = len(items) - 1
    return [items[round(i * max_index / (limit - 1))] for i in range(limit)]


def _parse_valid_questions(
    parsed: list,
    chunks_meta: list[dict],
    num_questions: int,
    default_topic: str,
) -> list[dict]:
    valid: list[dict] = []
    for item in parsed:
        if not isinstance(item, dict):
            continue
        prompt = str(item.get("prompt") or "").strip()
        options_raw = item.get("options")
        if not prompt or not isinstance(options_raw, list) or len(options_raw) != 4:
            continue
        options = [str(o).strip() for o in options_raw]
        if any(not o for o in options):
            continue

        try:
            raw_correct = int(item.get("correct_index", 0))
        except (TypeError, ValueError):
            raw_correct = 0
        correct_index = max(0, min(3, raw_correct))

        try:
            ref_idx = int(item.get("chunk_ref", 0))
        except (TypeError, ValueError):
            ref_idx = 0
        src = chunks_meta[ref_idx] if 0 <= ref_idx < len(chunks_meta) else chunks_meta[0]

        valid.append(
            {
                "prompt": prompt,
                "options": options,
                "correct_index": correct_index,
                "explanation": str(item.get("explanation") or "").strip(),
                "topic": str(item.get("topic") or default_topic).strip() or default_topic,
                "source_document_id": src["document_id"],
                "source_document_name": src["document_name"],
                "source_page": src["page"],
            }
        )
        if len(valid) >= num_questions:
            break
    return valid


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
        if not 1 <= num_questions <= 20:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="num_questions must be between 1 and 20",
            )

        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        ready_docs_query = self.db.query(Document.id).filter(
            Document.user_id == user_id,
            Document.course_id == course_id,
            Document.status == DocumentStatus.READY,
        )
        if document_ids:
            ready_docs_query = ready_docs_query.filter(Document.id.in_(document_ids))
        ready_doc_ids = [row[0] for row in ready_docs_query.all()]
        ready_doc_id_set = set(ready_doc_ids)

        if not ready_doc_ids:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed (READY) study material available in this course to generate a quiz.",
            )

        target_chunk_count = min(12, max(6, num_questions * 2))
        clean_topic = topic.strip() if topic else None
        chunks_meta: list[dict] = []

        if clean_topic:
            q_vec = get_embedder().embed_query(clean_topic)
            hits = get_vector_store().query(
                query_embedding=q_vec,
                user_id=user_id,
                course_id=course_id,
                document_ids=ready_doc_ids,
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
                if h.document_id in ready_doc_id_set
            ]
        else:
            rows = (
                self.db.query(DocumentChunk, Document)
                .join(Document, DocumentChunk.document_id == Document.id)
                .filter(
                    Document.user_id == user_id,
                    Document.course_id == course_id,
                    Document.status == DocumentStatus.READY,
                    Document.id.in_(ready_doc_ids),
                )
                .order_by(
                    Document.id.asc(),
                    DocumentChunk.page_number.asc(),
                    DocumentChunk.chunk_index.asc(),
                )
                .all()
            )
            sampled_rows = _sample_evenly(rows, target_chunk_count)
            chunks_meta = [
                {
                    "document_id": doc.id,
                    "document_name": doc.filename,
                    "page": ch.page_number,
                    "content": ch.content,
                }
                for ch, doc in sampled_rows
            ]

        if not chunks_meta:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed (READY) study material available in this course to generate a quiz.",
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
            + (f" focused on '{clean_topic}'" if clean_topic else "")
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

        valid_questions = _parse_valid_questions(
            parsed=parsed,
            chunks_meta=chunks_meta,
            num_questions=num_questions,
            default_topic=clean_topic or course.name,
        )
        if not valid_questions:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Unable to generate valid quiz questions right now. Please try again.",
            )

        quiz = Quiz(
            user_id=user_id,
            course_id=course_id,
            title=f"Quiz: {clean_topic or course.name}",
            topic=clean_topic,
        )
        self.db.add(quiz)
        self.db.flush()

        for q_data in valid_questions:
            self.db.add(Question(quiz_id=quiz.id, **q_data))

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
