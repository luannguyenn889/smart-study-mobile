from datetime import datetime
from pydantic import BaseModel, ConfigDict, Field


class QuizGenerateRequest(BaseModel):
    course_id: str
    document_ids: list[str] | None = None
    topic: str | None = None
    num_questions: int = Field(default=5, ge=1, le=20)


class QuestionPublicResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    prompt: str
    options: list[str]
    topic: str | None = None


class QuizResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    course_id: str
    title: str
    topic: str | None
    created_at: datetime
    questions: list[QuestionPublicResponse]


class QuizSubmitAnswer(BaseModel):
    question_id: str
    selected_index: int = Field(ge=0, le=3)


class QuizSubmitRequest(BaseModel):
    answers: list[QuizSubmitAnswer]


class QuestionReviewItem(BaseModel):
    question_id: str
    prompt: str
    options: list[str]
    selected_index: int
    correct_index: int
    is_correct: bool
    explanation: str
    source_document_id: str | None = None
    source_document_name: str | None = None
    source_page: int | None = None


class QuizSubmitResponse(BaseModel):
    attempt_id: str
    quiz_id: str
    score: float
    correct_count: int
    total_questions: int
    review: list[QuestionReviewItem]
