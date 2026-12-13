# Smart Study – AI Learning Assistant (Tài Liệu Kế Hoạch 3 Sprint)

Tài liệu này mô tả lộ trình phát triển **Smart Study** trong **3 Sprint (6 tuần)** và phân công công việc chi tiết cho **nhóm 4 thành viên**.

## 1. Danh Mục Tài Liệu
- [Đặc Tả Yêu Cầu Phần Mềm – SRS (`SRS.md`)](./SRS.md)
- [Design Rules & UI/UX Guidelines (`design-rule.md`)](./design-rule.md)
- [Thiết Kế Giao Diện 9 Màn Hình (UI/UX)](./ui-design.md)
- [Phân Tích & Thiết Kế Cơ Sở Dữ Liệu (PostgreSQL + ChromaDB)](./database-design.md)
- [PostgreSQL Schema DDL (`schema.sql`)](./schema.sql)
- [Sprint 1 – Foundation, Auth, Courses & PDF Ingestion](./sprint-1.md) (Tuần 1–2)
- [Sprint 2 – RAG Tutor (Citation) & Quiz Engine](./sprint-2.md) (Tuần 3–4)
- [Sprint 3 – Progress Dashboard, Flashcards & Hoàn Thiện](./sprint-3.md) (Tuần 5–6)

---

## 2. Cơ Cấu Nhóm 4 Thành Viên

| Thành viên | Vai trò chính | Phạm vi sở hữu (Ownership) |
| :--- | :--- | :--- |
| **TV1** | **Backend Core & DevOps** | `backend/` core, Docker (`postgres + pgvector`), Alembic migrations, Auth JWT, Courses, Document Upload/Delete, Progress API, API Docs |
| **TV2** | **AI / RAG Pipeline Engineer** | PyMuPDF extraction, Chunking, MiniLM Embedding, `pgvector` search, LLM Provider + Fallback, RAG Tutor (Citation), Quiz & Flashcards Generation, Spaced Repetition |
| **TV3** | **Android Core & Management UI** | `smartstudyandroid/core/` (Hilt, Retrofit/OkHttp, AuthInterceptor, Room, DataStore, Navigation), `feature/auth`, `feature/courses`, `feature/documents`, `feature/dashboard`, `feature/progress` |
| **TV4** | **Android AI Features & QA** | `core/designsystem` (shared UI components), `feature/tutor`, `feature/quiz`, `feature/flashcards`, Postman/Integration test, kiểm thử máy thật qua mạng LAN, tài liệu demo |

> [!TIP]
> **Nguyên tắc phối hợp không bị nghẽn (No-blocker workflow)**:
> - Đầu mỗi Sprint (ngày 1), **TV1 + TV2** chốt **OpenAPI / JSON Schema** trước để **TV3 + TV4** có thể dựng UI và Mock Repository song song mà không phải chờ backend code xong.
> - **TV4** trong Sprint 1 phụ trách `designsystem` + khung điều hướng + bộ test API/UI cơ bản, giúp TV3 tập trung vào Networking/Auth/Courses/Upload.

---

## 3. Tổng Quan Lộ Trình 3 Sprint

| Sprint | Thời gian | Trọng tâm chính | Kết quả bàn giao (Milestone) |
| :--- | :--- | :--- | :--- |
| **Sprint 1** | Tuần 1–2 | Foundation, Auth, Course CRUD, PDF Ingestion | Đăng nhập Android → Tạo môn → Upload PDF → Background ingest ra vector `READY` trong `pgvector` |
| **Sprint 2** | Tuần 3–4 | RAG Tutor có Citation & Hệ thống Quiz | Hỏi đáp theo PDF kèm trích dẫn trang chính xác + Tạo/Làm/Chấm/Review Quiz end-to-end |
| **Sprint 3** | Tuần 5–6 | Progress Dashboard, Flashcards & Polish | Dashboard tiến độ + Flashcards (Again/Hard/Good/Easy) + Kiểm thử LAN + Demo & Báo cáo |

---

## 4. Quy Ước Kỹ Thuật & Git Workflow

### 4.1. Nhánh Git (Branching)
- `main`: nhánh ổn định cho demo cuối mỗi Sprint.
- `develop`: nhánh tích hợp chung.
- Feature branch theo định dạng: `feat/s<sprint>-<tv>-<ten-ngan>`
  - Ví dụ: `feat/s1-tv1-auth-jwt`, `feat/s1-tv2-pdf-ingestion`, `feat/s1-tv3-android-core`, `feat/s2-tv4-tutor-ui`.
- Mọi Pull Request vào `develop` cần tối thiểu **1 thành viên cùng mảng review** (TV1 ↔ TV2, TV3 ↔ TV4).

### 4.2. Ràng Buộc Bắt Buộc
1. **Bảo mật API Key**: Không lưu API key LLM trong `smartstudyandroid/`. Mọi gọi LLM đi qua `backend/`.
2. **Kết nối mạng Android**: Không hardcode `localhost`. Dùng `BuildConfig.BASE_URL` (mặc định `http://10.0.2.2:8000/api/v1/` cho Emulator, cấu hình IP LAN trong `local.properties` cho máy thật).
3. **Citation xác thực**: Citation trả về từ `/chat` bắt buộc lấy trực tiếp từ metadata của `document_chunks`, không để LLM tự sinh số trang.
4. **Toàn vẹn dữ liệu**: Xóa document phải xóa đồng thời file PDF vật lý và toàn bộ `document_chunks` (`ON DELETE CASCADE`).
5. **Fallback AI**: Backend luôn trả lỗi/fallback có cấu trúc khi LLM hết quota hoặc timeout; Android hiển thị trạng thái lỗi rõ ràng và nút thử lại.
