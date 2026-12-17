# Sprint 1 (Tuần 1–2): Core MVVM, Design System, Auth & Thư viện PDF

## 1. Mục Tiêu Sprint
Xây dựng nền tảng **Android Jetpack Compose + MVVM + Hilt** và cấu trúc **Nested NavGraph** để 4 thành viên làm việc song song không xung đột, thiết lập `SmartStudyTheme` (Material 3) + Bottom Navigation 5 tab, và hoàn thiện luồng end-to-end đầu tiên với Backend:
**Onboarding → Đăng ký / Đăng nhập (JWT + Refresh Token) → Quản lý môn học (CRUD) → Upload PDF (SAF) → Polling trạng thái `READY`**.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM (4 Thành Viên)

### TV1 – Core Infra (`network` / `datastore` / `common`) & Account Domain (`feature/auth`)
- [ ] **Nâng cấp Gradle & Dependency Injection (`smartstudyandroid/`)**:
  - Cập nhật `gradle/libs.versions.toml` và `app/build.gradle.kts`: Hilt (KSP), Navigation Compose (type-safe), Retrofit + OkHttp + Kotlinx Serialization, DataStore Preferences, Room, Lifecycle Runtime Compose (`collectAsStateWithLifecycle`), Material Icons Extended, Coroutines/Flow.
  - Cấu hình `BuildConfig.BASE_URL` đọc từ `local.properties` (fallback `http://10.0.2.2:8000/api/v1/`).
- [ ] **Data & Network Core (`core/network`, `core/datastore`, `core/common`)**:
  - `TokenDataStore`: lưu `access_token`, `refresh_token`, theme preference.
  - `AuthInterceptor` (gắn Bearer token) & `TokenAuthenticator` (tự động gọi `POST /api/v1/auth/refresh`, đá về Login khi refresh thất bại).
  - `UiState<T>` / `AppError` / `Channel` one-shot event pattern làm chuẩn MVVM cho cả nhóm.
- [ ] **Cụm màn 01 – Onboarding & Auth (`feature/auth` theo MVVM)**:
  - **Data**: `AuthApi`, `AuthDtos`, `AuthRepository`.
  - **ViewModel**: `AuthViewModel` (`AuthUiState` `@Immutable`, `AuthUiEvent` qua `Channel`, inline validation email/password ≥ 6 ký tự).
  - **View & Nav**: `AuthNavGraph.kt` + `OnboardingRoute/Screen` (2–3 slide + nút *Bỏ qua*), `LoginRoute/Screen`, `RegisterRoute/Screen` (áp dụng `imePadding()`).

