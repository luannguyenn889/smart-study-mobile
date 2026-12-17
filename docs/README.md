# Smart Study – AI Learning Assistant (Tài Liệu Kế Hoạch 3 Sprint)

Tài liệu này mô tả lộ trình phát triển **Smart Study** trong **3 Sprint (6 tuần)** và phân công công việc chi tiết cho **nhóm 4 thành viên**, tập trung toàn lực vào **Frontend Android (Jetpack Compose + Material 3 + MVVM)** trên nền Backend FastAPI đã có sẵn (`smart-study-backend/`).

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

## 2. Cơ Cấu Nhóm 4 Thành Viên (100% Frontend Jetpack Compose + MVVM)

Thay vì chia cứng theo số lượng màn hình cố định, cả 4 thành viên sở hữu **trọn vẹn miền nghiệp vụ (Feature Domain)** trên Android (`smartstudyandroid/`) theo mô hình **MVVM**, đồng thời phụ trách luôn **các bản vá/bổ sung nhỏ của API Backend/RAG** tương ứng với domain của mình:

| Thành viên | Trụ cột Core Android | Feature Domain & Cụm màn hình MVP | Bản vá Backend / RAG đi kèm (`smart-study-backend/`) |
| :--- | :--- | :--- | :--- |
| **TV1** | Gradle/Hilt + `core/network` (`AuthInterceptor`, `TokenAuthenticator`) + `core/datastore` + `core/common` | **Account & Quiz Domain**:<br>• `feature/auth` (Onboarding, Login, Register, màn phụ tài khoản)<br>• `feature/quiz` (Hub, Config, Play, Result/Review)<br>• `feature/profile` (Profile, Settings, Dark/Light Mode) | • **Quiz Integrity** (`app/services/quiz/quiz_service.py`): lọc `DocumentStatus.READY`, chặn lưu Quiz rỗng 0 câu khi LLM trả sai JSON (trả `503`) |
| **TV2** | `core/designsystem` (`SmartStudyTheme`, Tokens, Shared Components, Shimmer) + `app/navigation` (Nested NavGraph + Bottom Bar 5 tab) | **Dashboard & Analytics Domain**:<br>• `feature/dashboard` (Trang chủ, Quick Actions)<br>• `feature/progress` (Thống kê, biểu đồ `Canvas` 7 ngày, Chủ đề yếu) | • **Progress Analytics** (`app/services/progress/progress_service.py`, `app/schemas/progress.py`): bổ sung `streak_days` và mảng hoạt động 7 ngày (`T2–CN`) |
| **TV3** | `core/database` (Room Offline Cache) + UI/UX Accessibility Audit toàn app ([design-rule.md](./design-rule.md)) | **Library & Reader Domain**:<br>• `feature/courses` & `feature/documents` (Thư viện, CRUD môn, Upload PDF SAF, Polling)<br>• `feature/reader` (PDF Reader, Jump to Page, Quick Bar) | • **PDF Stream & Cleanup**: thêm `GET /api/v1/documents/{id}/file` (`app/api/documents.py`) cho PDF Reader; sửa `delete_course()` (`app/api/courses.py`) xóa sạch file PDF vật lý trên đĩa |
| **TV4** | Bộ DTO & Repository Interfaces cụm AI + Shared AI Components (`CourseDocumentPickerSheet`, `CitationChip`, `CitationBottomSheet`) + Compose UI Test (`androidTest`) & Demo LAN | **AI Interactive Domain**:<br>• `feature/tutor` (Sessions, RAG Chat, Citation Sheet, Feedback, Fallback)<br>• `feature/flashcards` (Hub, Tạo thẻ, Review lật 3D SM-2, Tổng kết) | • **RAG Core & LLM Reliability**: thêm ngưỡng lọc cosine `distance` (`app/services/rag/rag_service.py`), guard collection rỗng/nhỏ hơn `top_k` (`app/core/vector_store.py`), retry/backoff nhẹ `429`/timeout (`app/services/rag/llm_client.py`) |

> [!TIP]
> **Nguyên tắc phối hợp không bị nghẽn (No-blocker workflow)**:
> - **Ngày 1–2 Sprint 1**: **TV1** chốt cấu hình Gradle/Hilt/`core/network`/`core/common` và **TV2** chốt `core/designsystem` + khung **Nested NavGraph** trong `app/navigation/` (kèm màn hình placeholder), merge sớm vào `develop` để TV3 và TV4 code song song mà không đụng file chung.
> - **TV4** trong Sprint 1 chuẩn hóa bộ DTO khớp với `smart-study-backend/app/schemas/` và dựng Mock Repository + `@Preview`, giúp toàn nhóm dựng UI mượt mà kể cả khi chưa bật server.

