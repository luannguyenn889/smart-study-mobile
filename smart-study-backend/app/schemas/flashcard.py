from datetime import datetime
from typing import Literal
from pydantic import BaseModel, ConfigDict, Field


class FlashcardGenerateRequest(BaseModel):
    course_id: str
    document_ids: list[str] | None = None
    num_cards: int = Field(default=5, ge=1, le=20)
    topic: str | None = Field(default=None, max_length=200)


class FlashcardResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    course_id: str
    front: str
    back: str
    source_document_id: str | None
    source_page: int | None
    ease_factor: float
    interval_days: int
    repetitions: int
    next_review_at: datetime


class FlashcardReviewRequest(BaseModel):
    rating: Literal["again", "hard", "good", "easy"]
