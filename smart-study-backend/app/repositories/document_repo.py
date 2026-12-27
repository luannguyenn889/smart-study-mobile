from sqlalchemy.orm import Session

from app.models.document import Document, DocumentChunk, DocumentStatus


class DocumentRepository:
    def __init__(self, db: Session) -> None:
        self.db = db

    def create(
        self,
        user_id: str,
        course_id: str,
        filename: str,
        storage_path: str,
        file_size_bytes: int,
    ) -> Document:
        doc = Document(
            user_id=user_id,
            course_id=course_id,
            filename=filename,
            storage_path=storage_path,
            file_size_bytes=file_size_bytes,
            status=DocumentStatus.UPLOADED,
        )
        self.db.add(doc)
        self.db.commit()
        self.db.refresh(doc)
        return doc

    def list_by_user(self, user_id: str, course_id: str | None = None) -> list[Document]:
        q = self.db.query(Document).filter(Document.user_id == user_id)
        if course_id:
            q = q.filter(Document.course_id == course_id)
        return q.order_by(Document.created_at.desc()).all()

    def get_by_id(self, document_id: str) -> Document | None:
        return self.db.query(Document).filter(Document.id == document_id).first()

    def get_for_user(self, document_id: str, user_id: str) -> Document | None:
        return (
            self.db.query(Document)
            .filter(Document.id == document_id, Document.user_id == user_id)
            .first()
        )

    def get_chunk_for_user(
        self,
        document_id: str,
        chunk_id: str,
        user_id: str,
    ) -> DocumentChunk | None:
        return (
            self.db.query(DocumentChunk)
            .join(Document, Document.id == DocumentChunk.document_id)
            .filter(
                Document.id == document_id,
                Document.user_id == user_id,
                DocumentChunk.id == chunk_id,
            )
            .first()
        )

    def update_status(
        self,
        doc: Document,
        status: DocumentStatus,
        page_count: int | None = None,
        chunk_count: int | None = None,
        error_message: str | None = None,
    ) -> Document:
        doc.status = status
        if page_count is not None:
            doc.page_count = page_count
        if chunk_count is not None:
            doc.chunk_count = chunk_count
        doc.error_message = error_message
        self.db.commit()
        self.db.refresh(doc)
        return doc

    def replace_chunks(self, document_id: str, chunks: list[DocumentChunk]) -> None:
        self.db.query(DocumentChunk).filter(DocumentChunk.document_id == document_id).delete()
        self.db.add_all(chunks)
        self.db.commit()

    def delete(self, doc: Document) -> None:
        self.db.delete(doc)
        self.db.commit()
