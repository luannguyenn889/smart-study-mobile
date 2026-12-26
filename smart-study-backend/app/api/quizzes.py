from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.quiz import Quiz
from app.models.user import User
from app.schemas.quiz import (
    QuestionPublicResponse,
    QuizGenerateRequest,
    QuizResponse,
    QuizSubmitRequest,
    QuizSubmitResponse,
)
from app.services.quiz.quiz_service import QuizService

router = APIRouter(prefix="/quizzes", tags=["Quizzes"])


def _serialize_quiz(quiz: Quiz) -> QuizResponse:
    attempts = list(quiz.attempts or [])
    attempt_count = len(attempts)
    latest_score: float | None = None
    best_score: float | None = None
    if attempts:
        latest_attempt = max(attempts, key=lambda a: a.submitted_at)
        latest_score = latest_attempt.score
        best_score = max(a.score for a in attempts)
    return QuizResponse(
        id=quiz.id,
        course_id=quiz.course_id,
        title=quiz.title,
        topic=quiz.topic,
        created_at=quiz.created_at,
        questions=[QuestionPublicResponse.model_validate(q) for q in quiz.questions],
        attempt_count=attempt_count,
        latest_score=latest_score,
        best_score=best_score,
    )


@router.post("/generate", response_model=QuizResponse, status_code=status.HTTP_201_CREATED)
async def generate_quiz(
    payload: QuizGenerateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    quiz = await QuizService(db).generate_quiz(
        user_id=current_user.id,
        course_id=payload.course_id,
        num_questions=payload.num_questions,
        topic=payload.topic,
        document_ids=payload.document_ids,
        difficulty=payload.difficulty,
    )
    return _serialize_quiz(quiz)


@router.get("", response_model=list[QuizResponse])
def list_quizzes(
    course_id: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    q = db.query(Quiz).filter(Quiz.user_id == current_user.id)
    if course_id:
        q = q.filter(Quiz.course_id == course_id)
    quizzes = q.order_by(Quiz.created_at.desc()).all()
    return [_serialize_quiz(quiz) for quiz in quizzes]


@router.get("/{quiz_id}", response_model=QuizResponse)
def get_quiz(
    quiz_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    quiz = db.query(Quiz).filter(Quiz.id == quiz_id, Quiz.user_id == current_user.id).first()
    if not quiz:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz not found")
    return _serialize_quiz(quiz)


@router.delete("/{quiz_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_quiz(
    quiz_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    quiz = db.query(Quiz).filter(Quiz.id == quiz_id, Quiz.user_id == current_user.id).first()
    if not quiz:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz not found")
    db.delete(quiz)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/{quiz_id}/submit", response_model=QuizSubmitResponse)
def submit_quiz(
    quiz_id: str,
    payload: QuizSubmitRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return QuizService(db).submit_quiz(
        user_id=current_user.id,
        quiz_id=quiz_id,
        answers=payload.answers,
    )
