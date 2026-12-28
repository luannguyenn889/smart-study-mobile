from collections import Counter, defaultdict
from datetime import date, datetime, timedelta, timezone, tzinfo
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from sqlalchemy.orm import Session

from app.models.course import Course
from app.models.document import Document, DocumentStatus
from app.models.flashcard import Flashcard, FlashcardReview, StudySession
from app.models.quiz import Question, Quiz, QuizAnswer, QuizAttempt
from app.schemas.progress import (
    CourseProgressItem,
    DailyActivityItem,
    ProgressSummaryResponse,
    WeakTopicItem,
)

_WEEKDAY_LABELS = ("T2", "T3", "T4", "T5", "T6", "T7", "CN")


def resolve_timezone(timezone_name: str | None) -> tuple[tzinfo, str]:
    """Chuyển tên múi giờ IANA (hoặc offset +07:00) sang tzinfo; mặc định UTC."""
    if not timezone_name or not timezone_name.strip():
        return timezone.utc, "UTC"

    cleaned = timezone_name.strip()
    if cleaned.upper() in {"UTC", "Z", "GMT"}:
        return timezone.utc, "UTC"

    # Hỗ trợ dạng offset như UTC+07:00 hoặc +07:00 phòng trường hợp client không gửi IANA.
    offset_text = cleaned[3:] if cleaned.upper().startswith("UTC") else cleaned
    if len(offset_text) == 6 and offset_text[0] in "+-" and offset_text[3] == ":":
        try:
            sign = 1 if offset_text[0] == "+" else -1
            hours = int(offset_text[1:3])
            minutes = int(offset_text[4:6])
            if 0 <= hours <= 14 and 0 <= minutes < 60:
                tz = timezone(timedelta(hours=sign * hours, minutes=sign * minutes))
                return tz, f"UTC{offset_text}"
        except ValueError:
            pass

    try:
        return ZoneInfo(cleaned), cleaned
    except ZoneInfoNotFoundError:
        return timezone.utc, "UTC"


def _to_local_date(dt: datetime, tz: tzinfo) -> date:
    """SQLite có thể trả datetime naive (không kèm tzinfo) -> coi là UTC trước khi đổi múi giờ."""
    aware = dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt
    return aware.astimezone(tz).date()


def _calculate_streak(active_dates: set[date], today: date) -> int:
    """Đếm số ngày học liên tiếp tính tới hôm nay (hoặc hôm qua nếu hôm nay chưa học)."""
    if not active_dates:
        return 0

    if today in active_dates:
        cursor = today
    elif (today - timedelta(days=1)) in active_dates:
        cursor = today - timedelta(days=1)
    else:
        return 0

    streak = 0
    while cursor in active_dates:
        streak += 1
        cursor -= timedelta(days=1)
    return streak


