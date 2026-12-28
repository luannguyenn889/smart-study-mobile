from __future__ import annotations

import os
from datetime import datetime, timedelta, timezone

os.environ["DATABASE_URL"] = "sqlite:///./test_smart_study.db"
os.environ["LLM_PROVIDER"] = "none"

import pytest
from fastapi.testclient import TestClient

from app.core.database import Base, SessionLocal, engine
from app.main import app
from app.models.course import Course
from app.models.document import Document, DocumentStatus
from app.models.flashcard import Flashcard, FlashcardReview, StudySession
from app.models.quiz import Question, Quiz, QuizAnswer, QuizAttempt
from app.models.user import User
from app.services.progress.progress_service import ProgressService


@pytest.fixture()
def db_session():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _create_user(db, email: str = "tv2@example.com") -> User:
    user = User(email=email, full_name="SV Test", hashed_password="hashed")
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


def test_progress_summary_empty_user_has_7_days_and_no_fake_duration(db_session):
    user = _create_user(db_session)
    fixed_now = datetime(2026, 12, 23, 10, 0, tzinfo=timezone.utc)  # Wednesday

    summary = ProgressService(db_session).get_summary(
        user.id,
        timezone_name="Asia/Ho_Chi_Minh",
        now_utc=fixed_now,
    )

    assert summary.total_courses == 0
    assert summary.streak_days == 0
    assert summary.total_study_minutes is None
    assert summary.total_study_hours is None
    assert summary.timezone == "Asia/Ho_Chi_Minh"
    assert len(summary.weekly_activity) == 7
    # Thứ Tư 23/12 -> 7 ngày gần nhất từ Thứ Năm tuần trước (17/12) đến Thứ Tư (23/12)
    assert summary.weekly_activity[0].date == "2026-12-17"
    assert summary.weekly_activity[0].day_label == "T5"
    assert summary.weekly_activity[-1].date == "2026-12-23"
    assert summary.weekly_activity[-1].day_label == "T4"
    assert all(day.study_minutes is None for day in summary.weekly_activity)


def test_progress_summary_streak_timezone_midnight_and_no_inferred_minutes(db_session):
    user = _create_user(db_session)
    course = Course(user_id=user.id, name="Java OOP")
    db_session.add(course)
    db_session.commit()
    db_session.refresh(course)

    # 2026-12-27 18:00 UTC = 2026-12-28 01:00 Asia/Ho_Chi_Minh (Thứ Hai, sang tuần mới)
    now_utc = datetime(2026, 12, 27, 18, 0, tzinfo=timezone.utc)

    # Hoạt động 1: 2026-12-27 17:30 UTC -> 00:30 ngày 28/12 giờ VN (hôm nay)
    # Hoạt động 2: 2026-12-27 10:00 UTC -> 17:00 ngày 27/12 giờ VN (hôm qua)
    quiz = Quiz(user_id=user.id, course_id=course.id, title="Quiz 1")
    db_session.add(quiz)
    db_session.commit()
    db_session.refresh(quiz)

    db_session.add_all(
        [
            QuizAttempt(
                quiz_id=quiz.id,
                user_id=user.id,
                score=80.0,
                correct_count=4,
                total_questions=5,
                submitted_at=datetime(2026, 12, 27, 17, 30, tzinfo=timezone.utc),
            ),
            QuizAttempt(
                quiz_id=quiz.id,
                user_id=user.id,
                score=100.0,
                correct_count=5,
                total_questions=5,
                submitted_at=datetime(2026, 12, 27, 10, 0, tzinfo=timezone.utc),
            ),
        ]
    )
    db_session.commit()

    vn_summary = ProgressService(db_session).get_summary(
        user.id,
        timezone_name="Asia/Ho_Chi_Minh",
        now_utc=now_utc,
    )
    assert vn_summary.streak_days == 2
    assert vn_summary.weekly_activity[-1].date == "2026-12-28"
    assert vn_summary.weekly_activity[-1].day_label == "T2"
    assert vn_summary.weekly_activity[-1].activities_count == 1
    assert vn_summary.weekly_activity[-2].date == "2026-12-27"
    assert vn_summary.weekly_activity[-2].day_label == "CN"
    assert vn_summary.weekly_activity[-2].activities_count == 1
    # Không có StudySession -> không suy diễn phút học từ số bài Quiz
    assert vn_summary.total_study_minutes is None
    assert all(day.study_minutes is None for day in vn_summary.weekly_activity)

    # Cùng dữ liệu nhưng xem ở UTC -> cả 2 lượt đều nằm trong ngày 2026-12-27
    utc_summary = ProgressService(db_session).get_summary(
        user.id,
        timezone_name="UTC",
        now_utc=now_utc,
    )
    assert utc_summary.streak_days == 1
    assert utc_summary.weekly_activity[-1].date == "2026-12-27"
    assert utc_summary.weekly_activity[-1].activities_count == 2