### TV2 – Design System (`core/designsystem`) & Nested Navigation Shell (`app/navigation`)
- [ ] **Design System theo [design-rule.md](./design-rule.md) (`core/designsystem/`)**:
  - Định nghĩa `SmartStudyTheme` (Light Mode & Dark Mode color tokens), Typography (`Plus Jakarta Sans`/`Inter`, `JetBrains Mono`), Spacing/Shapes tokens.
  - Xây dựng các stateless component tái sử dụng: `SmartStudyTopBar`, `SmartStudyCard`, `PrimaryButton`, `StatusBadge` (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`), `LoadingSkeleton` (shimmer), `EmptyStateView`, `ErrorRetryView`.
- [ ] **Khung Nested Navigation tổng (`app/navigation/`)**:
  - Định nghĩa top-level `sealed interface RootGraph` (type-safe Navigation Compose) chia theo 4 Feature Domain (`AuthGraph`, `DashboardGraph`, `LibraryGraph`, `QuizGraph`, `TutorGraph`, `FlashcardsGraph`, `ProgressGraph`, `ProfileGraph`).
  - Xây dựng `SmartStudyNavHost` & **Bottom Navigation Bar 5 tab**: `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân` (touch target `≥ 48dp`, `navigationBarsPadding`).
  - Tạo sẵn các graph placeholder để mỗi TV tự mở rộng màn hình con trong `*NavGraph.kt` nội bộ mà không sửa đè `SmartStudyNavHost`.

### TV3 – Room Cache (`core/database`), Library Domain (`feature/courses`, `feature/documents`) & Backend Cleanup
- [ ] **Room Database Core (`core/database/`)**:
  - Thiết kế `SmartStudyDatabase`, `CourseEntity`, `DocumentEntity`, `CourseDao`, `DocumentDao` phục vụ cache danh sách môn học và tài liệu.
- [ ] **Cụm màn 03 – Thư viện của tôi (`feature/courses` & `feature/documents` theo MVVM)**:
  - **Data**: `CourseApi`, `DocumentApi`, DTOs, `CourseRepository`, `DocumentRepository` (kết hợp Room cache + API, hỗ trợ upload multipart PDF và polling `GET /api/v1/documents/{id}/status`).
  - **ViewModel**: `LibraryViewModel` (`LibraryUiState` `@Immutable`, từ khóa tìm kiếm, chip lọc, trạng thái upload/polling, `Channel` snackbar/event).
  - **View & Nav**: `LibraryNavGraph.kt` + `LibraryRoute/Screen` (thanh tìm kiếm, chip lọc, danh sách Môn học với `key = { it.id }`, Tài liệu gần đây kèm `StatusBadge`, Dialog tạo/sửa/xóa môn có `color_hex`, chọn PDF qua SAF `OpenDocument`, `AlertDialog` xác nhận xóa tài liệu; sẵn sàng mở rộng màn *Chi tiết môn học* nếu cần).
- [ ] **Vá lỗi Backend Storage khi xóa môn (`smart-study-backend/`)**:
  - Sửa `delete_course()` trong [courses.py](file:///D:/smart-study-mobile/smart-study-backend/app/api/courses.py) để xóa đồng thời các **file PDF vật lý trên đĩa** (`storage_path`) của toàn bộ document thuộc môn bị xóa (hiện mới xóa ChromaDB và DB cascade, còn sót file vật lý).

### TV4 – AI Data Contracts, Shared AI Components & Prototype UI
- [ ] **Chuẩn hóa Data Layer dùng chung cho cụm AI (`data/` & `core/network/`)**:
  - Đối chiếu `smart-study-backend/app/schemas/` để khai báo đầy đủ DTOs và Repository Interfaces cho `Chat` (`POST /chat`, `sessions`, `messages`, `feedback`), `Quiz` (`generate`, `list`, `get`, `submit`), `Flashcard` (`generate`, `review`), `Progress` (`summary`).
  - Tạo **Fake/Mock Repositories** cho các module Sprint 2–3 để toàn nhóm test UI không phụ thuộc server.
- [ ] **Shared AI Compose Components (`core/designsystem/` hoặc `core/ui/`)**:
  - `CourseDocumentPickerSheet`: BottomSheet chọn môn học hoặc nhiều tài liệu đã `READY` (dùng chung cho Tutor, Quiz, Flashcards).
  - `CitationChip` & `CitationBottomSheet`: chip nguồn (`Tên file • Tr. X`) và ModalBottomSheet hiển thị `excerpt` + nút chuyển sang PDF Reader.
- [ ] **Prototype & `@Preview` Audit Sprint 1**:
  - Dựng sẵn khung `@Preview` (Light/Dark, `360dp`) kiểm chứng bộ component của TV2 và viết Unit Test mẫu cho MVVM `ViewModel` + `Repository` để cả nhóm tham chiếu.

---

## 3. API Backend Sử Dụng Trong Sprint 1
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | TV1 (`feature/auth`) |
| `POST` | `/api/v1/auth/login` | TV1 (`feature/auth`) |
| `POST` | `/api/v1/auth/refresh` | TV1 (`TokenAuthenticator`) |
| `GET / POST` | `/api/v1/courses` | TV3 (`feature/courses`) |
| `GET / PATCH / DELETE` | `/api/v1/courses/{id}` | TV3 (`feature/courses` + vá xóa file vật lý) |
| `POST` | `/api/v1/documents/upload` | TV3 (`feature/documents`) |
| `GET` | `/api/v1/documents` | TV3 (`feature/documents`) |
| `GET` | `/api/v1/documents/{id}/status` | TV3 (`feature/documents`) |
| `DELETE` | `/api/v1/documents/{id}` | TV3 (`feature/documents`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Sprint 1)
- [ ] Cấu trúc `smartstudyandroid/` chia rõ `core/`, `app/navigation` (Nested NavGraph) và `feature/`, tuân thủ chặt mô hình **MVVM** (`Route` ↔ `Screen` ↔ `ViewModel` ↔ `Repository`).
- [ ] `SmartStudyTheme` (Light/Dark), Bottom Bar 5 tab và bộ Shared Components hoạt động đồng bộ, không hardcode màu/dp trong `feature/`.
- [ ] App Android build thành công, chạy qua `BuildConfig.BASE_URL` kết nối `smart-study-backend/`, đăng nhập/refresh token mượt, tạo/sửa/xóa môn, upload PDF qua SAF và thấy trạng thái tự chuyển sang `READY`.
- [ ] Xóa tài liệu hoặc xóa môn học xóa sạch dữ liệu trên DB, ChromaDB và file PDF vật lý trên đĩa (`pytest` pass 100%).
- [ ] Quỹ buffer cuối Sprint (~15–20%) dùng để rà soát PR chéo và bổ sung màn phụ phát sinh (nếu có) trong domain.

## 5. Kiểm thử và nghiệm thu bổ sung
- [ ] Kiểm thử email trùng, đăng nhập sai, refresh thành công và thất bại; kiểm tra cách ly dữ liệu giữa hai tài khoản.
- [ ] Kiểm thử PDF sai định dạng, quá 20 MB, ingest thất bại và xóa môn/tài liệu; ghi môi trường và kết quả.
- [ ] Kiểm tra bốn trạng thái UI; viết test và review ngay trong sprint. Đối chiếu API thực tế, ghi nhận và phân công xử lý endpoint còn thiếu.