class ProgressService:
    def __init__(self, db: Session) -> None:
        self.db = db

    def get_summary(
        self,
        user_id: str,
        *,
        timezone_name: str | None = None,
        now_utc: datetime | None = None,
    ) -> ProgressSummaryResponse:
        tz, resolved_tz_name = resolve_timezone(timezone_name)
        now = now_utc or datetime.now(timezone.utc)
        if now.tzinfo is None:
            now = now.replace(tzinfo=timezone.utc)
        today_local = now.astimezone(tz).date()

        courses = self.db.query(Course).filter(Course.user_id == user_id).all()
        ready_docs = (
            self.db.query(Document)
            .filter(Document.user_id == user_id, Document.status == DocumentStatus.READY)
            .all()
        )
        attempts = self.db.query(QuizAttempt).filter(QuizAttempt.user_id == user_id).all()
        reviews = (
            self.db.query(FlashcardReview)
            .filter(FlashcardReview.user_id == user_id)
            .all()
        )
        sessions = (
            self.db.query(StudySession)
            .filter(StudySession.user_id == user_id)
            .all()
        )
        due_cards = (
            self.db.query(Flashcard)
            .filter(Flashcard.user_id == user_id, Flashcard.next_review_at <= now)
            .count()
        )

        # Ánh xạ quiz_id -> course_id và course_id -> course_name
        course_name_map = {c.id: c.name for c in courses}
        quiz_course_map = {
            q.id: q.course_id
            for q in self.db.query(Quiz).filter(Quiz.user_id == user_id).all()
        }

        course_items: list[CourseProgressItem] = []
        for c in courses:
            c_docs = sum(1 for d in ready_docs if d.course_id == c.id)
            c_attempts = [a for a in attempts if quiz_course_map.get(a.quiz_id) == c.id]
            c_avg = (
                round(sum(a.score for a in c_attempts) / len(c_attempts), 2)
                if c_attempts
                else 0.0
            )
            course_items.append(
                CourseProgressItem(
                    course_id=c.id,
                    course_name=c.name,
                    documents_ready=c_docs,
                    quizzes_taken=len(c_attempts),
                    average_score=c_avg,
                )
            )

        # Tổng hợp Top 5 chủ đề yếu từ các câu trả lời Quiz sai (kèm course_id/course_name)
        wrong_rows = (
            self.db.query(Question.topic, Quiz.course_id)
            .join(Quiz, Quiz.id == Question.quiz_id)
            .join(QuizAnswer, QuizAnswer.question_id == Question.id)
            .join(QuizAttempt, QuizAttempt.id == QuizAnswer.attempt_id)
            .filter(QuizAttempt.user_id == user_id, QuizAnswer.is_correct.is_(False))
            .all()
        )
        topic_counts = Counter(
            (topic.strip(), course_id)
            for topic, course_id in wrong_rows
            if topic and topic.strip()
        )
        weak_topics = [
            WeakTopicItem(
                topic=topic,
                wrong_count=cnt,
                course_id=course_id,
                course_name=course_name_map.get(course_id),
            )
            for (topic, course_id), cnt in topic_counts.most_common(5)
        ]

        # Tổng hợp ngày có hoạt động (từ QuizAttempt, FlashcardReview và StudySession)
        activity_counts_by_day: dict[date, int] = defaultdict(int)
        for attempt in attempts:
            if attempt.submitted_at is not None:
                activity_counts_by_day[_to_local_date(attempt.submitted_at, tz)] += 1
        for review in reviews:
            if review.reviewed_at is not None:
                activity_counts_by_day[_to_local_date(review.reviewed_at, tz)] += 1

        # Thời lượng học chỉ lấy từ StudySession có duration_seconds > 0 (không suy diễn từ số lượt)
        duration_seconds_by_day: dict[date, int] = defaultdict(int)
        total_valid_seconds = 0
        has_valid_duration = False
        for session in sessions:
            if session.created_at is not None:
                local_day = _to_local_date(session.created_at, tz)
                activity_counts_by_day[local_day] += 1
                if session.duration_seconds and session.duration_seconds > 0:
                    has_valid_duration = True
                    total_valid_seconds += session.duration_seconds
                    duration_seconds_by_day[local_day] += session.duration_seconds

        streak_days = _calculate_streak(set(activity_counts_by_day.keys()), today_local)

        # 7 ngày lịch gần nhất tính cả hôm nay (từ cũ nhất -> hôm nay)
        weekly_dates = [today_local - timedelta(days=offset) for offset in range(6, -1, -1)]
        has_weekly_duration = any(duration_seconds_by_day.get(d, 0) > 0 for d in weekly_dates)

        weekly_activity = [
            DailyActivityItem(
                date=day.isoformat(),
                day_label=_WEEKDAY_LABELS[day.weekday()],
                study_minutes=(
                    round(duration_seconds_by_day.get(day, 0) / 60)
                    if has_weekly_duration
                    else None
                ),
                activities_count=activity_counts_by_day.get(day, 0),
            )
            for day in weekly_dates
        ]

        total_study_minutes = round(total_valid_seconds / 60) if has_valid_duration else None
        total_study_hours = (
            round(total_valid_seconds / 3600, 1) if has_valid_duration else None
        )
        avg_score = round(sum(a.score for a in attempts) / len(attempts), 2) if attempts else 0.0

        return ProgressSummaryResponse(
            total_courses=len(courses),
            total_documents_ready=len(ready_docs),
            total_quizzes_taken=len(attempts),
            average_quiz_score=avg_score,
            due_flashcards_count=due_cards,
            streak_days=streak_days,
            total_study_minutes=total_study_minutes,
            total_study_hours=total_study_hours,
            timezone=resolved_tz_name,
            weekly_activity=weekly_activity,
            courses=course_items,
            weak_topics=weak_topics,
        )
