from collections import Counter
from datetime import datetime, timezone

from sqlalchemy.orm import Session

from app.models.course import Course
from app.models.document import Document, DocumentStatus
from app.models.flashcard import Flashcard
from app.models.quiz import Question, Quiz, QuizAnswer, QuizAttempt
from app.schemas.progress import CourseProgressItem, ProgressSummaryResponse, WeakTopicItem


class ProgressService:
    def __init__(self, db: Session) -> None:
        self.db = db

    def get_summary(self, user_id: str) -> ProgressSummaryResponse:
        courses = self.db.query(Course).filter(Course.user_id == user_id).all()
        ready_docs = (
            self.db.query(Document)
            .filter(Document.user_id == user_id, Document.status == DocumentStatus.READY)
            .all()
        )
        attempts = self.db.query(QuizAttempt).filter(QuizAttempt.user_id == user_id).all()
        now = datetime.now(timezone.utc)
        due_cards = (
            self.db.query(Flashcard)
            .filter(Flashcard.user_id == user_id, Flashcard.next_review_at <= now)
            .count()
        )

        # Map quiz_id -> course_id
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

        # Weak topics from wrong quiz answers
        wrong_rows = (
            self.db.query(Question.topic)
            .join(QuizAnswer, QuizAnswer.question_id == Question.id)
            .join(QuizAttempt, QuizAttempt.id == QuizAnswer.attempt_id)
            .filter(QuizAttempt.user_id == user_id, QuizAnswer.is_correct.is_(False))
            .all()
        )
        topic_counts = Counter(row[0] for row in wrong_rows if row[0])
        weak_topics = [
            WeakTopicItem(topic=t, wrong_count=cnt) for t, cnt in topic_counts.most_common(5)
        ]

        avg_score = round(sum(a.score for a in attempts) / len(attempts), 2) if attempts else 0.0

        return ProgressSummaryResponse(
            total_courses=len(courses),
            total_documents_ready=len(ready_docs),
            total_quizzes_taken=len(attempts),
            average_quiz_score=avg_score,
            due_flashcards_count=due_cards,
            courses=course_items,
            weak_topics=weak_topics,
        )
