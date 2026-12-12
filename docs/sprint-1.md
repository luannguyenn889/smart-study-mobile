# Sprint 1 (Tuần 1–2): Foundation, Auth, Course CRUD & PDF Ingestion

## 1. Mục Tiêu Sprint
Xây dựng nền tảng hoàn chỉnh cho cả Backend (`FastAPI + PostgreSQL/pgvector`) và Android (`Jetpack Compose + Hilt + Retrofit + Room`), hoàn thiện luồng:
**Đăng ký / Đăng nhập (JWT) → Quản lý môn học (CRUD) → Upload PDF → Xử lý nền (Extract → Chunk → Embed → pgvector) → Hiển thị trạng thái `READY`**.

---

## 2. Phân Công Chi Tiết Cho 4 Thành Viên

### TV1 – Backend Core & DevOps
- [ ] **Scaffold Backend & Docker**:
  - Tạo cấu trúc `backend/app/{api,core,models,schemas,repositories,services,workers}`, `migrations/`, `tests/`.
  - Viết `docker-compose.yml` chạy PostgreSQL `pgvector/pgvector:pg16`, file `.env.example`, cấu hình `pydantic-settings`.
- [ ] **Database & Alembic Migration (Đợt 1)**:
  - Thiết kế ORM models & migration cho `users`, `courses`, `documents`, `document_chunks` (vector 384 chiều, FK `ON DELETE CASCADE`).
- [ ] **Auth JWT (`services/auth/`)**:
  - `POST /api/v1/auth/register`, `POST /api/v1/auth/login`, `POST /api/v1/auth/refresh`.
  - Hash password (`bcrypt`/`argon2`), dependency `get_current_user` kiểm tra quyền sở hữu dữ liệu theo `user_id`.
- [ ] **Courses & Documents API**:
  - `GET/POST /api/v1/courses`, `GET/PATCH/DELETE /api/v1/courses/{id}`.
  - `POST /api/v1/documents/upload` (validate đuôi `.pdf`, magic bytes `%PDF-`, giới hạn dung lượng ≤ 20MB, lưu file, trả về `202 Accepted` và kích hoạt background task của TV2).
  - `GET /api/v1/documents`, `GET /api/v1/documents/{id}/status`, `DELETE /api/v1/documents/{id}` (xóa file vật lý + xóa DB cascade).

### TV2 – AI / RAG Pipeline Engineer
- [ ] **PDF Extraction (`services/documents/extractor.py`)**:
  - Dùng `PyMuPDF` (`fitz`) trích xuất text sạch theo từng trang, giữ chính xác `page_number` (1-based). Xử lý trường hợp PDF rỗng/scan không có text (đánh dấu `FAILED` kèm thông báo rõ).
- [ ] **Chunking Strategy (`services/documents/chunker.py`)**:
  - Chia đoạn văn bản (~500–800 ký tự, overlap ~100 ký tự), giữ nguyên metadata `{ document_id, page_number, chunk_index, content }`.
- [ ] **Embedding Service (`services/documents/embedder.py`)**:
  - Tích hợp model `sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2` (384 chiều, hỗ trợ tốt tiếng Việt & tiếng Anh), hỗ trợ batch embedding để tối ưu tốc độ.
- [ ] **Background Worker (`workers/ingest_worker.py`)**:
  - Nhận `document_id`, cập nhật trạng thái tuần tự `UPLOADED → PROCESSING → READY` (hoặc `FAILED` + `error_message` nếu lỗi).
  - Lưu hàng loạt `document_chunks` vào PostgreSQL (`pgvector`).
- [ ] **Kiểm thử chất lượng ingest**:
  - Test trên 3–5 file PDF giáo trình tiếng Việt & tiếng Anh, kiểm tra thời gian xử lý và độ chính xác số trang.

