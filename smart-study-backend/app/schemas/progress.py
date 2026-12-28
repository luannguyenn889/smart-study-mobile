from pydantic import BaseModel, Field


class CourseProgressItem(BaseModel):
    course_id: str
    course_name: str
    documents_ready: int
    quizzes_taken: int
    average_score: float


class WeakTopicItem(BaseModel):
    topic: str
    wrong_count: int
    course_id: str | None = None
    course_name: str | None = None


class DailyActivityItem(BaseModel):
    date: str  # YYYY-MM-DD theo múi giờ người dùng
    day_label: str  # T2 .. T7, CN
    study_minutes: int | None = None  # None nếu chưa có StudySession ghi nhận thời lượng
    activities_count: int = 0  # Tổng lượt quiz + flashcard + phiên học trong ngày


class ProgressSummaryResponse(BaseModel):
    total_courses: int
    total_documents_ready: int
    total_quizzes_taken: int
    average_quiz_score: float
    due_flashcards_count: int
    streak_days: int = 0
    total_study_minutes: int | None = None
    total_study_hours: float | None = None
    timezone: str = "UTC"
    weekly_activity: list[DailyActivityItem] = Field(default_factory=list)
    courses: list[CourseProgressItem]
    weak_topics: list[WeakTopicItem]