---

## 3. Quy Tắc Mở Rộng Khi Phát Sinh Màn Hình Mới (Dynamic Screen Rule)

Ứng dụng thực tế không cố định ở 9 màn hình (mỗi cụm như `Auth`, `Quiz`, `Tutor`, `Flashcards` đã gồm nhiều màn con và có thể phát sinh thêm *Chi tiết môn học*, *Tìm kiếm*, *Quên/Đổi mật khẩu*, *Lịch sử làm bài*, *Thông báo*...). Nhóm áp dụng 3 quy tắc sau:

1. **Tự động tiếp nhận theo Feature Domain**:
   - Màn hình mới phát sinh thuộc domain nào thì **chủ sở hữu domain đó** (bảng Mục 2) tự động phụ trách đủ 3 lớp MVVM (`Screen` + `ViewModel` + `Repository`):
     - Tài khoản / Bảo mật / Quiz → **TV1**
     - Tổng quan / Thống kê / Nhắc nhở → **TV2**
     - Môn học / Tài liệu / Đọc PDF / Tìm kiếm học liệu → **TV3**
     - Chat AI / Flashcards / Công cụ AI → **TV4**
2. **Nested Navigation Graph theo từng Feature (`*NavGraph.kt`)**:
   - TV2 chỉ quản lý cấp đồ thị gốc (`AuthGraph`, `DashboardGraph`, `LibraryGraph`, `QuizGraph`, `TutorGraph`, `FlashcardsGraph`, `ProgressGraph`, `ProfileGraph`) trong `app/navigation/`.
   - Mỗi TV tự quản lý `sealed interface *Route` và `*NavGraph.kt` bên trong package `feature/<tên>/navigation/`. Khi thêm màn hình phụ mới, TV chỉ sửa nội bộ file của mình — **không sửa `SmartStudyNavHost.kt` chung**, triệt tiêu xung đột Git.
3. **Quỹ Buffer (~15–20% cuối mỗi Sprint)**:
   - Mỗi Sprint giữ khoảng 15–20% buffer ở cuối tuần thứ 2. Nếu phát sinh **feature hoàn toàn mới ngoài 4 domain trên**, Tech Lead/nhóm điều phối vào quỹ buffer và giao cho thành viên có backlog nhẹ hơn trong Sprint đó.

---

## 4. Chuẩn Kiến Trúc Frontend Android: MVVM + Unidirectional Data Flow (UDF)

Mọi tính năng trong `smartstudyandroid/` bắt buộc tuân thủ cấu trúc **MVVM 3 tầng** kết hợp **Hilt DI**:

1. **Model / Data Layer (`core/network`, `core/database`, `core/datastore`, `data/`)**:
   - `DTO` (`@Serializable`), `Retrofit Api` interface, `Room Entity/DAO`, `DataStore`.
   - `Repository` interface & implementation: nguồn dữ liệu duy nhất (Single Source of Truth), ánh xạ DTO ↔ Domain/UI model, chuẩn hóa lỗi mạng (`401`, `404`, `413`, `503`/timeout) thành `Result` / `Resource`.
2. **ViewModel Layer (`feature/<name>/*ViewModel.kt`, `@HiltViewModel`)**:
   - Giữ trạng thái màn hình bằng `MutableStateFlow<*UiState>` → expose `StateFlow<*UiState>` (mọi `*UiState` phải đánh dấu `@Immutable`).
   - Phát các sự kiện một lần (navigation, snackbar, toast) qua `Channel<*UiEvent>` → `receiveAsFlow()`.
   - Xử lý logic gọi Repository trên `viewModelScope`; **tuyệt đối không** tham chiếu `Context`, `Activity` hay Composable trong `ViewModel`.
3. **View Layer (`feature/<name>/*Screen.kt`, Jetpack Compose)**:
   - Tách rõ **`*Route` Composable** (inject `hiltViewModel()`, gọi `collectAsStateWithLifecycle()`, lắng nghe `UiEvent`) và **`*Screen` Stateless Composable** (chỉ nhận `uiState` + lambda callbacks `onAction`).
   - Nhờ tách `*Route` / `*Screen`, mọi màn hình (kể cả màn phát sinh mới) đều viết được `@Preview` (Light/Dark, `360dp`, `fontScale = 1.3f`) và Compose UI Test độc lập không cần backend.

