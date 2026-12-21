# Sprint 1 (Tuần 1–2): Core MVVM, Design System, Auth & Thư viện PDF

## 1. Mục Tiêu Sprint
Xây dựng nền tảng **Flutter (Dart + Material 3 + MVVM)** và cấu trúc **Nested Feature Routing** để 4 thành viên làm việc song song không xung đột, thiết lập `SmartStudyTheme` (Material 3) + `NavigationBar` 5 tab, và hoàn thiện luồng end-to-end đầu tiên với Backend:
**Onboarding → Đăng ký / Đăng nhập (JWT + Refresh Token) → Quản lý môn học (CRUD) → Upload PDF (`file_picker`) → Polling trạng thái `READY`**.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM (4 Thành Viên)

### TV1 – Core Infra (`network` / `storage` / `common`) & Account Domain (`lib/features/auth`)
- [ ] **Cấu hình `pubspec.yaml` & hạ tầng dự án (`smart-study-flutter/`)**:
  - Chốt bộ package dùng chung của nhóm trong `pubspec.yaml` (commit `pubspec.lock`): State Management thống nhất (ví dụ Riverpod / BLoC / Provider), Router (ví dụ `go_router` hoặc `Navigator` có cấu trúc), HTTP Client (ví dụ `dio`), Secure Storage / Preferences (`flutter_secure_storage`, `shared_preferences`), `file_picker`, Local Offline Cache (SQLite / Drift / Hive).
  - Cấu hình `BASE_URL` qua `--dart-define=BASE_URL=...` (mặc định `http://10.0.2.2:8000/api/v1` cho Android Emulator, `http://localhost:8000/api/v1` cho iOS Simulator/Web, IP LAN cho máy thật).
  - Cấu hình quyền mạng khi kết nối HTTP local trong phát triển: Android `INTERNET` & `usesCleartextTraffic` (bản debug/dev), iOS App Transport Security (bản dev).
- [ ] **Data & Network Core (`lib/core/network`, `lib/core/storage`, `lib/core/common`)**:
  - `TokenStorage`: lưu `access_token`, `refresh_token`, và lựa chọn theme (`ThemeMode`).
  - Auth & Refresh Token Interceptor (gắn `Bearer` token; tự động gọi `POST /api/v1/auth/refresh`, điều hướng về Login khi refresh thất bại).
  - Kiểu trạng thái/lỗi chuẩn (`Result` / `AppError`) và pattern sự kiện một lần (one-shot events) dùng chung cho cả nhóm.
- [ ] **Cụm màn 01 – Onboarding & Auth (`lib/features/auth` theo MVVM)**:
  - **Data**: `AuthApi`, `AuthModels`, `AuthRepository`.
  - **ViewModel**: `AuthViewModel` / Controller (state bất biến, sự kiện một lần, inline validation email/password ≥ 6 ký tự).
  - **View & Nav**: `auth_routes.dart` + `OnboardingScreen` (2–3 slide + nút *Bỏ qua*), `LoginScreen`, `RegisterScreen` (hỗ trợ `AutofillGroup` và tránh bàn phím che ô nhập).

