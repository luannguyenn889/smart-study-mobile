from __future__ import annotations

import asyncio
import json
import random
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
from app.services.rag.corrective_retriever import CorrectiveRetriever
from app.services.rag.llm_client import LLMClient, LLMError

_DOT_LEADER_RE = re.compile(r"(?:\.{4,}|…{2,})")
_TOC_LINE_RE = re.compile(r"(?m)^.{3,}(?:\.{3,}|…+)\s*\d+\s*$")
_FRONT_BACK_KEYWORDS: tuple[str, ...] = (
    "table of contents",
    "mục lục",
    "muc luc",
    "isbn",
    "all rights reserved",
    "copyright ©",
    "nhà xuất bản",
    "tài liệu tham khảo",
    "tai lieu tham khao",
    "references",
    "bibliography",
)
_HEADING_NOISE_RE = re.compile(
    r"^\s*(?:table of contents|mục lục|muc luc|tài liệu tham khảo|references|bibliography|index)\b",
    re.IGNORECASE,
)

_DIFFICULTY_GUIDANCE: dict[str, str] = {
    "easy": "Focus on foundational recall and basic concept definitions (Nhận biết).",
    "medium": "Focus on comprehension, comparison, and explaining how concepts work (Thông hiểu).",
    "hard": "Focus on application, troubleshooting, edge cases, and scenario analysis (Vận dụng).",
    "mixed": (
        "Distribute difficulty across recall (Nhận biết), comprehension (Thông hiểu), "
        "and applied scenarios (Vận dụng)."
    ),
}


def _normalize_text(text: str) -> str:
    return " ".join(text.strip().lower().split())


def _is_noise_chunk(content: str, page_number: int, max_page: int) -> bool:
    text = content.strip()
    if len(text) < 80:
        return True
    if _HEADING_NOISE_RE.match(text):
        return True
    if len(_TOC_LINE_RE.findall(text)) >= 2 or len(_DOT_LEADER_RE.findall(text)) >= 3:
        return True

    lowered = text.lower()
    is_boundary_page = page_number <= 2 or (max_page >= 5 and page_number >= max_page - 1)
    if is_boundary_page and any(kw in lowered for kw in _FRONT_BACK_KEYWORDS):
        return True
    return False


def _filter_noise_rows(rows: list) -> list:
    if not rows:
        return []
    max_page = max((getattr(ch, "page_number", 1) or 1) for ch, _ in rows)
    filtered = [
        (ch, doc)
        for ch, doc in rows
        if not _is_noise_chunk(
            getattr(ch, "content", "") or "",
            getattr(ch, "page_number", 1) or 1,
            max_page,
        )
    ]
    return filtered if filtered else list(rows)


def _sample_evenly(items: list, limit: int) -> list:
    if limit <= 0 or not items:
        return []
    if len(items) <= limit:
        return list(items)
    if limit == 1:
        return [items[0]]
    max_index = len(items) - 1
    return [items[round(i * max_index / (limit - 1))] for i in range(limit)]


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
            if isinstance(parsed, dict) and isinstance(parsed.get("questions"), list):
                if parsed["questions"]:
                    return parsed["questions"]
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

    raise ValueError("LLM did not return a valid non-empty JSON list")