def test_progress_summary_aggregates_duration_weak_topics_and_due_cards(db_session):
    user = _create_user(db_session)
    course = Course(user_id=user.id, name="Cơ sở dữ liệu")
    db_session.add(course)
    db_session.commit()
    db_session.refresh(course)

    now_utc = datetime(2026, 12, 28, 8, 0, tzinfo=timezone.utc)

    db_session.add(
        Document(
            user_id=user.id,
            course_id=course.id,
            filename="db.pdf",
            storage_path="/tmp/db.pdf",
            file_size_bytes=1024,
            status=DocumentStatus.READY,
        )
    )
    card = Flashcard(
        user_id=user.id,
        course_id=course.id,
        front="3NF là gì?",
        back="Dạng chuẩn 3",
        next_review_at=now_utc - timedelta(hours=1),
    )
    db_session.add(card)
    db_session.commit()
    db_session.refresh(card)

    db_session.add(
        FlashcardReview(
            flashcard_id=card.id,
            user_id=user.id,
            rating="good",
            reviewed_at=now_utc - timedelta(days=1),
        )
    )
    db_session.add(
        StudySession(
            user_id=user.id,
            course_id=course.id,
            activity_type="quiz",
            duration_seconds=1800,  # 30 phút
            created_at=now_utc,
        )
    )

    quiz = Quiz(user_id=user.id, course_id=course.id, title="Quiz DB")
    db_session.add(quiz)
    db_session.commit()
    db_session.refresh(quiz)

    questions = [
        Question(
            quiz_id=quiz.id,
            prompt=f"Câu {i}",
            options=["A", "B", "C", "D"],
            correct_index=0,
            explanation="Giải thích",
            topic=f"Chủ đề yếu {i}",
        )
        for i in range(6)
    ]
    db_session.add_all(questions)
    db_session.commit()

    attempt = QuizAttempt(
        quiz_id=quiz.id,
        user_id=user.id,
        score=50.0,
        correct_count=3,
        total_questions=6,
        submitted_at=now_utc,
    )
    db_session.add(attempt)
    db_session.commit()
    db_session.refresh(attempt)

    db_session.add_all(
        [
            QuizAnswer(
                attempt_id=attempt.id,
                question_id=q.id,
                selected_index=1,
                is_correct=False,
            )
            for q in questions
        ]
    )
    db_session.commit()

    summary = ProgressService(db_session).get_summary(
        user.id,
        timezone_name="UTC",
        now_utc=now_utc,
    )

    assert summary.total_courses == 1
    assert summary.total_documents_ready == 1
    assert summary.total_quizzes_taken == 1
    assert summary.average_quiz_score == 50.0
    assert summary.due_flashcards_count == 1
    assert summary.streak_days == 2
    assert summary.total_study_minutes == 30
    assert summary.total_study_hours == 0.5
    assert summary.weekly_activity[-1].study_minutes == 30
    # Tối đa 5 chủ đề yếu và gắn đúng course_id / course_name
    assert len(summary.weak_topics) == 5
    assert summary.weak_topics[0].course_id == course.id
    assert summary.weak_topics[0].course_name == "Cơ sở dữ liệu"


def test_progress_summary_api_accepts_timezone_query():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)

    with TestClient(app) as client:
        reg = client.post(
            "/api/v1/auth/register",
            json={
                "email": "progress_api@example.com",
                "full_name": "Progress Tester",
                "password": "secret123",
            },
        )
        assert reg.status_code == 201

        login = client.post(
            "/api/v1/auth/login",
            json={"email": "progress_api@example.com", "password": "secret123"},
        )
        token = login.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        resp = client.get(
            "/api/v1/progress/summary",
            params={"timezone": "Asia/Ho_Chi_Minh"},
            headers=headers,
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["timezone"] == "Asia/Ho_Chi_Minh"
        assert len(body["weekly_activity"]) == 7

        # Fallback UTC nếu timezone không hợp lệ
        fallback_resp = client.get(
            "/api/v1/progress/summary",
            params={"timezone": "Invalid/Zone"},
            headers=headers,
        )
        assert fallback_resp.status_code == 200
        assert fallback_resp.json()["timezone"] == "UTC"
