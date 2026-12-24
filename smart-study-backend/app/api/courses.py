import os

from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.core.vector_store import get_vector_store
from app.models.user import User
from app.repositories.course_repo import CourseRepository
from app.schemas.course import CourseCreate, CourseResponse, CourseUpdate

router = APIRouter(prefix="/courses", tags=["Courses"])


@router.get("", response_model=list[CourseResponse])
def list_courses(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return CourseRepository(db).list_by_user(current_user.id)


@router.post("", response_model=CourseResponse, status_code=status.HTTP_201_CREATED)
def create_course(
    payload: CourseCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return CourseRepository(db).create(
        user_id=current_user.id,
        name=payload.name,
        description=payload.description,
        color_hex=payload.color_hex,
    )


@router.get("/{course_id}", response_model=CourseResponse)
def get_course(
    course_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    course = CourseRepository(db).get_for_user(course_id, current_user.id)
    if not course:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")
    return course


@router.patch("/{course_id}", response_model=CourseResponse)
def update_course(
    course_id: str,
    payload: CourseUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    repo = CourseRepository(db)
    course = repo.get_for_user(course_id, current_user.id)
    if not course:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")
    return repo.update(course, payload.name, payload.description, payload.color_hex)


@router.delete("/{course_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_course(
    course_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    repo = CourseRepository(db)
    course = repo.get_for_user(course_id, current_user.id)
    if not course:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

    # Keep the course and document rows intact until every physical file has
    # been removed; a failed cleanup can then be retried through this endpoint.
    for document in course.documents:
        if document.storage_path:
            try:
                os.remove(document.storage_path)
            except FileNotFoundError:
                pass
            except OSError as error:
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail="Unable to remove course PDF files; retry the deletion",
                ) from error

    get_vector_store().delete_by_course(course.id)
    repo.delete(course)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
