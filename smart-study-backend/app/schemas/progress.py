from pydantic import BaseModel


class CourseProgressItem(BaseModel):
    course_id: str
    course_name: str
    documents_ready: int
    quizzes_taken: int
    average_score: float


class WeakTopicItem(BaseModel):
    topic: str
    wrong_count: int


class ProgressSummaryResponse(BaseModel):
    total_courses: int
    total_documents_ready: int
    total_quizzes_taken: int
    average_quiz_score: float
    due_flashcards_count: int
    courses: list[CourseProgressItem]
    weak_topics: list[WeakTopicItem]
