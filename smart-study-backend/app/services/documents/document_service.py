import os
import uuid
from pathlib import Path

from fastapi import HTTPException, UploadFile, status
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.vector_store import get_vector_store
from app.models.document import Document
from app.repositories.course_repo import CourseRepository
from app.repositories.document_repo import DocumentRepository


class DocumentService:
    def __init__(self, db: Session) -> None:
        self.db = db
        self.settings = get_settings()
        self.course_repo = CourseRepository(db)
        self.doc_repo = DocumentRepository(db)

    async def save_uploaded_pdf(self, user_id: str, course_id: str, file: UploadFile) -> Document:
        course = self.course_repo.get_for_user(course_id, user_id)
        if not course:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Course not found")

        filename = (file.filename or "").strip()
        if not filename.lower().endswith(".pdf"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Only PDF files (.pdf) are supported",
            )

        content = await file.read()
        if not content:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Uploaded file is empty")

        if len(content) > self.settings.max_upload_size_bytes:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail=f"PDF exceeds maximum size of {self.settings.max_upload_size_mb} MB",
            )

        # Validate PDF magic bytes
        if not content[:5] == b"%PDF-":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Invalid PDF file header",
            )

        user_dir = Path(self.settings.upload_dir) / user_id
        user_dir.mkdir(parents=True, exist_ok=True)
        stored_name = f"{uuid.uuid4()}.pdf"
        storage_path = user_dir / stored_name
        storage_path.write_bytes(content)

        return self.doc_repo.create(
            user_id=user_id,
            course_id=course_id,
            filename=filename,
            storage_path=str(storage_path),
            file_size_bytes=len(content),
        )

    def delete_document(self, user_id: str, document_id: str) -> None:
        doc = self.doc_repo.get_for_user(document_id, user_id)
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found")

        # Retain the DB row until physical cleanup succeeds so deletion can be retried.
        if doc.storage_path:
            try:
                os.remove(doc.storage_path)
            except FileNotFoundError:
                pass
            except OSError as error:
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail="Unable to remove PDF file; retry the deletion",
                ) from error

        get_vector_store().delete_by_document(doc.id)
        self.doc_repo.delete(doc)
