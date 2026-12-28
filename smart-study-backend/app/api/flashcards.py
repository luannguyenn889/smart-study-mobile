from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.user import User
from app.schemas.flashcard import (
    FlashcardGenerateRequest,
    FlashcardResponse,
    FlashcardReviewRequest,
)
from app.services.flashcards.flashcard_service import FlashcardService

router = APIRouter(prefix="/flashcards", tags=["Flashcards"])


@router.post("/generate", response_model=list[FlashcardResponse], status_code=status.HTTP_201_CREATED)
async def generate_flashcards(
    payload: FlashcardGenerateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return await FlashcardService(db).generate_flashcards(
        user_id=current_user.id,
        course_id=payload.course_id,
        num_cards=payload.num_cards,
        document_ids=payload.document_ids,
        topic=payload.topic,
    )


@router.get("/review", response_model=list[FlashcardResponse])
def get_due_flashcards(
    course_id: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return FlashcardService(db).get_due_flashcards(current_user.id, course_id=course_id)


@router.post("/{flashcard_id}/review", response_model=FlashcardResponse)
def review_flashcard(
    flashcard_id: str,
    payload: FlashcardReviewRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return FlashcardService(db).review_flashcard(
        user_id=current_user.id,
        flashcard_id=flashcard_id,
        rating=payload.rating,
    )