### TV3 – Android Core & Management UI
- [ ] **Nâng cấp Gradle & Dependency Injection (`smartstudyandroid/`)**:
  - Cấu hình `libs.versions.toml` và `app/build.gradle.kts` thêm: Hilt (KSP), Navigation Compose, Retrofit + OkHttp + Kotlinx Serialization, Room, DataStore Preferences, Coroutines/Flow.
  - Cấu hình `BuildConfig.BASE_URL` đọc từ `local.properties` (fallback `http://10.0.2.2:8000/api/v1/`).
- [ ] **Tầng `core/`**:
  - `core/network`: Retrofit client, `AuthInterceptor` gắn Bearer token, `TokenAuthenticator` tự động gọi `/auth/refresh`.
  - `core/database`: Setup Room database + DAO cơ bản cho `CourseEntity` (chuẩn bị cache).
  - `core/common`: Wrapper `UiState` / `Resource` (`Loading`, `Success`, `Error`).
- [ ] **Tính năng Auth & Courses & Documents**:
  - `feature/auth`: Màn hình Login, Register, lưu token vào DataStore, tự động điều hướng khi đã đăng nhập.
  - `feature/courses`: Danh sách môn học, dialog tạo/sửa/xóa môn học.
  - `feature/documents`: Danh sách PDF trong môn, chọn file PDF qua SAF (`OpenDocument`), upload multipart, polling trạng thái (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`), xóa tài liệu.

### TV4 – Android AI Features & QA
- [ ] **Design System (`core/designsystem/`)**:
  - Thiết lập Material 3 Theme (ColorScheme, Typography, Shapes) đồng bộ cho toàn app.
  - Xây dựng các component tái sử dụng: `SmartStudyTopBar`, `LoadingView`, `EmptyStateView`, `ErrorRetryView`, `StatusBadge` (cho trạng thái PDF), `PrimaryButton`.
- [ ] **Khung Navigation tổng (`app/navigation/`)**:
  - Thiết kế NavGraph & Bottom Navigation Bar (Dashboard, Courses, Tutor, Progress) kết nối sẵn các màn hình placeholder cho Sprint 2–3.
- [ ] **API Contract & Bộ Test Sprint 1**:
  - Tạo Postman/Insomnia collection cho toàn bộ endpoint Sprint 1 (`auth`, `courses`, `documents`).
  - Viết test kiểm tra edge cases: upload file không phải PDF, file > 20MB, user A truy cập môn/tài liệu của user B (phải trả `403/404`), xóa document kiểm tra DB sạch chunks.

---

## 3. API Contract Chốt Trong Sprint 1
| Method | Endpoint | Mô tả |
| :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | Đăng ký tài khoản mới |
| `POST` | `/api/v1/auth/login` | Đăng nhập, trả về `access_token`, `refresh_token` |
| `POST` | `/api/v1/auth/refresh` | Cấp lại `access_token` mới |
| `GET / POST` | `/api/v1/courses` | Lấy danh sách / tạo môn học của user |
| `GET / PATCH / DELETE` | `/api/v1/courses/{id}` | Xem chi tiết / sửa / xóa môn học |
| `POST` | `/api/v1/documents/upload` | Upload PDF (multipart + `course_id`), chạy ingest nền |
| `GET` | `/api/v1/documents` | Danh sách PDF (lọc theo `course_id`) |
| `GET` | `/api/v1/documents/{id}/status` | Kiểm tra trạng thái xử lý PDF |
| `DELETE` | `/api/v1/documents/{id}` | Xóa PDF + file lưu trữ + toàn bộ chunks |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done)
- [ ] `docker-compose up` khởi động PostgreSQL + `pgvector` và migration Alembic chạy sạch không lỗi.
- [ ] Toàn bộ API Sprint 1 chạy pass bộ test Postman/pytest, có phân quyền theo `user_id`.
- [ ] App Android build thành công, đăng nhập được, tạo môn, upload PDF và thấy trạng thái tự chuyển sang `READY`.
- [ ] Xóa tài liệu từ Android xóa sạch file trên server và toàn bộ bản ghi trong `document_chunks`.
