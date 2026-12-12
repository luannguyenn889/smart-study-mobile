from sqlalchemy.orm import Session

from app.models.course import Course


class CourseRepository:
    def __init__(self, db: Session) -> None:
        self.db = db

    def list_by_user(self, user_id: str) -> list[Course]:
        return (
            self.db.query(Course)
            .filter(Course.user_id == user_id)
            .order_by(Course.created_at.desc())
            .all()
        )

    def get_for_user(self, course_id: str, user_id: str) -> Course | None:
        return (
            self.db.query(Course)
            .filter(Course.id == course_id, Course.user_id == user_id)
            .first()
        )

    def create(self, user_id: str, name: str, description: str | None, color_hex: str | None) -> Course:
        course = Course(
            user_id=user_id,
            name=name.strip(),
            description=description,
            color_hex=color_hex,
        )
        self.db.add(course)
        self.db.commit()
        self.db.refresh(course)
        return course

    def update(self, course: Course, name: str | None, description: str | None, color_hex: str | None) -> Course:
        if name is not None:
            course.name = name.strip()
        if description is not None:
            course.description = description
        if color_hex is not None:
            course.color_hex = color_hex
        self.db.commit()
        self.db.refresh(course)
        return course

    def delete(self, course: Course) -> None:
        self.db.delete(course)
        self.db.commit()