def _parse_valid_questions(
    parsed: list,
    chunks_meta: list[dict],
    num_questions: int,
    default_topic: str,
    *,
    seen_prompts: set[str] | None = None,
    rng: random.Random | None = None,
) -> list[dict]:
    valid: list[dict] = []
    prompt_set = seen_prompts if seen_prompts is not None else set()
    shuffler = rng if rng is not None else random.Random()

    for item in parsed:
        if not isinstance(item, dict):
            continue
        prompt = str(item.get("prompt") or "").strip()
        norm_prompt = _normalize_text(prompt)
        if not prompt or norm_prompt in prompt_set:
            continue

        options_raw = item.get("options")
        if not isinstance(options_raw, list) or len(options_raw) != 4:
            continue
        options = [str(o).strip() for o in options_raw]
        if any(not o for o in options):
            continue
        if len({_normalize_text(o) for o in options}) != 4:
            continue

        try:
            raw_correct = int(item.get("correct_index", 0))
        except (TypeError, ValueError):
            raw_correct = 0
        correct_index = max(0, min(3, raw_correct))

        # Shuffle options so correct answers are evenly distributed across A-D.
        indexed_options = list(enumerate(options))
        shuffler.shuffle(indexed_options)
        shuffled_options = [opt for _, opt in indexed_options]
        shuffled_correct_index = next(
            new_idx for new_idx, (old_idx, _) in enumerate(indexed_options) if old_idx == correct_index
        )

        try:
            ref_idx = int(item.get("chunk_ref", 0))
        except (TypeError, ValueError):
            ref_idx = 0
        src = chunks_meta[ref_idx] if 0 <= ref_idx < len(chunks_meta) else chunks_meta[0]

        explanation = str(item.get("explanation") or "").strip()
        if not explanation:
            explanation = (
                f"Xem lại nội dung tại {src['document_name']}, trang {src['page']}."
            )

        prompt_set.add(norm_prompt)
        valid.append(
            {
                "prompt": prompt,
                "options": shuffled_options,
                "correct_index": shuffled_correct_index,
                "explanation": explanation,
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
        ready_doc_id_set: set[str],
        top_k: int,
    ) -> list[dict]:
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

        return [
            {
                "document_id": h.document_id,
                "document_name": h.document_name,
                "page": h.page_number,
                "content": h.content,
            }
            for h in hits
        ]

    async def generate_quiz(
        self,
        user_id: str,
        course_id: str,
        num_questions: int = 5,
        topic: str | None = None,
        document_ids: list[str] | None = None,
        difficulty: str = "mixed",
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
            chunks_meta = await self._retrieve_topic_chunks(
                topic=clean_topic,
                user_id=user_id,
                course_id=course_id,
                ready_doc_ids=ready_doc_ids,
                ready_doc_id_set=ready_doc_id_set,
                top_k=min(10, max(5, num_questions * 2)),
            )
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
            cleaned_rows = _filter_noise_rows(rows)
            sampled_rows = _sample_evenly(cleaned_rows, target_chunk_count)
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
        difficulty_key = (difficulty or "mixed").strip().lower()
        difficulty_hint = _DIFFICULTY_GUIDANCE.get(
            difficulty_key, _DIFFICULTY_GUIDANCE["mixed"]
        )
        system_prompt = (
            "You generate multiple-choice quizzes strictly from the provided study chunks. "
            "Write every prompt, option, and explanation in clear Vietnamese; keep original "
            "English technical terms in parentheses when the source is in English. "
            f"{difficulty_hint} "
            "Each question must have 4 distinct, plausible options and a concise non-empty explanation. "
            "Avoid trivial metadata questions about book authors, ISBN, publisher, or table of contents. "
            "Return ONLY a valid JSON array of objects with keys: "
            "prompt (string), options (array of exactly 4 distinct strings), correct_index (integer 0-3), "
            "explanation (non-empty string), topic (string), chunk_ref (integer index of source chunk)."
        )
        user_prompt = (
            f"Create {num_questions} distinct multiple-choice questions"
            + (f" focused on '{clean_topic}'" if clean_topic else "")
            + f" based on:\n\n{context_text}"
        )

        try:
            raw = await self._call_llm_json(system_prompt, user_prompt)
            parsed = _extract_json_array(raw)
        except (LLMError, ValueError, json.JSONDecodeError) as exc:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=f"Unable to generate quiz right now: {exc}",
            ) from exc

        seen_prompts: set[str] = set()
        valid_questions = _parse_valid_questions(
            parsed=parsed,
            chunks_meta=chunks_meta,
            num_questions=num_questions,
            default_topic=clean_topic or course.name,
            seen_prompts=seen_prompts,
        )

        if 0 < len(valid_questions) < num_questions:
            missing = num_questions - len(valid_questions)
            existing_list = "\n".join(f"- {q['prompt']}" for q in valid_questions)
            topup_prompt = (
                f"Create {missing} additional distinct multiple-choice questions"
                + (f" focused on '{clean_topic}'" if clean_topic else "")
                + f" that do NOT repeat these existing questions:\n{existing_list}\n\n"
                + f"Based on:\n\n{context_text}"
            )
            try:
                extra_raw = await self._call_llm_json(system_prompt, topup_prompt)
                extra_parsed = _extract_json_array(extra_raw)
                extra_valid = _parse_valid_questions(
                    parsed=extra_parsed,
                    chunks_meta=chunks_meta,
                    num_questions=missing,
                    default_topic=clean_topic or course.name,
                    seen_prompts=seen_prompts,
                )
                valid_questions.extend(extra_valid)
            except (LLMError, ValueError, json.JSONDecodeError):
                pass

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
