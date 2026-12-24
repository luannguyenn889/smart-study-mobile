# Smart Study Backend (FastAPI + ChromaDB RAG)

Backend cho ứng dụng **Smart Study – AI Learning Assistant**, sử dụng **FastAPI**, **SQLAlchemy + Alembic**, **PyMuPDF**, **multilingual MiniLM** và **ChromaDB** để lưu vector RAG.

## 1. Cấu trúc thư mục
```text
smart-study-backend/
├── app/
│   ├── api/            # FastAPI routers v1 (auth, courses, documents, chat, quizzes, flashcards, progress)
│   ├── core/           # config, database, security (JWT), vector_store (ChromaDB)
│   ├── models/         # SQLAlchemy ORM models
│   ├── schemas/        # Pydantic v2 schemas
│   ├── repositories/   # Data access layer
│   ├── services/       # auth, documents, rag, quiz, flashcards, progress
│   ├── workers/        # Background PDF ingest worker
│   └── main.py         # FastAPI entrypoint
├── migrations/         # Alembic migrations
├── tests/              # Pytest suite
├── requirements.txt
└── .env.example
```

## 2. Chạy bằng `venv` (Windows PowerShell)

```powershell
cd d:\smart-study-mobile\smart-study-backend

# 1. Kích hoạt môi trường ảo (đã tạo sẵn)
.\venv\Scripts\Activate.ps1

# 2. Tạo file .env từ mẫu (tùy chỉnh LLM_PROVIDER, DATABASE_URL nếu cần)
Copy-Item .env.example .env

# 3. Chạy server (bind 0.0.0.0 để Flutter qua Emulator/Simulator/LAN kết nối được)
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

- Swagger UI: `http://localhost:8000/docs`
- Health check: `http://localhost:8000/health`
- Android Emulator gọi: `http://10.0.2.2:8000/api/v1`
- iOS Simulator / Web / Desktop (cùng máy) gọi: `http://localhost:8000/api/v1`
- Điện thoại thật (Android / iOS) cùng Wi-Fi gọi: `http://<IP_LAN_CUA_MAY_TINH>:8000/api/v1`

## 3. API tài liệu PDF

- `GET /api/v1/documents/{document_id}/file` trả PDF với `Content-Type: application/pdf`; endpoint yêu cầu đăng nhập và chỉ đọc được tài liệu thuộc tài khoản hiện tại.
- Xóa tài liệu hoặc môn học chỉ xóa bản ghi/vector sau khi dọn file PDF trên đĩa thành công. Nếu hệ thống không xóa được file, API trả lỗi để giữ bản ghi và cho phép thử xóa lại.

## 4. Chạy Kiểm Thử (`pytest`)
```powershell
.\venv\Scripts\pytest.exe -v
```
