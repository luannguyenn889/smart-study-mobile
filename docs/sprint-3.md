# Sprint 3 (Tuần 5–6): Flashcards, Progress Analytics, Profile, Cache & QA

## 1. Mục Tiêu Sprint
Hoàn thiện toàn bộ **các cụm màn hình MVP** (và màn con phát sinh theo từng Feature Domain) trên Jetpack Compose + MVVM, khép kín vòng học tập cá nhân và kiểm thử bàn giao:
1. **Flashcards (Cụm 07)**: Sinh thẻ từ tài liệu và ôn tập với thẻ lật 3D theo 4 mức `Chưa nhớ / Khó / Gần nhớ / Rất dễ` (`again / hard / good / easy`).
2. **Tiến độ học tập (Cụm 08) & Home Dashboard**: Nâng cấp backend `/progress/summary` bổ sung `streak_days` + dữ liệu 7 ngày gần nhất, vẽ biểu đồ cột `Canvas` và mục **Kiến thức cần cải thiện** nhảy nhanh sang ôn tập.
3. **Cá nhân & Cài đặt (Cụm 09)**: Thông tin người dùng, chuyển đổi Light/Dark Mode, Đăng xuất sạch sẽ.
4. **Offline Cache, UI/UX Audit & Kiểm thử**: Room cache mượt, kiểm duyệt 100% checklist tại [design-rule.md](./design-rule.md), Unit Test ViewModel + Compose UI Test + demo trên điện thoại thật qua IP LAN.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM + Backend Support (4 Thành Viên)

### TV1 – Account & Quiz Domain (`feature/profile`), Network Hardening & Unit Tests
- [ ] **Cụm màn 09 – Cá nhân & Cài đặt (`feature/profile` theo MVVM)**:
  - **Data**: nối `GET /api/v1/auth/me` + `ThemePreference` trong `core/datastore`.
  - **ViewModel**: `ProfileViewModel` (`ProfileUiState`, `ProfileUiEvent` chuyển Dark/Light mode realtime, xử lý Đăng xuất xóa DataStore token + xóa Room cache + điều hướng sạch về Auth).
  - **View & Nav (`ProfileNavGraph.kt`)**: `ProfileRoute/Screen` (avatar/tên/email, thẻ thống kê tổng giờ học / tài liệu / streak, mục cài đặt Mục tiêu học tập, Nhắc nhở, Giao diện Light/Dark, Ngôn ngữ, nút Đăng xuất có xác nhận; dễ dàng mở rộng màn *Đổi mật khẩu / Chỉnh sửa hồ sơ* nếu phát sinh).
- [ ] **Ổn định mạng & Session toàn app**:
  - Rà soát timeout dài cho request AI (`/chat`, `/quizzes/generate`, `/flashcards/generate`), xử lý mất mạng và hết hạn `refresh_token` ở mọi màn hình.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `AuthViewModel`, `QuizPlayViewModel`, `ProfileViewModel`, và `TokenAuthenticator` (MockWebServer).

