from __future__ import annotations

import asyncio
import json
import re
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.core.vector_store import get_vector_store
from app.models.document import Document, DocumentChunk, DocumentStatus
from app.models.flashcard import Flashcard, FlashcardReview
from app.repositories.course_repo import CourseRepository
from app.services.documents.embedder import get_embedder
from app.services.rag.corrective_retriever import CorrectiveRetriever
from app.services.rag.llm_client import LLMClient, LLMError


def _extract_json_array(raw: str) -> list:
    text = (raw or "").strip()
    if not text:
        raise ValueError("Empty LLM response")

    candidates = [text]
    if text.startswith("```"):
        stripped = re.sub(r"^```(?:json)?\s*", "", text, flags=re.IGNORECASE)
        stripped = re.sub(r"\s*```$", "", stripped).strip()
        if stripped:
            candidates.append(stripped)

    for candidate in candidates:
        try:
            parsed = json.loads(candidate)
            if isinstance(parsed, list) and parsed:
                return parsed
            if isinstance(parsed, dict) and isinstance(parsed.get("flashcards"), list):
                if parsed["flashcards"]:
                    return parsed["flashcards"]
        except json.JSONDecodeError:
            pass

    decoder = json.JSONDecoder()
    idx = 0
    while idx < len(text):
        bracket = text.find("[", idx)
        if bracket == -1:
            break
        try:
            obj, end = decoder.raw_decode(text, bracket)
            if isinstance(obj, list) and any(isinstance(item, dict) for item in obj):
                return obj
            idx = max(bracket + 1, end)
        except json.JSONDecodeError:
            idx = bracket + 1

    raise ValueError("Invalid flashcard JSON")


def _sample_evenly(items: list, limit: int) -> list:
    if limit <= 0 or not items:
        return []
    if len(items) <= limit:
        return list(items)
    if limit == 1:
        return [items[0]]
    max_index = len(items) - 1
    return [items[round(i * max_index / (limit - 1))] for i in range(limit)]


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

    async def _call_llm_json(self, system_prompt: str, user_prompt: str) -> str:
        try:
            return await self.llm.generate(
                system_prompt,
                user_prompt,
                disable_thinking=True,
                response_mime_type="application/json",
            )
        except TypeError:
            return await self.llm.generate(system_prompt, user_prompt)

    async def _retrieve_topic_chunks(
        self,
        *,
        topic: str,
        user_id: str,
        course_id: str,
        ready_doc_ids: list[str],
        top_k: int,
    ) -> list[dict]:
        ready_doc_id_set = set(ready_doc_ids)
        embedder = get_embedder()
        vector_store = get_vector_store()

        hits = []
        try:
            retriever = CorrectiveRetriever(
                db=self.db,
                llm_client=self.llm,
                embedder=embedder,
                vector_store=vector_store,
            )
            result = await retriever.retrieve(
                question=topic,
                user_id=user_id,
                course_id=course_id,
                document_ids=ready_doc_ids,
                top_k=top_k,
            )
            hits = [h for h in result.chunks if h.document_id in ready_doc_id_set]
        except Exception:
            hits = []

        if not hits:
            try:
                def _dense_fallback():
                    q_vec = embedder.embed_query(topic)
                    return vector_store.query(
                        query_embedding=q_vec,
                        user_id=user_id,
                        course_id=course_id,
                        document_ids=ready_doc_ids,
                        top_k=top_k,
                    )

                raw_hits = await asyncio.to_thread(_dense_fallback)
                hits = [h for h in raw_hits if h.document_id in ready_doc_id_set]
            except Exception:
                hits = []

        return [
            {
                "document_id": h.document_id,
                "page_number": h.page_number,
                "content": h.content,
            }
            for h in hits
        ]

    async def generate_flashcards(
        self,
        user_id: str,
        course_id: str,
        num_cards: int = 5,
        document_ids: list[str] | None = None,
        topic: str | None = None,
    ) -> list[Flashcard]:
        if not 1 <= num_cards <= 20:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="num_cards must be between 1 and 20",
            )

        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        ready_docs_q = self.db.query(Document.id).filter(
            Document.user_id == user_id,
            Document.course_id == course_id,
            Document.status == DocumentStatus.READY,
        )
        if document_ids:
            ready_docs_q = ready_docs_q.filter(Document.id.in_(document_ids))
        ready_doc_ids = [row[0] for row in ready_docs_q.all()]
        if not ready_doc_ids:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed (READY) study material available to generate flashcards.",
            )

        clean_topic = topic.strip() if topic else None
        target_chunk_count = min(12, max(6, num_cards * 2))
        chunks_meta: list[dict] = []

        if clean_topic:
            chunks_meta = await self._retrieve_topic_chunks(
                topic=clean_topic,
                user_id=user_id,
                course_id=course_id,
                ready_doc_ids=ready_doc_ids,
                top_k=target_chunk_count,
            )

        if not chunks_meta:
            q = (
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
            )
            all_rows = q.all()
            if clean_topic and all_rows:
                # Fallback lọc khớp từ khóa trong SQL nếu vector store chưa có chỉ mục.
                topic_lower = clean_topic.lower()
                matched = [
                    row for row in all_rows if topic_lower in (row[0].content or "").lower()
                ]
                selected_rows = _sample_evenly(
                    matched if matched else all_rows, target_chunk_count
                )
            else:
                selected_rows = _sample_evenly(all_rows, target_chunk_count)
            chunks_meta = [
                {
                    "document_id": doc.id,
                    "page_number": ch.page_number,
                    "content": ch.content,
                }
                for ch, doc in selected_rows
            ]

        if not chunks_meta:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No processed (READY) study material available to generate flashcards.",
            )

        context_text = "\n\n".join(
            f"[Chunk {i} | Page {c['page_number']}]\n{c['content']}"
            for i, c in enumerate(chunks_meta)
        )
        system_prompt = (
            "Generate concise study flashcards strictly from the provided excerpts. "
            "Write front and back in clear Vietnamese while keeping English technical terms in parentheses when helpful. "
            "Return ONLY a JSON array of objects with keys: front (non-empty string), back (non-empty string), chunk_ref (integer)."
        )
        user_prompt = (
            f"Create {num_cards} flashcards"
            + (f" focused on '{clean_topic}'" if clean_topic else "")
            + f" from:\n\n{context_text}"
        )

        try:
            raw = await self._call_llm_json(system_prompt, user_prompt)
            parsed = _extract_json_array(raw)
        except (LLMError, ValueError, json.JSONDecodeError) as exc:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Unable to generate flashcards right now: {exc}",
            ) from exc

        created: list[Flashcard] = []
        for item in parsed:
            if not isinstance(item, dict):
                continue
            front = str(item.get("front") or "").strip()
            back = str(item.get("back") or "").strip()
            if not front or not back:
                continue
            try:
                ref_idx = int(item.get("chunk_ref", 0))
            except (TypeError, ValueError):
                ref_idx = 0
            src = chunks_meta[ref_idx] if 0 <= ref_idx < len(chunks_meta) else chunks_meta[0]
            card = Flashcard(
                user_id=user_id,
                course_id=course_id,
                front=front,
                back=back,
                source_document_id=src["document_id"],
                source_page=src["page_number"],
            )
            self.db.add(card)
            created.append(card)
            if len(created) >= num_cards:
                break

        if not created:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Unable to generate valid flashcards right now. Please try again.",
            )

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
