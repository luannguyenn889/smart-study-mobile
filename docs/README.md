# Smart Study – AI Learning Assistant (Tài Liệu Kế Hoạch 3 Sprint)

Tài liệu này mô tả lộ trình phát triển **Smart Study** trong **3 Sprint (6 tuần)** và phân công công việc chi tiết cho **nhóm 4 thành viên**, tập trung toàn lực vào **Frontend Android (Jetpack Compose + Material 3 + MVVM)** trên nền Backend FastAPI đã có sẵn (`smart-study-backend/`).

## 1. Danh Mục Tài Liệu
- [Đặc Tả Yêu Cầu Phần Mềm – SRS (`SRS.md`)](./SRS.md)
- [Design Rules & UI/UX Guidelines (`design-rule.md`)](./design-rule.md)
- [Thiết Kế Giao Diện 9 Màn Hình (UI/UX)](./ui-design.md)
- [Phân Tích & Thiết Kế Cơ Sở Dữ Liệu (PostgreSQL + ChromaDB)](./database-design.md)
- [PostgreSQL Schema DDL (`schema.sql`)](./schema.sql)
- [Sprint 1 – Foundation, Design System, Auth & Library](./sprint-1.md) (Tuần 1–2)
- [Sprint 2 – RAG Tutor, PDF Reader, Quiz Engine & Home](./sprint-2.md) (Tuần 3–4)
- [Sprint 3 – Flashcards, Progress Analytics, Cache & QA](./sprint-3.md) (Tuần 5–6)

---

## 2. Cơ Cấu Nhóm 4 Thành Viên (100% Frontend Jetpack Compose + MVVM)

Backend (`smart-study-backend/`) đã hoàn thiện sẵn 7 nhóm API (`auth`, `courses`, `documents`, `chat`, `quizzes`, `flashcards`, `progress`), vì vậy cả 4 thành viên đều tập trung phát triển ứng dụng Android (`smartstudyandroid/`) theo mô hình **MVVM + Vertical Feature Ownership**:

| Thành viên | Trụ cột Core / Hạ tầng Android | Các màn hình sở hữu (9 màn hình) | Phạm vi sở hữu (Ownership) |
| :--- | :--- | :--- | :--- |
| **TV1** | **Android Core Infra & Auth/Quiz Lead** | **01. Onboarding & Auth**<br>**06. Luyện tập (Quiz)**<br>**09. Cá nhân & Settings** | Gradle/Hilt, `core/network` (Retrofit, `AuthInterceptor`, `TokenAuthenticator`), `core/datastore`, `core/common` (`UiState`/`UiEvent`), `feature/auth`, `feature/quiz`, `feature/profile` |
| **TV2** | **Design System, Navigation & Analytics Lead** | **02. Trang chủ (Dashboard)**<br>**08. Tiến độ học tập (Progress)** | `core/designsystem` (`SmartStudyTheme`, Tokens, Shared Components, Shimmer), `app/navigation` (Bottom Bar 5 tab, Typed `Route`), `feature/dashboard`, `feature/progress` (biểu đồ `Canvas`) |
| **TV3** | **Library, Room Cache & PDF Reader Lead** | **03. Thư viện (Courses & PDF)**<br>**05. Xem tài liệu (PDF Reader)** | `core/database` (Room offline cache), `feature/courses`, `feature/documents`, `feature/reader` (+ bổ sung nhẹ endpoint stream PDF ở backend nếu cần), UI/UX Accessibility Audit toàn app |
| **TV4** | **AI Features, Shared AI UI & Compose QA Lead** | **04. AI Gia sư (RAG Tutor)**<br>**07. Flashcards (SM-2)** | Bộ DTO/Repository Interfaces cho cụm AI, Shared AI Components (`CourseDocumentPickerSheet`, `CitationChip`, `CitationBottomSheet`), `feature/tutor`, `feature/flashcards`, Compose UI Test (`androidTest`) & Demo LAN |