### TV2 – Dashboard & Analytics Domain (`feature/progress`) + Nâng Cấp Progress API
- [ ] **Bổ sung dữ liệu Streak & Biểu đồ 7 ngày (`smart-study-backend/`)**:
  - Cập nhật [progress_service.py](file:///D:/smart-study-mobile/smart-study-backend/app/services/progress/progress_service.py) & [progress.py](file:///D:/smart-study-mobile/smart-study-backend/app/schemas/progress.py): bổ sung `streak_days` và mảng hoạt động 7 ngày gần nhất (, tổng hợp từ `QuizAttempt.submitted_at` và `FlashcardReview.reviewed_at` / `StudySession`) vào `ProgressSummaryResponse`.
- [ ] **Cụm màn 08 – Tiến độ học tập (`feature/progress` theo MVVM)**:
  - **Data**: `ProgressApi`, `ProgressRepositoryImpl` (`GET /api/v1/progress/summary`).
  - **ViewModel**: `ProgressViewModel` (`ProgressUiState` `@Immutable`, `ProgressUiEvent` nhảy sang ôn tập chủ đề yếu).
  - **View & Nav (`ProgressNavGraph.kt`)**: `ProgressRoute/Screen`:
    - Thẻ chỉ số (`streak_days`, Điểm TB Quiz, Số bài đã làm).
    - **Biểu đồ cột thời gian học 7 ngày gần nhất** vẽ bằng Compose `Canvas` dùng token màu của `SmartStudyTheme`.
    - Mục **Kiến thức cần cải thiện** (Top chủ đề yếu) kèm nút **Ôn tập** điều hướng thẳng sang Quiz/Tutor đúng môn và chủ đề đó.
- [ ] **Hoàn thiện dữ liệu thật cho Cụm màn 02 (Home Dashboard)**:
  - Nối `GET /api/v1/progress/summary` và `GET /api/v1/flashcards/review` lên `DashboardViewModel` để hiển thị tiến độ tuần, streak và số thẻ đến hạn hôm nay chính xác.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `DashboardViewModel`, `ProgressViewModel`.

### TV3 – Library & Reader Domain: Offline Cache Hoàn Chỉnh, UI/UX Audit & Unit Tests
- [ ] **Hoàn thiện Room Offline Cache (`core/database/` & `data/`)**:
  - Đảm bảo `Courses`, `Documents`, `ChatSessions`, `ProgressSummary` hiển thị cache tức thì khi mở app và đồng bộ lại khi có mạng (pull-to-refresh).
- [ ] **Pre-Delivery UI/UX & Accessibility Audit toàn app**:
  - Kiểm duyệt toàn bộ checklist tại [design-rule.md](./design-rule.md#L126-L134) trên tất cả các màn hình (gồm cả màn con phát sinh):
    - Không còn mã màu hex/`dp` hardcode rải rác trong `feature/` (100% dùng `SmartStudyTheme`).
    - Không dùng emoji làm icon hệ thống (dùng Vector Icons đồng nhất).
    - Tất cả touch target `≥ 48×48dp`, khoảng cách giữa 2 nút liền kề `≥ 8dp`.
    - Đã test trên màn hình nhỏ (`360dp` width), chữ phóng to (`fontScale = 1.3f`), cả **Light Mode** và **Dark Mode**, Safe Area (`statusBars`, `navigationBars`, `imePadding`, `bottom = 88.dp`).
    - Mọi `LazyColumn`/`LazyRow` có `key = { it.id }` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
- [ ] **Unit Test (`app/src/test/`)**:
  - Viết Unit Test cho `LibraryViewModel` (`Courses`/`Documents`) và `PdfReaderViewModel`.

### TV4 – AI Interactive Domain (`feature/flashcards`), Compose UI Tests & LAN E2E Demo
- [ ] **Cụm màn 07 – Flashcards & Spaced Repetition (`feature/flashcards` theo MVVM)**:
  - **Data**: `FlashcardApi`, `FlashcardRepositoryImpl` (`POST /flashcards/generate`, `GET /flashcards/review`, `POST /flashcards/{id}/review`).
  - **ViewModel**: `FlashcardsViewModel` (`FlashcardsUiState`: danh sách thẻ đến hạn, `isFlipped`, thẻ hiện tại, bộ đếm tiến độ phiên ôn tập, tổng kết phiên).
  - **View & Nav (`FlashcardsNavGraph.kt`)**:
    - `FlashcardHubRoute/Screen`: chọn môn/tài liệu sinh thẻ mới, hiển thị số thẻ cần ôn hôm nay.
    - `FlashcardReviewRoute/Screen`: thẻ lật 3D (`animateFloatAsState` `300ms` kết hợp `graphicsLayer { rotationY }`), mặt trước (`front`), mặt sau (`back` + badge nguồn trang bấm sang PDF Reader). **Chỉ mở khóa/làm nổi bật 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` sau khi đã lật thẻ**.
    - `FlashcardSummaryRoute/Screen`: màn hình Hoàn thành phiên ôn tập.
- [ ] **Compose UI Tests (`app/src/androidTest/`)**:
  - Dùng `createComposeRule` kiểm thử UI cho các luồng chính: Login validation, Quiz chọn đáp án & submit, Chat hiển thị Citation BottomSheet, Flashcard lật thẻ mở khóa 4 nút đánh giá.
- [ ] **Kiểm thử E2E máy thật & Demo**:
  - Test toàn bộ các luồng trên **điện thoại Android thật** kết nối `smart-study-backend/` qua **IP LAN** (`local.properties`).
  - Chuẩn bị kịch bản demo 5–7 phút (sử dụng giáo trình mẫu `Giao_trinh_Java_OOP_PTIT.pdf`) và tài liệu báo cáo cuối kỳ.

---

## 3. API Backend Sử Dụng Trong Sprint 3
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/auth/me` | TV1 (`feature/profile`) |
| `GET` | `/api/v1/progress/summary` | TV2 (`feature/progress`, `feature/dashboard` + bổ sung `streak_days` & 7 ngày) |
| `POST` | `/api/v1/flashcards/generate` | TV4 (`feature/flashcards`) |
| `GET` | `/api/v1/flashcards/review` | TV4 (`feature/flashcards`), TV2 (`feature/dashboard`) |
| `POST` | `/api/v1/flashcards/{id}/review` | TV4 (`feature/flashcards`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Release MVP)
- [ ] Toàn bộ các cụm màn hình MVP (và màn con phát sinh) hoạt động mượt mà trên Emulator và điện thoại thật qua IP LAN, đúng chuẩn Material 3 Light/Dark Mode.
- [ ] 100% các module `feature/` tuân thủ kiến trúc **MVVM + UDF** (`Route` ↔ `Screen` ↔ `ViewModel` ↔ `Repository`) và tách độc lập theo **Nested NavGraph**.
- [ ] Bộ `pytest` backend (sau các bản vá lõi), Unit Test ViewModel (`src/test`) và Compose UI Test (`src/androidTest`) pass 100%, không crash khi mất mạng hoặc LLM lỗi, không lộ API key trong APK.
- [ ] Kịch bản demo chạy trọn vẹn trong 5–7 phút.

## 5. Quy ước dữ liệu và nghiệm thu bổ sung
- [ ] Biểu đồ dùng bảy ngày lịch gần nhất, tính cả hôm nay theo múi giờ thiết bị; nhãn là thứ tương ứng. Thống nhất cách truyền múi giờ giữa API và ứng dụng trước khi triển khai.
- [ ] Thống nhất nguồn và đơn vị thời gian học; không suy diễn thời lượng từ số lượt hoạt động. Nếu chưa có dữ liệu đáng tin cậy, hiển thị chưa có dữ liệu.
- [ ] Kiểm thử bốn mức ôn tập, dữ liệu tiến độ, cache khi mất mạng và xóa cache khi đăng xuất; kiểm tra Light/Dark, tương phản 4.5:1 và vùng chạm 48dp.
- [ ] Đo NFR-1 trên LAN: CRUD < 300ms, vector < 200ms, upload trả 202 < 1 giây, RAG mục tiêu ≤ 5 giây; ghi điều kiện, mẫu đo và kết quả.
- [ ] Kiểm tra phân quyền hai tài khoản, khóa LLM không nằm trong APK, fallback LLM và trạng thái FAILED khi ingest; ghi kết quả và phiên bản build.

