from pathlib import Path

import fitz
from fastapi import (
    APIRouter,
    BackgroundTasks,
    Depends,
    File,
    Form,
    HTTPException,
    Query,
    Response,
    UploadFile,
    status,
)
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.document import DocumentStatus
from app.models.user import User
from app.repositories.document_repo import DocumentRepository
from app.schemas.document import DocumentResponse, DocumentStatusResponse
from app.services.documents.document_service import DocumentService
from app.services.documents.embedder import SUPPORTED_EMBEDDING_PROVIDERS
from app.workers.ingest_worker import ingest_document_task

router = APIRouter(prefix="/documents", tags=["Documents"])


@router.post("/upload", response_model=DocumentResponse, status_code=status.HTTP_202_ACCEPTED)
async def upload_document(
    background_tasks: BackgroundTasks,
    course_id: str = Form(...),
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    doc = await DocumentService(db).save_uploaded_pdf(
        user_id=current_user.id,
        course_id=course_id,
        file=file,
    )
    background_tasks.add_task(ingest_document_task, doc.id)
    return doc


@router.get("", response_model=list[DocumentResponse])
def list_documents(
    course_id: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return DocumentRepository(db).list_by_user(current_user.id, course_id=course_id)


@router.get("/{document_id}/status", response_model=DocumentStatusResponse)
def get_document_status(
    document_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    doc = DocumentRepository(db).get_for_user(document_id, current_user.id)
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found")
    return doc


@router.get("/{document_id}/file", response_class=FileResponse)
def get_document_file(
    document_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    doc = DocumentRepository(db).get_for_user(document_id, current_user.id)
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found")

    file_path = Path(doc.storage_path)
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PDF file not found")
    return FileResponse(file_path, media_type="application/pdf", filename=doc.filename)


@router.get("/{document_id}/pages/{page}/pdf")
def get_document_page_pdf(
    document_id: str,
    page: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    if page < 1:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Page number must be >= 1",
        )

    doc = DocumentRepository(db).get_for_user(document_id, current_user.id)
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found")

    file_path = Path(doc.storage_path)
    if not file_path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PDF file not found")

    with fitz.open(file_path) as src_pdf:
        if src_pdf.page_count < 1:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="PDF has no pages",
            )
        target_index = min(page, src_pdf.page_count) - 1
        with fitz.open() as single_pdf:
            single_pdf.insert_pdf(src_pdf, from_page=target_index, to_page=target_index)
            pdf_bytes = single_pdf.tobytes()

    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="page_{target_index + 1}.pdf"'},
    )


@router.get("/{document_id}/chunks/{chunk_id}")
def get_document_chunk(
    document_id: str,
    chunk_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    chunk = DocumentRepository(db).get_chunk_for_user(
        document_id=document_id,
        chunk_id=chunk_id,
        user_id=current_user.id,
    )
    if not chunk:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Chunk not found")
    return {
        "id": chunk.id,
        "document_id": chunk.document_id,
        "page_number": chunk.page_number,
        "chunk_index": chunk.chunk_index,
        "content": chunk.content,
    }


@router.post("/{document_id}/reindex", response_model=DocumentResponse, status_code=status.HTTP_202_ACCEPTED)
def reindex_document(
    document_id: str,
    background_tasks: BackgroundTasks,
    embedding_provider: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    repo = DocumentRepository(db)
    doc = repo.get_for_user(document_id, current_user.id)
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found")

    if not Path(doc.storage_path).is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PDF file not found")

    resolved_provider: str | None = None
    if embedding_provider is not None:
        normalized = embedding_provider.strip().lower()
        if normalized not in SUPPORTED_EMBEDDING_PROVIDERS:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    f"Unsupported embedding provider '{embedding_provider}'. "
                    f"Choose one of: {', '.join(SUPPORTED_EMBEDDING_PROVIDERS)}."
                ),
            )
        resolved_provider = normalized

    repo.update_status(doc, DocumentStatus.PROCESSING, error_message=None)
    background_tasks.add_task(ingest_document_task, doc.id, resolved_provider)
    return doc


@router.delete("/{document_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_document(
    document_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    DocumentService(db).delete_document(current_user.id, document_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