### TV2 – Design System (`lib/core/designsystem`) & Nested Navigation Shell (`lib/app/navigation`)
- [ ] **Design System theo [design-rule.md](./design-rule.md) (`lib/core/designsystem/`)**:
  - Định nghĩa `SmartStudyTheme` (Light Mode & Dark Mode `ThemeData` / `ColorScheme` / `ThemeExtension`), Typography (`Plus Jakarta Sans`/`Inter`, `JetBrains Mono`), Spacing/Radius tokens.
  - Xây dựng các stateless widget tái sử dụng: `SmartStudyTopBar`, `SmartStudyCard`, `PrimaryButton`, `StatusBadge` (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`), `LoadingSkeleton` (shimmer), `EmptyStateView`, `ErrorRetryView`.
- [ ] **Khung Nested Feature Routing tổng (`lib/app/navigation/`)**:
  - Định nghĩa cấu trúc route gốc chia theo 4 Feature Domain (`auth`, `dashboard`, `library`, `quiz`, `tutor`, `flashcards`, `progress`, `profile`).
  - Xây dựng shell điều hướng & **Bottom `NavigationBar` 5 tab**: `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân` (touch target `≥ 48`, tôn trọng `SafeArea`).
  - Tạo sẵn các route placeholder để mỗi TV tự mở rộng màn hình con trong `lib/features/<tên>/navigation/` nội bộ mà không sửa đè router gốc.

### TV3 – Local Offline Cache (`lib/core/database`), Library Domain (`lib/features/courses`, `lib/features/documents`) & Backend Cleanup
- [ ] **Local Offline Cache Core (`lib/core/database/`)**:
  - Thiết kế schema cache cục bộ (`courses`, `documents` và bảng bổ sung ở Sprint 2–3) phục vụ hiển thị tức thì danh sách môn học và tài liệu.
- [ ] **Cụm màn 03 – Thư viện của tôi (`lib/features/courses` & `lib/features/documents` theo MVVM)**:
  - **Data**: `CourseApi`, `DocumentApi`, DTO/Models, `CourseRepository`, `DocumentRepository` (kết hợp cache cục bộ + API, hỗ trợ upload multipart PDF và polling `GET /api/v1/documents/{id}/status`).
  - **ViewModel**: `LibraryViewModel` / Controller (state bất biến: từ khóa tìm kiếm, chip lọc, trạng thái upload/polling, sự kiện `SnackBar`/error một lần).
  - **View & Nav**: `library_routes.dart` + `LibraryScreen` (thanh tìm kiếm, chip lọc, danh sách Môn học dùng `ValueKey(item.id)`, Tài liệu gần đây kèm `StatusBadge`, Dialog tạo/sửa/xóa môn có `color_hex`, chọn PDF qua `file_picker`, `AlertDialog` xác nhận xóa tài liệu; sẵn sàng mở rộng màn *Chi tiết môn học* nếu cần).
- [ ] **Vá lỗi Backend Storage khi xóa môn (`smart-study-backend/`)**:
  - Sửa `delete_course()` trong [courses.py](file:///D:/smart-study-mobile/smart-study-backend/app/api/courses.py) để xóa đồng thời các **file PDF vật lý trên đĩa** (`storage_path`) của toàn bộ document thuộc môn bị xóa (hiện mới xóa ChromaDB và DB cascade, còn sót file vật lý).

### TV4 – AI Data Contracts, Shared AI Widgets & Prototype UI
- [ ] **Chuẩn hóa Data Layer dùng chung cho cụm AI (`lib/core/network/` & `lib/features/*/data/`)**:
  - Đối chiếu `smart-study-backend/app/schemas/` để khai báo đầy đủ DTO/Models và Repository Interfaces cho `Chat` (`POST /chat`, `sessions`, `messages`, `feedback`), `Quiz` (`generate`, `list`, `get`, `submit`), `Flashcard` (`generate`, `review`), `Progress` (`summary`).
  - Tạo **Fake/Mock Repositories** cho các module Sprint 2–3 để toàn nhóm dựng và test UI không phụ thuộc server.
- [ ] **Shared AI Widgets (`lib/core/designsystem/` hoặc `lib/core/widgets/`)**:
  - `CourseDocumentPickerSheet`: BottomSheet chọn môn học hoặc nhiều tài liệu đã `READY` (dùng chung cho Tutor, Quiz, Flashcards).
  - `CitationChip` & `CitationBottomSheet`: chip nguồn (`Tên file • Tr. X`) và `showModalBottomSheet` hiển thị `excerpt` + nút chuyển sang PDF Reader.
- [ ] **Prototype & Widget Test mẫu Sprint 1**:
  - Dựng bộ Widget Test mẫu (`test/`) kiểm chứng các component của TV2 ở cả Light/Dark Mode, `360` width và Unit Test mẫu cho MVVM `ViewModel` + `Repository` để cả nhóm tham chiếu.

---

## 3. API Backend Sử Dụng Trong Sprint 1
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | TV1 (`features/auth`) |
| `POST` | `/api/v1/auth/login` | TV1 (`features/auth`) |
| `POST` | `/api/v1/auth/refresh` | TV1 (Refresh Token Interceptor) |
| `GET / POST` | `/api/v1/courses` | TV3 (`features/courses`) |
| `GET / PATCH / DELETE` | `/api/v1/courses/{id}` | TV3 (`features/courses` + vá xóa file vật lý) |
| `POST` | `/api/v1/documents/upload` | TV3 (`features/documents`) |
| `GET` | `/api/v1/documents` | TV3 (`features/documents`) |
| `GET` | `/api/v1/documents/{id}/status` | TV3 (`features/documents`) |
| `DELETE` | `/api/v1/documents/{id}` | TV3 (`features/documents`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Sprint 1)
- [ ] Cấu trúc `smart-study-flutter/` chia rõ `lib/core/`, `lib/app/navigation/` (Nested Feature Routing) và `lib/features/`, tuân thủ chặt mô hình **MVVM** (Screen kết nối state ↔ Widget stateless ↔ ViewModel/Controller ↔ Repository).
- [ ] `SmartStudyTheme` (Light/Dark), `NavigationBar` 5 tab và bộ Shared Widgets hoạt động đồng bộ, không hardcode màu/kích thước trong `lib/features/`.
- [ ] App Flutter chạy ổn định với `flutter analyze` & `flutter test` pass, kết nối `smart-study-backend/` qua `--dart-define=BASE_URL=...`, đăng nhập/refresh token mượt, tạo/sửa/xóa môn, upload PDF qua `file_picker` và thấy trạng thái tự chuyển sang `READY`.
- [ ] Xóa tài liệu hoặc xóa môn học xóa sạch dữ liệu trên DB, ChromaDB và file PDF vật lý trên đĩa (`pytest` pass 100%).
- [ ] Quỹ buffer cuối Sprint (~15–20%) dùng để rà soát PR chéo và bổ sung màn phụ phát sinh (nếu có) trong domain.

## 5. Kiểm thử và nghiệm thu bổ sung
- [ ] Kiểm thử email trùng, đăng nhập sai, refresh thành công và thất bại; kiểm tra cách ly dữ liệu giữa hai tài khoản.
- [ ] Kiểm thử PDF sai định dạng, quá 20 MB, ingest thất bại và xóa môn/tài liệu; ghi môi trường và kết quả.
- [ ] Kiểm tra bốn trạng thái UI; viết test và review ngay trong sprint. Đối chiếu API thực tế, ghi nhận và phân công xử lý endpoint còn thiếu.
