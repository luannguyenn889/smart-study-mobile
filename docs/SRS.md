# Software Requirements Specification (SRS)
# Smart Study – AI Learning Assistant

| Thuộc tính | Thông tin |
| :--- | :--- |
| **Tên dự án** | Smart Study – AI Learning Assistant |
| **Phiên bản tài liệu** | `1.2` |
| **Ngày cập nhật** | `2026-12-21` |
| **Nhóm thực hiện** | 4 thành viên (`TV1`, `TV2`, `TV3`, `TV4` – tập trung Frontend Flutter + MVVM trên nền Backend có sẵn) |
| **Tài liệu liên quan** | [Kế hoạch 3 Sprint](./README.md) · [Database Design](./database-design.md) · [Schema SQL](./schema.sql) · [UI Design](./ui-design.md) · [Design Rules](./design-rule.md) |

---

## 1. Giới Thiệu (Introduction)

### 1.1. Mục đích
Tài liệu **SRS (Software Requirements Specification)** đặc tả đầy đủ các yêu cầu chức năng, yêu cầu phi chức năng, giao diện, dữ liệu và lộ trình bàn giao theo **3 Sprint (6 tuần)** cho hệ thống **Smart Study – AI Learning Assistant**. Trên nền Backend FastAPI (`smart-study-backend/`) hiện có và các phần bổ sung theo sprint, cả 4 thành viên (`TV1`, `TV2`, `TV3`, `TV4`) tập trung triển khai Frontend **Flutter (Dart + Material 3 + MVVM)** theo chuẩn thống nhất tại [Kế hoạch 3 Sprint](./README.md).

### 1.2. Phạm vi sản phẩm (Scope)
Smart Study là ứng dụng học tập cá nhân đa nền tảng (Android / iOS, ưu tiên kiểm thử trên Android & iOS) xây dựng bằng Flutter giúp sinh viên:
1. Quản lý môn học và kho tài liệu PDF theo từng môn.
2. Hỏi đáp theo giáo trình với trợ lý AI (**RAG Tutor**) có trích dẫn nguồn xác thực (tên tài liệu, số trang, đoạn trích).
3. Sinh bài kiểm tra trắc nghiệm (**Quiz**) 4 đáp án từ tài liệu, làm bài, chấm điểm tự động và xem lại giải thích kèm nguồn trang.
4. Ôn tập kiến thức bằng **Flashcards** kết hợp thuật toán lặp lại ngắt quãng (**Spaced Repetition**: `Again / Hard / Good / Easy`).
5. Theo dõi **Tiến độ học tập (Progress Dashboard)** và phát hiện chủ đề yếu cần cải thiện.

### 1.3. Ngoài phạm vi MVP (Giai đoạn 3 – Future Scope)
Các tính năng sau được ghi nhận cho giai đoạn mở rộng, **không** triển khai trong 3 Sprint MVP:
- OCR cho PDF dạng ảnh scan không có text selectable.
- Sinh đề thi theo ma trận/cấu trúc cố định.
- Lập kế hoạch học tập tự động bằng AI (AI Study Plan).
- Tương tác giọng nói (Voice Tutor).
- Đồng bộ toàn bộ dữ liệu offline hoàn toàn.

### 1.4. Thuật ngữ & Viết tắt
| Thuật ngữ | Giải thích |
| :--- | :--- |
| **RAG** | *Retrieval-Augmented Generation* – truy xuất đoạn trích liên quan từ tài liệu trước khi gửi LLM tổng hợp câu trả lời. |
| **Citation** | Trích dẫn nguồn gắn trực tiếp từ metadata của chunk (`document_id`, `document_name`, `page`, `chunk_id`, `excerpt`). |
| **Spaced Repetition** | Lặp lại ngắt quãng (biến thể SM-2) tính lịch ôn tập thẻ ghi nhớ theo 4 mức đánh giá. |
| **File Picker** | Cơ chế chọn file hệ thống đa nền tảng (Android/iOS) trên Flutter thông qua gói `file_picker`. |

---

## 2. Mô Tả Tổng Quan Hệ Thống (Overall Description)