---

## 5. Tổng Quan Lộ Trình 3 Sprint

| Sprint | Thời gian | Trọng tâm chính | Kết quả bàn giao (Milestone) |
| :--- | :--- | :--- | :--- |
| **Sprint 1** | Tuần 1–2 | Core MVVM, Design System, Nested NavGraph, Auth & Thư viện PDF | App chạy khung 5 tab Material 3, Đăng nhập/Đăng ký JWT, Tạo môn học, Upload PDF & polling trạng thái `READY`, sửa lỗi xóa file khi xóa môn |
| **Sprint 2** | Tuần 3–4 | RAG Tutor (Citation), PDF Reader, Quiz Engine, Home & Vá lõi RAG/Quiz/PDF | Hỏi đáp AI kèm Citation BottomSheet → nhảy sang đúng trang PDF Reader; Làm/Chấm/Review Quiz; Khung Dashboard; hoàn tất vá ngưỡng RAG, retry LLM, stream PDF & chặn Quiz rỗng |
| **Sprint 3** | Tuần 5–6 | Flashcards 3D, Progress Analytics, Profile, Cache & QA | Biểu đồ 7 ngày & Streak nối dữ liệu thật (`ProgressService`), Flashcards lật 3D (SM-2), Profile/Dark Mode, Room cache, Pre-Delivery Audit, Unit/UI Test & Demo LAN |

---

## 6. Quy Ước Kỹ Thuật & Git Workflow

### 6.1. Nhánh Git (Branching)
- `main`: nhánh ổn định cho demo cuối mỗi Sprint.
- `develop`: nhánh tích hợp chung.
- Feature branch theo định dạng: `feat/s<sprint>-<tv>-<ten-ngan>`
  - Ví dụ: `feat/s1-tv1-core-auth`, `feat/s1-tv2-designsystem-nav`, `feat/s1-tv3-library-room`, `feat/s2-tv4-tutor-mvvm`.
- Mọi Pull Request vào `develop` cần tối thiểu **1 thành viên khác review** (ưu tiên review chéo cặp `TV1 ↔ TV4`, `TV2 ↔ TV3`) và phải đạt checklist tại [design-rule.md](./design-rule.md).

### 6.2. Ràng Buộc Bắt Buộc
1. **Bảo mật API Key**: Không lưu API key LLM trong `smartstudyandroid/`. Mọi gọi LLM đi qua `smart-study-backend/`.
2. **Kết nối mạng Android**: Không hardcode `localhost`. Dùng `BuildConfig.BASE_URL` (mặc định `http://10.0.2.2:8000/api/v1/` cho Emulator, cấu hình IP LAN trong `local.properties` cho máy thật).
3. **Tuân thủ Design Tokens**: Mọi màn hình `feature/` dùng 100% `SmartStudyTheme` từ `core/designsystem`, không hardcode hex/dp rải rác.
4. **MVVM & UDF nghiêm ngặt**: Không gọi API trực tiếp từ Composable; không truyền `NavController` vào `ViewModel`; mọi danh sách `LazyColumn`/`LazyRow` phải có `key` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
5. **Fallback AI**: Khi backend trả `fallback = true` hoặc lỗi `503`/timeout, Android phải hiển thị trạng thái fallback/lỗi rõ ràng kèm nút thử lại, không crash app.
6. **Kiểm thử Backend sau khi vá lõi**: Mọi chỉnh sửa trong `smart-study-backend/` phải chạy pass `pytest` (`tests/test_api_and_rag.py`) trước khi merge.

## 7. Lập kế hoạch và theo dõi thực tế

Trước mỗi sprint, nhóm kiểm tra API và dữ liệu backend thực tế, chia backlog thành đầu việc có người phụ trách, phụ thuộc, tiêu chí nghiệm thu và ước lượng; đối chiếu với thời gian thực có của từng thành viên. Giữ 15–20% năng lực làm buffer, ưu tiên luồng MVP và báo sớm khi vượt năng lực. Kiểm thử và review xuyên suốt mỗi sprint; mục chưa đạt được ghi nhận, phân công và đưa vào kế hoạch tiếp theo.

Quy tắc làm việc chung: [Coding convention](./coding_convention.md).
