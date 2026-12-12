from fastapi import APIRouter

from app.api import auth, chat, courses, documents, flashcards, progress, quizzes

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(courses.router)
api_router.include_router(documents.router)
api_router.include_router(chat.router)
api_router.include_router(quizzes.router)
api_router.include_router(flashcards.router)
api_router.include_router(progress.router)
