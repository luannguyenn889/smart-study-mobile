from __future__ import annotations

import json
import re
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.models.document import Document, DocumentChunk
from app.models.flashcard import Flashcard, FlashcardReview
from app.repositories.course_repo import CourseRepository
from app.services.rag.llm_client import LLMClient, LLMError


def apply_spaced_repetition(
    ease_factor: float,
    interval_days: int,
    repetitions: int,
    rating: str,
) -> tuple[float, int, int, datetime]:
    """Simple SM-2 style scheduler for Again / Hard / Good / Easy."""
    now = datetime.now(timezone.utc)

    if rating == "again":
        new_reps = 0
        new_interval = 1
        new_ef = max(1.3, ease_factor - 0.2)
        next_due = now + timedelta(minutes=10)
        return round(new_ef, 2), new_interval, new_reps, next_due

    if rating == "hard":
        new_reps = repetitions + 1
        new_interval = max(1, int(round(max(1, interval_days) * 1.2)))
        new_ef = max(1.3, ease_factor - 0.15)
    elif rating == "easy":
        new_reps = repetitions + 1
        base = 4 if repetitions == 0 else max(2, int(round(interval_days * ease_factor * 1.3)))
        new_interval = base
        new_ef = ease_factor + 0.15
    else:  # good
        new_reps = repetitions + 1
        if repetitions == 0:
            new_interval = 1
        elif repetitions == 1:
            new_interval = 6
        else:
            new_interval = max(1, int(round(interval_days * ease_factor)))
        new_ef = ease_factor

    return round(new_ef, 2), new_interval, new_reps, now + timedelta(days=new_interval)


class FlashcardService:
    def __init__(self, db: Session, llm_client: LLMClient | None = None) -> None:
        self.db = db
        self.course_repo = CourseRepository(db)
        self.llm = llm_client or LLMClient()

    async def generate_flashcards(
        self,
        user_id: str,
        course_id: str,
        num_cards: int = 5,
        document_ids: list[str] | None = None,
    ) -> list[Flashcard]:
        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        q = (
            self.db.query(DocumentChunk, Document)
            .join(Document, DocumentChunk.document_id == Document.id)
            .filter(Document.user_id == user_id, Document.course_id == course_id)
        )
        if document_ids:
            q = q.filter(Document.id.in_(document_ids))
        rows = q.limit(min(10, max(5, num_cards * 2))).all()
        if not rows:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed study material available to generate flashcards.",
            )

        context_text = "\n\n".join(
            f"[Chunk {i} | Page {ch.page_number}]\n{ch.content}" for i, (ch, _doc) in enumerate(rows)
        )
        system_prompt = (
            "Generate concise study flashcards from the provided excerpts. "
            "Return ONLY a JSON array of objects with keys: front (string), back (string), chunk_ref (integer)."
        )
        user_prompt = f"Create {num_cards} flashcards from:\n\n{context_text}"

        try:
            raw = await self.llm.generate(system_prompt, user_prompt)
            match = re.search(r"\[.*\]", raw, re.DOTALL)
            parsed = json.loads(match.group(0) if match else raw)
            if not isinstance(parsed, list) or not parsed:
                raise ValueError("Invalid flashcard JSON")
        except (LLMError, ValueError, json.JSONDecodeError) as exc:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Unable to generate flashcards right now: {exc}",
            ) from exc

        created: list[Flashcard] = []
        for item in parsed[:num_cards]:
            ref_idx = int(item.get("chunk_ref", 0))
            ch, doc = rows[ref_idx] if 0 <= ref_idx < len(rows) else rows[0]
            card = Flashcard(
                user_id=user_id,
                course_id=course_id,
                front=str(item.get("front", "")).strip(),
                back=str(item.get("back", "")).strip(),
                source_document_id=doc.id,
                source_page=ch.page_number,
            )
            self.db.add(card)
            created.append(card)

        self.db.commit()
        for card in created:
            self.db.refresh(card)
        return created

    def get_due_flashcards(self, user_id: str, course_id: str | None = None) -> list[Flashcard]:
        now = datetime.now(timezone.utc)
        q = self.db.query(Flashcard).filter(
            Flashcard.user_id == user_id,
            Flashcard.next_review_at <= now,
        )
        if course_id:
            q = q.filter(Flashcard.course_id == course_id)
        return q.order_by(Flashcard.next_review_at.asc()).all()

    def review_flashcard(self, user_id: str, flashcard_id: str, rating: str) -> Flashcard:
        card = (
            self.db.query(Flashcard)
            .filter(Flashcard.id == flashcard_id, Flashcard.user_id == user_id)
            .first()
        )
        if not card:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Flashcard not found")

        ef, interval, reps, next_due = apply_spaced_repetition(
            card.ease_factor, card.interval_days, card.repetitions, rating
        )
        card.ease_factor = ef
        card.interval_days = interval
        card.repetitions = reps
        card.next_review_at = next_due

        self.db.add(FlashcardReview(flashcard_id=card.id, user_id=user_id, rating=rating))
        self.db.commit()
        self.db.refresh(card)
        return card
