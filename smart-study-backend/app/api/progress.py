from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.core.database import get_db
from app.models.user import User
from app.schemas.progress import ProgressSummaryResponse
from app.services.progress.progress_service import ProgressService

router = APIRouter(prefix="/progress", tags=["Progress"])


@router.get("/summary", response_model=ProgressSummaryResponse)
def get_progress_summary(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    return ProgressService(db).get_summary(current_user.id)
