# Smart Study – AI Learning Assistant (Tài Liệu Kế Hoạch 3 Sprint)

Tài liệu này mô tả lộ trình phát triển **Smart Study** trong **3 Sprint (6 tuần)** và phân công công việc chi tiết cho **nhóm 4 thành viên**, tập trung vào **Frontend Flutter (Dart + Material 3 + MVVM)** trên nền Backend FastAPI đã có sẵn (`smart-study-backend/`).

## 1. Danh Mục Tài Liệu
- [Đặc Tả Yêu Cầu Phần Mềm – SRS (`SRS.md`)](./SRS.md)
- [Design Rules & UI/UX Guidelines (`design-rule.md`)](./design-rule.md)
- [Thiết Kế Giao Diện & Cụm Màn Hình MVP (`ui-design.md`)](./ui-design.md)
- [Phân Tích & Thiết Kế Cơ Sở Dữ Liệu (PostgreSQL + ChromaDB)](./database-design.md)
- [PostgreSQL Schema DDL (`schema.sql`)](./schema.sql)
- [Sprint 1 – Core MVVM, Design System, Auth & Library](./sprint-1.md) (Tuần 1–2)
- [Sprint 2 – RAG Tutor, PDF Reader, Quiz Engine & Home](./sprint-2.md) (Tuần 3–4)
- [Sprint 3 – Flashcards, Progress Analytics, Cache & QA](./sprint-3.md) (Tuần 5–6)

---

## 2. Cơ Cấu Nhóm 4 Thành Viên (Flutter MVVM và tích hợp FastAPI)

Thay vì chia cứng theo số lượng màn hình cố định, cả 4 thành viên sở hữu **trọn vẹn miền nghiệp vụ (Feature Domain)** trên Flutter (`smart-study-flutter/`) theo mô hình **MVVM**, đồng thời phụ trách luôn **các bản vá/bổ sung nhỏ của API Backend/RAG** tương ứng với domain của mình:

| Thành viên | Trụ cột Core Flutter | Feature Domain & Cụm màn hình MVP | Bản vá Backend / RAG đi kèm (`smart-study-backend/`) |
| :--- | :--- | :--- | :--- |
| **TV1** | `pubspec.yaml` + Riverpod + `lib/core/network` (HTTP Client, Auth/Refresh Token Interceptor) + `lib/core/storage` + `lib/core/common` | **Account & Quiz Domain**:<br>• `lib/features/auth` (Onboarding, Login, Register, màn phụ tài khoản)<br>• `lib/features/quiz` (Hub, Config, Play, Result/Review)<br>• `lib/features/profile` (Profile, Settings, Dark/Light Mode) | • **Quiz Integrity** (`app/services/quiz/quiz_service.py`): lọc `DocumentStatus.READY`, chặn lưu Quiz rỗng 0 câu khi LLM trả sai JSON (trả `503`) |
| **TV2** | `lib/core/designsystem` (`SmartStudyTheme`, Tokens, Shared Widgets, Shimmer) + `lib/app/navigation` (Nested Feature Routing + Bottom `NavigationBar` 5 tab) | **Dashboard & Analytics Domain**:<br>• `lib/features/dashboard` (Trang chủ, Quick Actions)<br>• `lib/features/progress` (Thống kê, biểu đồ `CustomPaint` / chart widget 7 ngày, Chủ đề yếu) | • **Progress Analytics** (`app/services/progress/progress_service.py`, `app/schemas/progress.py`): bổ sung `streak_days` và mảng hoạt động 7 ngày gần nhất |
| **TV3** | `lib/core/database` (Local Offline Cache dùng Drift trên SQLite) + UI/UX Accessibility Audit toàn app ([design-rule.md](./design-rule.md)) | **Library & Reader Domain**:<br>• `lib/features/courses` & `lib/features/documents` (Thư viện, CRUD môn, Upload PDF qua `file_picker`, Polling)<br>• `lib/features/reader` (PDF Reader, Jump to Page, Quick Bar) | • **PDF Stream & Cleanup**: thêm `GET /api/v1/documents/{id}/file` (`app/api/documents.py`) cho PDF Reader; kiểm tra `delete_document()` và sửa `delete_course()` (`app/api/courses.py`) xóa sạch file PDF vật lý trên đĩa |
| **TV4** | DTO và repository Tutor, Flashcards + Shared AI Widgets (`CourseDocumentPickerSheet`, `CitationChip`, `CitationBottomSheet`) + Widget/Integration Test (`test/`, `integration_test/`) & Demo LAN | **AI Interactive Domain**:<br>• `lib/features/tutor` (Sessions, RAG Chat, Citation Sheet, Feedback, Fallback)<br>• `lib/features/flashcards` (Hub, Tạo thẻ, Review lật 3D SM-2, Tổng kết) | • **RAG Core & LLM Reliability**: thêm ngưỡng lọc cosine `distance` (`app/services/rag/rag_service.py`), guard collection rỗng/nhỏ hơn `top_k` (`app/core/vector_store.py`), retry/backoff nhẹ `429`/timeout (`app/services/rag/llm_client.py`) |

