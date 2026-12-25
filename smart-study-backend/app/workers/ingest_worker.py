from __future__ import annotations

import logging
import uuid

from app.core.config import get_settings
from app.core.database import SessionLocal
from app.core.vector_store import get_vector_store
from app.models.document import DocumentChunk, DocumentStatus
from app.repositories.document_repo import DocumentRepository
from app.services.documents.chunker import chunk_pages
from app.services.documents.embedder import get_embedder
from app.services.documents.pdf_extractor import extract_pdf_pages

logger = logging.getLogger(__name__)


def ingest_document_task(
    document_id: str,
    embedding_provider: str | None = None,
) -> None:
    """
    Background PDF ingestion pipeline:
    UPLOADED -> PROCESSING -> PyMuPDF/OCR extract -> chunk -> embed -> ChromaDB -> READY / FAILED
    """
    settings = get_settings()
    db = SessionLocal()
    try:
        repo = DocumentRepository(db)
        doc = repo.get_by_id(document_id)
        if not doc:
            logger.warning("Ingest skipped: document %s not found", document_id)
            return

        repo.update_status(doc, DocumentStatus.PROCESSING)

        pages = extract_pdf_pages(doc.storage_path)
        if not pages:
            repo.update_status(
                doc,
                DocumentStatus.FAILED,
                page_count=0,
                chunk_count=0,
                error_message="No selectable text found in PDF (scanned PDFs require OCR).",
            )
            return

        text_chunks = chunk_pages(
            pages,
            chunk_size=settings.chunk_size,
            chunk_overlap=settings.chunk_overlap,
        )
        if not text_chunks:
            repo.update_status(
                doc,
                DocumentStatus.FAILED,
                page_count=len(pages),
                chunk_count=0,
                error_message="Failed to split PDF content into chunks.",
            )
            return

        embeddings = get_embedder(embedding_provider).embed_texts(
            [c.content for c in text_chunks]
        )

        db_chunks: list[DocumentChunk] = []
        chroma_ids: list[str] = []
        chroma_docs: list[str] = []
        chroma_metas: list[dict] = []

        for tc in text_chunks:
            chunk_id = str(uuid.uuid4())
            db_chunks.append(
                DocumentChunk(
                    id=chunk_id,
                    document_id=doc.id,
                    page_number=tc.page_number,
                    chunk_index=tc.chunk_index,
                    content=tc.content,
                )
            )
            chroma_ids.append(chunk_id)
            chroma_docs.append(tc.content)
            chroma_metas.append(
                {
                    "document_id": doc.id,
                    "document_name": doc.filename,
                    "course_id": doc.course_id,
                    "user_id": doc.user_id,
                    "page_number": tc.page_number,
                    "chunk_index": tc.chunk_index,
                }
            )

        # Save metadata chunks in relational DB and vectors in ChromaDB
        repo.replace_chunks(doc.id, db_chunks)
        vector_store = get_vector_store()
        vector_store.delete_by_document(doc.id)
        vector_store.upsert_chunks(
            ids=chroma_ids,
            documents=chroma_docs,
            embeddings=embeddings,
            metadatas=chroma_metas,
        )

        repo.update_status(
            doc,
            DocumentStatus.READY,
            page_count=len(pages),
            chunk_count=len(db_chunks),
            error_message=None,
        )
    except Exception as exc:
        logger.exception("PDF ingest failed for document %s", document_id)
        try:
            repo = DocumentRepository(db)
            doc = repo.get_by_id(document_id)
            if doc:
                repo.update_status(doc, DocumentStatus.FAILED, error_message=str(exc)[:500])
        except Exception:
            pass
    finally:
        db.close()