> [!TIP]
> **Nguyên tắc phối hợp không bị nghẽn (No-blocker workflow)**:
> - **Ngày 1–2 Sprint 1**: **TV1** chốt cấu hình Gradle/Hilt/`core/network`/`core/common` và **TV2** chốt `core/designsystem` + `app/navigation` (kèm màn hình placeholder), merge sớm vào `develop` để TV3 và TV4 code song song mà không đụng file chung.
> - **TV4** trong Sprint 1 chuẩn hóa bộ DTO khớp với `smart-study-backend/app/schemas/` và dựng Mock Repository + `@Preview`, giúp toàn nhóm dựng UI mượt mà kể cả khi chưa bật server.

---

## 3. Chuẩn Kiến Trúc Frontend Android: MVVM + Unidirectional Data Flow (UDF)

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
   - Nhờ tách `*Route` / `*Screen`, mọi màn hình đều viết được `@Preview` (Light/Dark, `360dp`, `fontScale = 1.3f`) và Compose UI Test độc lập không cần backend.

---

## 4. Tổng Quan Lộ Trình 3 Sprint

| Sprint | Thời gian | Trọng tâm chính | Kết quả bàn giao (Milestone) |
| :--- | :--- | :--- | :--- |
| **Sprint 1** | Tuần 1–2 | Core MVVM, Design System, Auth & Thư viện PDF | App chạy khung 5 tab Material 3, Đăng nhập/Đăng ký JWT, Tạo môn học, Upload PDF & polling trạng thái `READY` |
| **Sprint 2** | Tuần 3–4 | RAG Tutor (Citation), PDF Reader, Quiz & Home | Hỏi đáp AI kèm Citation BottomSheet → nhảy sang đúng trang PDF Reader; Làm/Chấm/Review Quiz; Khung Dashboard |
| **Sprint 3** | Tuần 5–6 | Flashcards 3D, Progress Analytics, Cache & QA | Dashboard & Biểu đồ Progress nối dữ liệu thật, Flashcards lật 3D (SM-2), Profile/Dark Mode, Room cache, Unit/UI Test & Demo LAN |

---

## 5. Quy Ước Kỹ Thuật & Git Workflow

### 5.1. Nhánh Git (Branching)
- `main`: nhánh ổn định cho demo cuối mỗi Sprint.
- `develop`: nhánh tích hợp chung.
- Feature branch theo định dạng: `feat/s<sprint>-<tv>-<ten-ngan>`
  - Ví dụ: `feat/s1-tv1-core-auth`, `feat/s1-tv2-designsystem-nav`, `feat/s1-tv3-library-room`, `feat/s2-tv4-tutor-mvvm`.
- Mọi Pull Request vào `develop` cần tối thiểu **1 thành viên khác review** (ưu tiên review chéo cặp `TV1 ↔ TV4`, `TV2 ↔ TV3`) và phải đạt checklist tại [design-rule.md](./design-rule.md).

### 5.2. Ràng Buộc Bắt Buộc
1. **Bảo mật API Key**: Không lưu API key LLM trong `smartstudyandroid/`. Mọi gọi LLM đi qua `smart-study-backend/`.
2. **Kết nối mạng Android**: Không hardcode `localhost`. Dùng `BuildConfig.BASE_URL` (mặc định `http://10.0.2.2:8000/api/v1/` cho Emulator, cấu hình IP LAN trong `local.properties` cho máy thật).
3. **Tuân thủ Design Tokens**: Mọi màn hình `feature/` dùng 100% `SmartStudyTheme` từ `core/designsystem`, không hardcode hex/dp rải rác.
4. **MVVM & UDF nghiêm ngặt**: Không gọi API trực tiếp từ Composable; không truyền `NavController` vào `ViewModel`; mọi danh sách `LazyColumn`/`LazyRow` phải có `key` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
5. **Fallback AI**: Khi backend trả `fallback = true` hoặc lỗi `503`/timeout, Android phải hiển thị trạng thái fallback/lỗi rõ ràng kèm nút thử lại, không crash app.