> [!TIP]
> **Nguyên tắc phối hợp không bị nghẽn (No-blocker workflow)**:
> - **Ngày 1–2 Sprint 1**: **TV1** chốt cấu hình `pubspec.yaml` / State Management / `lib/core/network` / `lib/core/common` và **TV2** chốt `lib/core/designsystem` + khung **Nested Feature Routing** trong `lib/app/navigation/` (kèm màn hình placeholder), merge sớm vào `develop` để TV3 và TV4 code song song mà không đụng file chung.
> - **TV4** trong Sprint 1 chuẩn hóa DTO Tutor và Flashcards khớp với `smart-study-backend/app/schemas/` và dựng Mock Repository + Widget mẫu, giúp toàn nhóm dựng UI mượt mà kể cả khi chưa bật server.

---

Xem [bảng 8 nhóm route, 5 tab và lịch tích hợp](./sprint-1.md#6-điều-hướng-và-mốc-bàn-giao) cùng [phân quyền tệp dùng chung](./coding_convention.md#flutter-và-dart).

## 3. Quy Tắc Mở Rộng Khi Phát Sinh Màn Hình Mới (Dynamic Screen Rule)

Ứng dụng thực tế không cố định ở 9 màn hình (mỗi cụm như `Auth`, `Quiz`, `Tutor`, `Flashcards` đã gồm nhiều màn con và có thể phát sinh thêm *Tìm kiếm*, *Quên/Đổi mật khẩu*, *Lịch sử làm bài*, *Thông báo*...). Nhóm áp dụng 3 quy tắc sau:

1. **Tự động tiếp nhận theo Feature Domain**:
   - Màn hình mới phát sinh thuộc domain nào thì **chủ sở hữu domain đó** (bảng Mục 2) tự động phụ trách đủ 3 lớp MVVM (`Screen/Widget` + `ViewModel/Controller/Notifier` + `Repository`):
     - Tài khoản / Bảo mật / Quiz → **TV1**
     - Tổng quan / Thống kê / Nhắc nhở → **TV2**
     - Môn học / Tài liệu / Đọc PDF / Tìm kiếm học liệu → **TV3**
     - Chat AI / Flashcards / Công cụ AI → **TV4**
2. **Nested Feature Routing theo từng Feature (`*_routes.dart`)**:
   - TV2 chỉ quản lý cấp định tuyến gốc (`auth`, `dashboard`, `library`, `quiz`, `tutor`, `flashcards`, `progress`, `profile`) trong `lib/app/navigation/`.
   - Mỗi TV tự quản lý các route con và cấu hình route bên trong thư mục `lib/features/<tên>/navigation/`. Khi thêm màn hình phụ mới, TV chỉ sửa nội bộ file của mình — **không sửa router gốc dùng chung**, triệt tiêu xung đột Git.
3. **Quỹ Buffer (~15–20% cuối mỗi Sprint)**:
   - Mỗi Sprint giữ khoảng 15–20% buffer ở cuối tuần thứ 2. Ưu tiên tích hợp, sửa lỗi và review. Tính năng mới ngoài SRS được ghi vào backlog để nhóm ước lượng và thống nhất phạm vi.

---

## 4. Chuẩn Kiến Trúc Frontend Flutter: MVVM + Unidirectional Data Flow (UDF)

Mọi tính năng trong `smart-study-flutter/` bắt buộc tuân thủ cấu trúc **MVVM 3 tầng** kết hợp **Riverpod**:

1. **Model / Data Layer (`lib/core/network`, `lib/core/database`, `lib/core/storage`, `lib/features/<name>/data/`)**:
   - `DTO/Model` (`fromJson` / `toJson`), API client / service, Local Offline Cache (Drift trên SQLite), Secure Storage / Preferences.
   - `Repository` interface & implementation: nguồn dữ liệu duy nhất (Single Source of Truth), ánh xạ DTO ↔ Domain/UI model, chuẩn hóa lỗi mạng (`401`, `404`, `413`, `503`/timeout) thành kiểu kết quả rõ ràng (`Result` / sealed error).
2. **ViewModel Layer (`lib/features/<name>/presentation/` — ViewModel / Controller / Notifier)**:
   - Giữ trạng thái màn hình bất biến (`*UiState` immutable, expose dạng stream/notifier theo chuẩn state management đã chọn).
   - Phát các sự kiện một lần (navigation, `SnackBar`, dialog) qua luồng event riêng (one-shot stream / listener callback) — không lưu vào state bền vững để tránh lặp sự kiện khi rebuild.
   - Xử lý logic gọi Repository; **tuyệt đối không** phụ thuộc `BuildContext` hoặc widget UI bên trong ViewModel/Controller.
3. **View Layer (`lib/features/<name>/presentation/`, Flutter Widgets)**:
   - Tách rõ **Screen/Page kết nối state** (đọc state từ ViewModel/Controller, lắng nghe sự kiện một lần) và **Stateless Presentation Widget** (chỉ nhận `uiState` + callbacks `onAction`).
   - Nhờ tách lớp này, mọi màn hình (kể cả màn phát sinh mới) đều dễ viết Widget Test độc lập và kiểm tra ở cả Light/Dark Mode, chiều rộng `360dp`, `textScaler = 1.3` mà không cần backend.

---

## 5. Tổng Quan Lộ Trình 3 Sprint

| Sprint | Thời gian | Trọng tâm chính | Kết quả bàn giao (Milestone) |
| :--- | :--- | :--- | :--- |
| **Sprint 1** | Tuần 1–2 | Core MVVM, Design System, Nested Feature Routing, Auth & Thư viện PDF | App chạy khung 5 tab Material 3, Đăng nhập/Đăng ký JWT, Tạo môn học, Upload PDF & polling trạng thái `READY`, sửa lỗi xóa file khi xóa môn |
| **Sprint 2** | Tuần 3–4 | RAG Tutor (Citation), PDF Reader, Quiz Engine, Home & Vá lõi RAG/Quiz/PDF | Hỏi đáp AI kèm Citation BottomSheet → nhảy sang đúng trang PDF Reader; Làm/Chấm/Review Quiz; Khung Dashboard; hoàn tất vá ngưỡng RAG, retry LLM, stream PDF & chặn Quiz rỗng |
| **Sprint 3** | Tuần 5–6 | Flashcards 3D, Progress Analytics, Profile, Cache & QA | Biểu đồ 7 ngày & Streak nối dữ liệu thật (`ProgressService`), Flashcards lật 3D (SM-2), Profile/Dark Mode, Local Offline Cache, Pre-Delivery Audit, Unit/Widget/Integration Test & Demo LAN |

---

## 6. Quy Ước Kỹ Thuật & Git Workflow

### 6.1. Nhánh Git (Branching)
- `main`: nhánh ổn định cho demo cuối mỗi Sprint.
- `develop`: nhánh tích hợp chung.
- Feature branch theo định dạng: `feat/s<sprint>-<tv>-<ten-ngan>`
  - Ví dụ: `feat/s1-tv1-core-auth`, `feat/s1-tv2-designsystem-nav`, `feat/s1-tv3-library-cache`, `feat/s2-tv4-tutor-mvvm`.
- Mọi Pull Request vào `develop` cần tối thiểu **1 thành viên khác review** (ưu tiên review chéo cặp `TV1 ↔ TV4`, `TV2 ↔ TV3`) và phải đạt checklist tại [design-rule.md](./design-rule.md).

### 6.2. Ràng Buộc Bắt Buộc
1. **Bảo mật API Key**: Không lưu API key LLM trong `smart-study-flutter/`. Mọi gọi LLM đi qua `smart-study-backend/`.
2. **Kết nối mạng đa nền tảng**: Không hardcode `localhost` cho thiết bị thật. Dùng `--dart-define=BASE_URL=...` (mặc định `http://10.0.2.2:8000/api/v1` cho Android Emulator, `http://localhost:8000/api/v1` cho iOS Simulator/Web, cấu hình IP LAN `http://<IP_LAN>:8000/api/v1` cho điện thoại Android/iOS thật).
3. **Tuân thủ Design Tokens**: Mọi màn hình trong `lib/features/` dùng 100% `SmartStudyTheme` từ `lib/core/designsystem`, không hardcode hex/kích thước rải rác.
4. **MVVM & UDF nghiêm ngặt**: Không gọi API trực tiếp trong `build()`; không truyền `BuildContext` vào ViewModel/Controller; mọi danh sách `ListView.builder`/`GridView.builder` có `ValueKey` ổn định và đủ 4 trạng thái `Loading / Empty / Error / Success`.
5. **Fallback AI**: Khi backend trả `fallback = true` hoặc lỗi `503`/timeout, ứng dụng Flutter phải hiển thị trạng thái fallback/lỗi rõ ràng kèm nút thử lại, không crash app.
6. **Kiểm thử Backend sau khi vá lõi**: Mọi chỉnh sửa trong `smart-study-backend/` phải chạy pass `pytest` (`tests/test_api_and_rag.py`) trước khi merge.

## 7. Lập kế hoạch và theo dõi thực tế

Trước mỗi sprint, nhóm kiểm tra API và dữ liệu backend thực tế, chia backlog thành đầu việc có người phụ trách, phụ thuộc, tiêu chí nghiệm thu và ước lượng; đối chiếu với thời gian thực có của từng thành viên. Giữ 15–20% năng lực làm buffer, ưu tiên luồng MVP và báo sớm khi vượt năng lực. Kiểm thử và review xuyên suốt mỗi sprint; mục chưa đạt được ghi nhận, phân công và đưa vào kế hoạch tiếp theo.

Quy tắc làm việc chung: [Coding convention](./coding_convention.md).