### 2.1. Kiến trúc tổng thể
```mermaid
flowchart LR
    Mobile["Flutter App\n(Dart + Material 3\nMVVM + Local Cache + HTTP Client)"]
    API["FastAPI Backend\n(REST API v1 + JWT + Background Worker)"]
    PG["PostgreSQL 18\n(13 bảng nghiệp vụ & metadata)"]
    Chroma["ChromaDB\n(Vector 384d - Cosine Similarity)"]
    Disk["Local File Storage\n(PDF Files)"]
    LLM["LLM Provider\n(Gemini 2.5 Flash / Ollama / OpenAI)"]

    Mobile -->|HTTPS / LAN IP + Bearer JWT| API
    API --> PG
    API --> Chroma
    API --> Disk
    API --> LLM
```

### 2.2. Đối tượng người dùng (User Personas)
- **Sinh viên / Người tự học (Primary User)**: Sử dụng ứng dụng di động (Android/iOS) để lưu giáo trình PDF theo từng môn, hỏi đáp nhanh khi ôn thi, tự kiểm tra bằng Quiz/Flashcards và theo dõi tiến độ.
- **Nhóm phát triển / QA**: Sử dụng Swagger UI (`/docs`) và bộ test tự động (`pytest`, `flutter test`) để kiểm thử API, giao diện và chất lượng RAG.

### 2.3. Ràng buộc thiết kế & vận hành (Constraints)
1. **Bảo mật API Key**: Tuyệt đối không lưu API key LLM trong ứng dụng Flutter (APK/IPA); mọi lời gọi AI phải đi qua Backend.
2. **Retrieval-First**: Không gửi toàn bộ nội dung PDF lên LLM; luôn truy xuất Top-K chunks liên quan từ ChromaDB.
3. **Chống bịa citation**: Citation trả về cho người dùng phải lấy 100% từ metadata của `document_chunks`, không để LLM tự sinh số trang.
4. **An toàn file upload**: Kiểm tra cả phần mở rộng `.pdf`, magic bytes `%PDF-` và giới hạn dung lượng (mặc định `≤ 20 MB`).
5. **Xóa toàn vẹn**: Xóa tài liệu phải xóa đồng thời vector trong ChromaDB, file PDF vật lý và dữ liệu trong PostgreSQL (`ON DELETE CASCADE`).
6. **Kết nối mạng di động**: Không hardcode `localhost` cho thiết bị thật; cấu hình qua `--dart-define=BASE_URL=...` (`10.0.2.2` cho Android Emulator, `localhost` cho iOS Simulator/Web, IP LAN cho thiết bị Android/iOS thật).

---

## 3. Yêu Cầu Chức Năng Theo 3 Sprint (Functional Requirements)

> **Quy ước mã yêu cầu**: `FR-S<Sprint>.<Số>` (Ví dụ: `FR-S1.1` là yêu cầu chức năng thuộc Sprint 1).

### 3.1. Sprint 1 (Tuần 1–2): Core MVVM, Design System, Auth & Thư viện PDF
*Mục tiêu: Hoàn thiện hạ tầng Flutter MVVM, Design System, xác thực người dùng, quản lý môn học và tích hợp luồng upload/polling PDF.*

