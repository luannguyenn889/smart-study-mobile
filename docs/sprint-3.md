# Sprint 3 (Tuần 5–6): Flashcards, Progress Analytics, Profile, Cache & QA

## 1. Mục Tiêu Sprint
Hoàn thiện toàn bộ **9 màn hình** theo thiết kế, khép kín vòng học tập cá nhân trên Jetpack Compose + MVVM và kiểm thử bàn giao:
1. **Flashcards (Màn 07)**: Sinh thẻ từ tài liệu và ôn tập với thẻ lật 3D theo 4 mức `Chưa nhớ / Khó / Gần nhớ / Rất dễ` (`again / hard / good / easy`).
2. **Tiến độ học tập (Màn 08) & Home Dashboard**: Nối dữ liệu thật từ `/progress/summary`, biểu đồ thời gian học 7 ngày (`T2–CN`) và mục **Kiến thức cần cải thiện** nhảy nhanh sang ôn tập.
3. **Cá nhân & Cài đặt (Màn 09)**: Thông tin người dùng, chuyển đổi Light/Dark Mode, Đăng xuất sạch sẽ.
4. **Offline Cache, UI/UX Audit & Kiểm thử**: Room cache mượt, kiểm duyệt 100% checklist tại [design-rule.md](./design-rule.md), Unit Test ViewModel + Compose UI Test + demo trên điện thoại thật qua IP LAN.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM (4 Thành Viên)

### TV1 – Màn 09 (`feature/profile`), Network Hardening & Unit Tests (`Auth` / `Quiz`)
- [ ] **Màn 09 – Cá nhân & Cài đặt (`feature/profile` theo MVVM)**:
  - **Data**: nối `GET /api/v1/auth/me` + `ThemePreference` trong `core/datastore`.
  - **ViewModel**: `ProfileViewModel` (`ProfileUiState`, `ProfileUiEvent` chuyển Dark/Light mode realtime, xử lý Đăng xuất xóa DataStore token + xóa Room cache + điều hướng sạch về Login).
  - **View**: `ProfileRoute` / `ProfileScreen` (avatar/tên/email, thẻ thống kê tổng giờ học / tài liệu / streak, mục cài đặt Mục tiêu học tập, Nhắc nhở, Giao diện Light/Dark, Ngôn ngữ, nút Đăng xuất có xác nhận).
- [ ] **Ổn định mạng & Session toàn app**:
  - Rà soát timeout dài cho request AI (`/chat`, `/quizzes/generate`, `/flashcards/generate`), xử lý mất mạng và hết hạn `refresh_token` ở mọi màn hình.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `AuthViewModel`, `QuizPlayViewModel`, `ProfileViewModel`, và `TokenAuthenticator` (MockWebServer).

### TV2 – Màn 08 (`feature/progress`), Nối Dữ Liệu Dashboard & Unit Tests
- [ ] **Màn 08 – Tiến độ học tập (`feature/progress` theo MVVM)**:
  - **Data**: `ProgressApi`, `ProgressRepositoryImpl` (`GET /api/v1/progress/summary`).
  - **ViewModel**: `ProgressViewModel` (`ProgressUiState` `@Immutable`, `ProgressUiEvent` nhảy sang ôn tập chủ đề yếu).
  - **View**: `ProgressRoute` / `ProgressScreen`:
    - Thẻ chỉ số (Chuỗi ngày học, Điểm TB Quiz, Số bài đã làm).
    - **Biểu đồ cột thời gian học 7 ngày (`T2–CN`)** vẽ bằng Compose `Canvas` dùng token màu của `SmartStudyTheme`.
    - Mục **Kiến thức cần cải thiện** (Top chủ đề yếu) kèm nút **Ôn tập** điều hướng thẳng sang Quiz/Tutor đúng môn và chủ đề đó.
- [ ] **Hoàn thiện dữ liệu thật cho Màn 02 (Home Dashboard)**:
  - Nối `GET /api/v1/progress/summary` và `GET /api/v1/flashcards/review` lên `DashboardViewModel` để hiển thị tiến độ tuần và số thẻ đến hạn hôm nay chính xác.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `DashboardViewModel`, `ProgressViewModel`.

### TV3 – Offline Cache Hoàn Chỉnh, UI/UX Pre-Delivery Audit & Unit Tests
- [ ] **Hoàn thiện Room Offline Cache (`core/database/` & `data/`)**:
  - Đảm bảo `Courses`, `Documents`, `ChatSessions`, `ProgressSummary` hiển thị cache tức thì khi mở app và đồng bộ lại khi có mạng (pull-to-refresh).
- [ ] **Pre-Delivery UI/UX & Accessibility Audit toàn app (9 màn hình)**:
  - Kiểm duyệt toàn bộ checklist tại [design-rule.md](./design-rule.md#L126-L134):
    - Không còn mã màu hex/`dp` hardcode rải rác trong `feature/` (100% dùng `SmartStudyTheme`).
    - Không dùng emoji làm icon hệ thống (dùng Vector Icons đồng nhất).
    - Tất cả touch target `≥ 48×48dp`, khoảng cách giữa 2 nút liền kề `≥ 8dp`.
    - Đã test trên màn hình nhỏ (`360dp` width), chữ phóng to (`fontScale = 1.3f`), cả **Light Mode** và **Dark Mode**, Safe Area (`statusBars`, `navigationBars`, `imePadding`, `bottom = 88.dp`).
    - Mọi `LazyColumn`/`LazyRow` có `key = { it.id }` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `LibraryViewModel` (`Courses`/`Documents`) và `PdfReaderViewModel`.

### TV4 – Màn 07 (`feature/flashcards`), Compose UI Tests & LAN E2E Demo
- [ ] **Màn 07 – Flashcards & Spaced Repetition (`feature/flashcards` theo MVVM)**:
  - **Data**: `FlashcardApi`, `FlashcardRepositoryImpl` (`POST /flashcards/generate`, `GET /flashcards/review`, `POST /flashcards/{id}/review`).
  - **ViewModel**: `FlashcardsViewModel` (`FlashcardsUiState`: danh sách thẻ đến hạn, `isFlipped`, thẻ hiện tại, bộ đếm tiến độ phiên ôn tập, tổng kết phiên).
  - **View**:
    - `FlashcardHubRoute` / `FlashcardHubScreen`: chọn môn/tài liệu sinh thẻ mới, hiển thị số thẻ cần ôn hôm nay.
    - `FlashcardReviewRoute` / `FlashcardReviewScreen`: thẻ lật 3D (`animateFloatAsState` `300ms` kết hợp `graphicsLayer { rotationY }`), mặt trước (`front`), mặt sau (`back` + badge nguồn trang bấm sang PDF Reader). **Chỉ mở khóa/làm nổi bật 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` sau khi đã lật thẻ**.
    - Màn hình Hoàn thành phiên ôn tập.
- [ ] **Compose UI Tests (`app/src/androidTest/`)**:
  - Dùng `createComposeRule` kiểm thử UI cho các luồng chính: Login validation, Quiz chọn đáp án & submit, Chat hiển thị Citation BottomSheet, Flashcard lật thẻ mở khóa 4 nút đánh giá.
- [ ] **Kiểm thử E2E máy thật & Demo**:
  - Test toàn bộ 9 màn hình trên **điện thoại Android thật** kết nối `smart-study-backend/` qua **IP LAN** (`local.properties`).
  - Chuẩn bị kịch bản demo 5–7 phút (sử dụng giáo trình mẫu `Giao_trinh_Java_OOP_PTIT.pdf`) và tài liệu báo cáo cuối kỳ.

---

## 3. API Backend Sử Dụng Trong Sprint 3
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/auth/me` | TV1 (`feature/profile`) |
| `GET` | `/api/v1/progress/summary` | TV2 (`feature/progress`, `feature/dashboard`) |
| `POST` | `/api/v1/flashcards/generate` | TV4 (`feature/flashcards`) |
| `GET` | `/api/v1/flashcards/review` | TV4 (`feature/flashcards`), TV2 (`feature/dashboard`) |
| `POST` | `/api/v1/flashcards/{id}/review` | TV4 (`feature/flashcards`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Release MVP)
- [ ] Toàn bộ **9 màn hình** trong [ui-design.md](./ui-design.md) hoạt động mượt mà trên Emulator và điện thoại thật qua IP LAN, đúng chuẩn Material 3 Light/Dark Mode.
- [ ] 100% các module `feature/` tuân thủ kiến trúc **MVVM + UDF** (`Route` ↔ `Screen` ↔ `ViewModel` ↔ `Repository`).
- [ ] Bộ Unit Test ViewModel (`src/test`) và Compose UI Test (`src/androidTest`) pass 100%, không crash khi mất mạng hoặc LLM lỗi, không lộ API key trong APK.
- [ ] Kịch bản demo chạy trọn vẹn trong 5–7 phút.