| Mã YC | Nhóm | Mô tả yêu cầu chi tiết | Endpoint / Module liên quan | Phụ trách |
| :--- | :--- | :--- | :--- | :--- |
| **FR-S1.1** | Auth | Người dùng đăng ký tài khoản mới bằng `email`, `full_name`, `password` (≥ 6 ký tự). Email trùng trả lỗi `409 Conflict`. Mật khẩu băm bằng `bcrypt` trên backend; Flutter validate inline theo mô hình MVVM (`AuthViewModel` / Controller). | `POST /api/v1/auth/register` · `features/auth` | TV1 |
| **FR-S1.2** | Auth | Người dùng đăng nhập nhận cặp `access_token` (JWT) và `refresh_token`. Mọi API nghiệp vụ yêu cầu `Bearer` token hợp lệ và chỉ trả dữ liệu thuộc `current_user.id`. | `POST /api/v1/auth/login`, `GET /api/v1/auth/me` · Auth Interceptor | TV1 |
| **FR-S1.3** | Auth | Tự động làm mới `access_token` khi hết hạn thông qua `refresh_token`. Nếu `refresh_token` không hợp lệ, điều hướng về màn hình Đăng nhập. | `POST /api/v1/auth/refresh` · Refresh Token Interceptor | TV1 |
| **FR-S1.4** | Courses | Người dùng xem danh sách môn học, tạo mới (`name`, `description`, `color_hex`), xem chi tiết, cập nhật và xóa môn học. Xóa môn học xóa tầng toàn bộ tài liệu, vector ChromaDB và file PDF vật lý trên đĩa (`delete_course()`). | `GET/POST /api/v1/courses`, `GET/PATCH/DELETE /api/v1/courses/{id}` · `features/courses` | TV3 |
| **FR-S1.5** | Documents | Người dùng chọn file PDF qua `file_picker` (hệ thống chọn file Android/iOS) và upload vào một môn học. Backend kiểm tra quyền sở hữu môn, đuôi `.pdf`, header `%PDF-`, dung lượng `≤ 20 MB`, lưu file và trả `202 Accepted` ngay lập tức. | `POST /api/v1/documents/upload` · `features/documents` | TV3 |
| **FR-S1.6** | Ingestion | Background worker thực hiện tuần tự: `UPLOADED` → `PROCESSING` → PyMuPDF trích xuất text theo trang → chunking (~700 ký tự, overlap 120, giữ `page_number`, `chunk_index`) → MiniLM embedding (384 chiều) → lưu PostgreSQL (`document_chunks`) + ChromaDB → `READY` (hoặc `FAILED` kèm `error_message`). Flutter cập nhật badge khi theo dõi tài liệu. Dừng polling ở trạng thái cuối, khi rời màn, xóa hoặc kết thúc phiên. | `workers/ingest_worker.py` · `GET /api/v1/documents/{id}/status` | Backend sẵn + TV3 (polling UI) |
| **FR-S1.7** | Documents | Người dùng xem danh sách tài liệu theo môn kèm badge trạng thái (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`) và xóa tài liệu (có hộp thoại xác nhận `AlertDialog`). | `GET /api/v1/documents`, `DELETE /api/v1/documents/{id}` · `features/documents` | TV3 |
| **FR-S1.8** | UI Core & AI Prep | Thiết lập `SmartStudyTheme` (Material 3 tokens), `NavigationBar` 5 tab (`Home`, `Thư viện`, `Luyện tập`, `Tiến độ`, `Cá nhân`), màn hình Onboarding / Welcome, cùng bộ DTO/Model & Shared AI Widgets (`CourseDocumentPickerSheet`, `CitationBottomSheet`). S1 kiểm tra callback bằng dữ liệu mẫu, S2 mở Reader theo FR-S2.2 và FR-S2.5. | `core/designsystem`, `app/navigation`, `features/auth` | TV1, TV2, TV4 |

---

**Nghiệm thu phiên và dữ liệu cục bộ (FR-S1.2–3, FR-S1.7)**. Từ S1, TV1 cho phép đăng xuất tại tab Cá nhân và xóa token khi kết thúc phiên. TV3 cách ly cache theo tài khoản và dọn dữ liệu phiên cũ. TV2 đưa người dùng về Login và chặn truy cập màn riêng tư qua Back. S3 tích hợp lại chức năng này vào hồ sơ đầy đủ.

### 3.2. Sprint 2 (Tuần 3–4): RAG Tutor (Citation), PDF Reader, Quiz Engine & Home
*Mục tiêu: Hoàn thiện các luồng AI cốt lõi trên Flutter (MVVM) — Hỏi đáp theo giáo trình có trích dẫn nguồn, PDF Reader, Hệ thống Quiz và khung Home Dashboard.*

| Mã YC | Nhóm | Mô tả yêu cầu chi tiết | Endpoint / Module liên quan | Phụ trách |
| :--- | :--- | :--- | :--- | :--- |
| **FR-S2.1** | RAG Tutor | Người dùng gửi câu hỏi theo `course_id` (tùy chọn lọc `document_ids` và `session_id`). Backend truy vấn ChromaDB lấy Top-K chunks gửi LLM; Flutter hiển thị hội thoại, gợi ý nhanh và trạng thái đang suy nghĩ. | `POST /api/v1/chat` · `features/tutor` | TV4 |
| **FR-S2.2** | Citation | Mỗi phần tử trong `citations` lấy từ metadata chunk (`document_id`, `document_name`, `page`, `chunk_id`, `excerpt`). Trên Flutter hiển thị dạng chip bấm được để mở BottomSheet xem đoạn trích gốc và nhảy sang PDF Reader. | `CitationChip`, `CitationBottomSheet` · `features/tutor` | TV4 |
| **FR-S2.3** | Fallback & RAG Guard | Lọc ngưỡng `distance` khi truy vấn ChromaDB để câu hỏi ngoài tài liệu không gắn nhầm citation; thêm retry/backoff nhẹ cho `LLMClient`. Khi không đủ ngữ cảnh hoặc LLM lỗi/timeout, backend trả `fallback = true` kèm đoạn trích tham khảo; Flutter hiển thị fallback thân thiện + nút thử lại, không crash. | `RAGService`, `ChromaVectorStore`, `LLMClient` · `TutorChatViewModel`, `QuizViewModel` | TV4, TV1 |
| **FR-S2.4** | Chat History | Lưu lịch sử phiên chat (`chat_sessions`, `chat_messages`), cho phép xem lại danh sách phiên chat (kèm Local Offline Cache) và đánh giá chất lượng câu trả lời (`helpful` / `unhelpful`). | `GET /api/v1/chat/sessions`, `GET /api/v1/chat/sessions/{id}/messages`, `POST /api/v1/chat/messages/{id}/feedback` | TV4 |
| **FR-S2.5** | PDF Reader | Bổ sung `GET /api/v1/documents/{id}/file` trả `FileResponse` (kiểm tra `current_user.id`). Flutter dùng package PDF viewer (ví dụ `pdfrx` / `pdfx` / `syncfusion_flutter_pdfviewer`) mở xem tài liệu theo trang, điều hướng tới đúng số trang từ citation và hiển thị thanh thao tác nhanh (`Hỏi AI`, `Tóm tắt`, `Tạo Quiz`). | `GET /api/v1/documents/{id}/file` · `features/reader` | TV3 |
| **FR-S2.6** | Quiz Gen | Người dùng chọn môn/tài liệu đã `READY`, chủ đề (tùy chọn) và số câu (`1–20`). Backend lọc bắt buộc `DocumentStatus.READY`, kiểm tra số câu hợp lệ `> 0` (không lưu Quiz rỗng nếu LLM sai JSON, trả `503`) và gắn nguồn trang từ chunk gốc. | `POST /api/v1/quizzes/generate` · `features/quiz` | TV1 |
| **FR-S2.7** | Quiz Play | Người dùng làm bài trắc nghiệm trên Flutter (1 câu/màn hình, thanh tiến trình, đếm giờ, chọn đáp án), nộp bài để chấm điểm (`score` 0–100%) và xem màn hình Review chi tiết đúng/sai, giải thích và nguồn trang. | `GET /api/v1/quizzes`, `GET /api/v1/quizzes/{id}`, `POST /api/v1/quizzes/{id}/submit` · `features/quiz` | TV1 |
| **FR-S2.8** | Dashboard | Dựng màn hình Trang chủ (Home Dashboard) hiển thị lời chào, thẻ tiến độ 7 ngày gần nhất, banner gọi nhanh AI Gia sư, danh sách Tiếp tục học (tối đa 3 môn từ `/courses`) và mục Ôn tập hôm nay. S2 nối môn học, Tutor và Quiz. S3 nối thống kê thật và Flashcards. | `GET /api/v1/courses` · `features/dashboard` | TV2 |

---

### 3.3. Sprint 3 (Tuần 5–6): Flashcards, Progress Analytics, Profile, Cache & QA
*Mục tiêu: Khép kín vòng học tập cá nhân với Flashcards lật 3D (SM-2), Progress Dashboard, Profile/Dark Mode, Offline Cache và kiểm thử toàn diện.*

| Mã YC | Nhóm | Mô tả yêu cầu chi tiết | Endpoint / Module liên quan | Phụ trách |
| :--- | :--- | :--- | :--- | :--- |
| **FR-S3.1** | Flashcards Gen | Người dùng tạo bộ flashcard (`1–20` thẻ) từ môn học hoặc tài liệu đã `READY`. Mỗi thẻ gồm `front`, `back` và nguồn `source_document_id`, `source_page`. | `POST /api/v1/flashcards/generate` · `features/flashcards` | TV4 |
| **FR-S3.2** | Spaced Repetition | Hệ thống trả về các thẻ đến hạn ôn (`next_review_at <= now()`). Flutter hiển thị thẻ lật 3D (`300ms`) và chỉ mở khóa 4 nút `again` / `hard` / `good` / `easy` sau khi người dùng lật xem mặt sau. | `GET /api/v1/flashcards/review`, `POST /api/v1/flashcards/{id}/review` · `features/flashcards` | TV4 |
| **FR-S3.3** | Progress | Tổng hợp số môn học, số tài liệu `READY`, tổng số bài quiz đã làm, điểm trung bình, số thẻ flashcard đến hạn, `streak_days`, chuỗi hoạt động 7 ngày gần nhất để vẽ biểu đồ cột (`CustomPaint` / chart widget), tiến độ từng môn và Top 5 **chủ đề yếu** có nút nhảy sang ôn tập (`ProgressService`). | `GET /api/v1/progress/summary` · `features/progress`, `features/dashboard` | TV2 |
| **FR-S3.4** | Profile & Cache | Màn hình Cá nhân hiển thị thông tin user, thống kê tổng quan, chuyển đổi Light/Dark Mode (lưu cục bộ) và Đăng xuất (xóa token + Local Offline Cache). Hoàn thiện offline cache cho danh sách môn học, tài liệu, phiên chat. | `core/database` (Drift trên SQLite), `core/storage` · `features/profile` | TV1, TV3 |
| **FR-S3.5** | Audit & QA | Rà soát toàn bộ Pre-Delivery Checklist (`design-rule.md`), hoàn thiện Unit/Widget Test (`test/`) và Integration Test (`integration_test/`); kiểm thử E2E trên điện thoại Android/iOS thật qua IP LAN. | `smart-study-flutter/test/`, `smart-study-flutter/integration_test/` | TV1, TV2, TV3, TV4 |

---

## 4. Yêu Cầu Giao Diện & Trải Nghiệm Người Dùng (Interface Requirements)

### 4.1. Giao diện người dùng di động (UI)
- Tuân thủ toàn bộ 9 cụm màn hình tại [ui-design.md](./ui-design.md) và quy chuẩn tại [design-rule.md](./design-rule.md).
- Hỗ trợ Light Mode & Dark Mode qua token tập trung (`SmartStudyTheme`), độ tương phản văn bản tối thiểu `4.5:1`.
- Kích thước vùng chạm tối thiểu `48×48` logical pixels (`dp`), khoảng cách giữa các nút liền kề `≥ 8`.
- Hỗ trợ đầy đủ 4 trạng thái UI (`Loading`, `Empty`, `Error`, `Success`) và vùng an toàn (`SafeArea`, `resizeToAvoidBottomInset`, `MediaQuery.viewInsetsOf(context)`).

### 4.2. Giao diện lập trình ứng dụng (API v1)
- Chuẩn RESTful JSON qua prefix `/api/v1`, tài liệu hóa tự động tại `/docs` (OpenAPI/Swagger).
- Chuẩn mã trạng thái HTTP:
  - `200 OK` / `201 Created` / `202 Accepted` (upload PDF) / `204 No Content` (delete)
  - `400 Bad Request` (sai định dạng PDF, dữ liệu không hợp lệ)
  - `401 Unauthorized` (thiếu/sai/hết hạn JWT)
  - `404 Not Found` (không tồn tại hoặc không thuộc quyền sở hữu của user)
  - `409 Conflict` (email đã đăng ký)
  - `413 Payload Too Large` (file PDF > 20 MB)
  - `503 Service Unavailable` (LLM không phản hồi khi tạo Quiz/Flashcard)

---

## 5. Yêu Cầu Dữ Liệu (Data Requirements)
- **PostgreSQL 18**: Lưu trữ 13 bảng quan hệ (`users`, `courses`, `documents`, `document_chunks`, `chat_sessions`, `chat_messages`, `quizzes`, `questions`, `quiz_attempts`, `quiz_answers`, `flashcards`, `flashcard_reviews`, `study_sessions`) theo đúng [schema.sql](./schema.sql) và [database-design.md](./database-design.md).
- **ChromaDB**: Collection `smart_study_chunks` lưu vector 384 chiều (cosine space), đồng bộ 1-1 qua `document_chunks.id`, bắt buộc có metadata `user_id`, `course_id`, `document_id`, `document_name`, `page_number`, `chunk_index`.

---

## 6. Yêu Cầu Phi Chức Năng (Non-Functional Requirements)

| Mã | Nhóm | Yêu cầu cụ thể |
| :--- | :--- | :--- |
| **NFR-1** | **Hiệu năng (Performance)** | - API CRUD thông thường phản hồi `< 300ms` trên mạng LAN.<br>- Truy vấn vector ChromaDB (`top_k = 5`) `< 200ms`.<br>- Thời gian trả lời RAG Chat end-to-end (gồm Gemini) mục tiêu `≤ 5 giây`.<br>- Upload PDF trả `202 Accepted` ngay trong `< 1 giây`, không block request để chờ embedding. |
| **NFR-2** | **Bảo mật (Security)** | - Mật khẩu lưu dạng hash `bcrypt`.<br>- Access token JWT hết hạn sau 60 phút, Refresh token sau 7 ngày.<br>- Kiểm tra `user_id` ở tầng repository/service trên mọi truy vấn để chống truy cập chéo dữ liệu (IDOR).<br>- Không chứa secret key trong mã nguồn Flutter, APK hay IPA. |
| **NFR-3** | **Độ tin cậy (Reliability)** | - Khi LLM mất kết nối hoặc hết quota, hệ thống không crash (HTTP 500), luôn có fallback có cấu trúc.<br>- Lỗi trong quá trình ingest PDF được bắt trọn vẹn, cập nhật `status = FAILED` kèm `error_message` để người dùng biết nguyên nhân. |
| **NFR-4** | **Khả năng bảo trì (Maintainability)** | - Backend tách lớp rõ ràng: `api` → `schemas` → `services` → `repositories` → `models`.<br>- Flutter tách `lib/core/` và `lib/features/` theo chuẩn **MVVM + UDF** (state bất biến, one-shot event, tách widget kết nối state và widget stateless) và **Nested Feature Routing** theo từng Feature Domain để dễ mở rộng màn hình mới không gây xung đột. |
| **NFR-5** | **Khả năng sử dụng (Usability)** | - Ngôn ngữ giao diện tiếng Việt chuẩn, thao tác tới tác vụ học chính trong `≤ 2 chạm`.<br>- Hiển thị cảnh báo rõ câu trả lời AI chỉ mang tính tham khảo và luôn đính kèm nguồn trang để đối chiếu. |

---

## 7. Ma Trận Kiểm Thử & Nghiệm Thu Theo Sprint (Acceptance Matrix)

| Sprint | Tiêu chí nghiệm thu (Acceptance Criteria) |
| :--- | :--- |
| **Sprint 1** | 1. Đăng ký, đăng nhập, refresh token thành công trên Flutter & Swagger.<br>2. Tạo, xem chi tiết, sửa và xóa môn học hoạt động và cách ly theo `user_id`.<br>3. Upload PDF hợp lệ → trạng thái chuyển `UPLOADED → PROCESSING → READY`; upload file `.txt` hoặc `> 20 MB` bị từ chối.<br>4. Xóa tài liệu hoặc môn phải dọn hết file liên quan, `document_chunks` trong PostgreSQL và vectors trong ChromaDB.<br>5. Đổi tài khoản trên cùng thiết bị không làm lộ dữ liệu phiên trước. |
| **Sprint 2** | 1. Hỏi đáp nội dung có trong PDF (VD: `Giao_trinh_Java_OOP_PTIT.pdf`) trả câu trả lời đúng ngữ cảnh kèm `citations` khớp tên file và số trang thực tế.<br>2. Hỏi chéo môn hoặc ngoài tài liệu không bịa citation.<br>3. Ngắt kết nối LLM vẫn trả về fallback an toàn và đoạn trích tham khảo.<br>4. Sinh quiz 4 đáp án, làm bài, chấm điểm và xem lại giải thích + nguồn trang end-to-end. |
| **Sprint 3** | 1. Sinh flashcard và ôn tập cập nhật `next_review_at` chính xác theo 4 mức `again/hard/good/easy`.<br>2. Progress Dashboard hiển thị đúng điểm TB, tiến độ môn và chủ đề yếu từ các câu trả lời sai.<br>3. Bộ test `pytest` backend, `flutter analyze` và `flutter test` pass 100%.<br>4. Chạy demo thông suốt trên điện thoại thật (Android / iOS) kết nối backend qua IP LAN. |

### 7.1. Quy ước thống nhất khi nghiệm thu
- Hoạt động bảy ngày là bảy ngày lịch gần nhất tính cả hôm nay, theo múi giờ thiết bị; nhãn biểu đồ thể hiện thứ tương ứng. TV2 gửi múi giờ thiết bị dạng tên IANA qua tham số `timezone` của `GET /progress/summary`. Backend mặc định UTC nếu client cũ bỏ qua tham số.
- Thời gian học chỉ hiển thị khi có nguồn thời lượng đáng tin cậy và thống nhất đơn vị; không suy ra thời lượng từ số lượt hoạt động.
- Các chỉ tiêu NFR được kiểm tra và ghi lại điều kiện đo, kết quả và ngoại lệ trong quá trình nghiệm thu; các bước cụ thể nằm trong tài liệu từng sprint.
