# Sprint 3 (Tuần 5–6): Flashcards, Progress Analytics, Profile, Cache & QA

## 1. Mục Tiêu Sprint
Hoàn thiện toàn bộ **các cụm màn hình MVP** (và màn con phát sinh theo từng Feature Domain) trên **Flutter + MVVM**, khép kín vòng học tập cá nhân và kiểm thử bàn giao:
1. **Flashcards (Cụm 07)**: Sinh thẻ từ tài liệu và ôn tập với thẻ lật 3D theo 4 mức `Chưa nhớ / Khó / Gần nhớ / Rất dễ` (`again / hard / good / easy`).
2. **Tiến độ học tập (Cụm 08) & Home Dashboard**: Nâng cấp backend `/progress/summary` bổ sung `streak_days` + dữ liệu 7 ngày gần nhất, vẽ biểu đồ cột (`CustomPaint` / chart widget) và mục **Kiến thức cần cải thiện** nhảy nhanh sang ôn tập.
3. **Cá nhân & Cài đặt (Cụm 09)**: Thông tin người dùng, chuyển đổi Light/Dark Mode, Đăng xuất sạch sẽ.
4. **Offline Cache, UI/UX Audit & Kiểm thử**: Local Offline Cache mượt, kiểm duyệt 100% checklist tại [design-rule.md](./design-rule.md), Unit/Widget Test (`test/`) + Integration Test (`integration_test/`) + demo trên điện thoại thật (Android / iOS) qua IP LAN.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM + Backend Support (4 Thành Viên)

### TV1 – Account & Quiz Domain (`lib/features/profile`), Network Hardening & Unit Tests
- [ ] **Cụm màn 09 – Cá nhân & Cài đặt (`lib/features/profile` theo MVVM)**:
  - **Data**: nối `GET /api/v1/auth/me` + lưu `ThemeMode` trong `lib/core/storage`.
  - **ViewModel**: `ProfileViewModel` (chuyển Dark/Light mode realtime, gọi lại luồng đăng xuất của Sprint 1 và kiểm tra dọn cache mở rộng).
  - **View & Nav (`profile_routes.dart`)**: `ProfileScreen` (avatar/tên/email, thẻ thống kê tổng giờ học / tài liệu / streak, mục cài đặt Mục tiêu học tập, Nhắc nhở, Giao diện Light/Dark, Ngôn ngữ, nút Đăng xuất có xác nhận; dễ dàng mở rộng màn *Đổi mật khẩu / Chỉnh sửa hồ sơ* nếu phát sinh).
- [ ] **Ổn định mạng & Session toàn app**:
  - Rà soát timeout dài cho request AI (`/chat`, `/quizzes/generate`, `/flashcards/generate`), xử lý mất mạng và hết hạn `refresh_token` ở mọi màn hình.
- [ ] **Unit Test (`smart-study-flutter/test/`)**:
  - Viết Unit Test cho `AuthViewModel`, `QuizPlayViewModel`, `ProfileViewModel`, và Refresh Token Interceptor (dùng mock HTTP adapter/client).

### TV2 – Dashboard & Analytics Domain (`lib/features/progress`) + Nâng Cấp Progress API
- [ ] **Bổ sung dữ liệu Streak & Biểu đồ 7 ngày (`smart-study-backend/`)**:
  - Cập nhật [progress_service.py](../smart-study-backend/app/services/progress/progress_service.py) & [progress.py](../smart-study-backend/app/schemas/progress.py): bổ sung `streak_days` và mảng hoạt động 7 ngày gần nhất (tổng hợp từ `QuizAttempt.submitted_at` và `FlashcardReview.reviewed_at` / `StudySession`) vào `ProgressSummaryResponse`.
- [ ] **Cụm màn 08 – Tiến độ học tập (`lib/features/progress` theo MVVM)**:
  - **Data**: `ProgressApi`, `ProgressRepositoryImpl` (`GET /api/v1/progress/summary`).
  - **ViewModel**: `ProgressViewModel` (state bất biến, sự kiện nhảy sang ôn tập chủ đề yếu).
  - **View & Nav (`progress_routes.dart`)**: `ProgressScreen`:
    - Thẻ chỉ số (`streak_days`, Điểm TB Quiz, Số bài đã làm).
    - **Biểu đồ cột thời gian học 7 ngày gần nhất** vẽ bằng `CustomPaint` (hoặc chart widget thống nhất của nhóm) dùng token màu của `SmartStudyTheme`.
    - Mục **Kiến thức cần cải thiện** (Top chủ đề yếu) kèm nút **Ôn tập** điều hướng thẳng sang Quiz/Tutor đúng môn và chủ đề đó.
- [ ] **Hoàn thiện dữ liệu thật cho Cụm màn 02 (Home Dashboard)**:
  - Nối `GET /api/v1/progress/summary` và `GET /api/v1/flashcards/review` lên `DashboardViewModel` để hiển thị tiến độ 7 ngày gần nhất, streak và số thẻ đến hạn hôm nay chính xác.
- [ ] **Unit Test (`smart-study-flutter/test/`)**:
  - Viết Unit Test cho `DashboardViewModel`, `ProgressViewModel`.

### TV3 – Library & Reader Domain: Offline Cache Hoàn Chỉnh, UI/UX Audit & Unit Tests
- [ ] **Hoàn thiện Local Offline Cache (`lib/core/database/` và repository Thư viện)**:
  - Đảm bảo `Courses`, `Documents`, `ChatSessions`, `ProgressSummary` hiển thị cache tức thì khi mở app và đồng bộ lại khi có mạng (`RefreshIndicator`).
- [ ] **Pre-Delivery UI/UX & Accessibility Audit toàn app**:
  - Kiểm duyệt toàn bộ checklist tại [design-rule.md](./design-rule.md) mục 7 trên tất cả các màn hình (gồm cả màn con phát sinh):
    - Không còn mã màu hex/kích thước hardcode rải rác trong `lib/features/` (100% dùng `SmartStudyTheme`).
    - Không dùng emoji làm icon hệ thống (dùng Material/Vector Icons đồng nhất).
    - Tất cả touch target `≥ 48×48` logical pixels, khoảng cách giữa 2 nút liền kề `≥ 8`.
    - Đã test trên màn hình nhỏ (`360` width), chữ phóng to (`textScaler = 1.3`), cả **Light Mode** và **Dark Mode**, `SafeArea` (`viewInsets`, `padding.bottom = 88`).
    - Mọi `ListView`/`GridView` động có `ValueKey(item.id)` và đủ 4 trạng thái `Loading / Empty / Error / Success`.
- [ ] **Unit Test (`smart-study-flutter/test/`)**:
  - Viết Unit Test cho `LibraryViewModel` (`Courses`/`Documents`) và `PdfReaderViewModel`.

### TV4 – AI Interactive Domain (`lib/features/flashcards`), Widget/Integration Tests & LAN E2E Demo
- [ ] **Cụm màn 07 – Flashcards & Spaced Repetition (`lib/features/flashcards` theo MVVM)**:
  - **Data**: `FlashcardApi`, `FlashcardRepositoryImpl` (`POST /flashcards/generate`, `GET /flashcards/review`, `POST /flashcards/{id}/review`).
  - **ViewModel**: `FlashcardsViewModel` (danh sách thẻ đến hạn, `isFlipped`, thẻ hiện tại, bộ đếm tiến độ phiên ôn tập, tổng kết phiên).
  - **View & Nav (`flashcards_routes.dart`)**:
    - `FlashcardHubScreen`: chọn môn/tài liệu sinh thẻ mới, hiển thị số thẻ cần ôn hôm nay.
    - `FlashcardReviewScreen`: thẻ lật 3D (`AnimationController` + `Transform` với `Matrix4.rotationY`, `300ms`, `Curves.fastOutSlowIn`), mặt trước (`front`), mặt sau (`back` + badge nguồn trang bấm sang PDF Reader). **Chỉ mở khóa/làm nổi bật 4 nút `Chưa nhớ / Khó / Gần nhớ / Rất dễ` sau khi đã lật thẻ**.
    - `FlashcardSummaryScreen`: màn hình Hoàn thành phiên ôn tập.
- [ ] **Widget & Integration Tests (`test/` & `integration_test/`)**:
  - Dùng `testWidgets` kiểm thử UI cho các luồng chính: Login validation, Quiz chọn đáp án & submit, Chat hiển thị Citation BottomSheet, Flashcard lật thẻ mở khóa 4 nút đánh giá.
- [ ] **Kiểm thử E2E máy thật & Demo**:
  - Test toàn bộ các luồng trên **điện thoại thật (Android / iOS)** kết nối `smart-study-backend/` qua **IP LAN** (`--dart-define=BASE_URL=http://<IP_LAN>:8000/api/v1`).
  - Chuẩn bị kịch bản demo 5–7 phút (sử dụng giáo trình mẫu `Giao_trinh_Java_OOP_PTIT.pdf`) và tài liệu báo cáo cuối kỳ.

---

### Bàn giao dữ liệu và điều hướng

- [ ] TV3 cung cấp DAO và cơ chế dọn cache. TV2 nối ProgressSummary và TV4 kiểm tra ChatSessions trong repository của mình. TV1 kiểm tra đăng xuất với cả dữ liệu mới và PDF tạm.
- [ ] TV4 bàn giao route Flashcards và hàm lấy thẻ đến hạn cho TV2 (Home) và TV1 (Luyện tập). TV4 kiểm tra tạo 1–20 thẻ từ nguồn READY, từ chối ngoài khoảng và xử lý lỗi 503. Từ thẻ mở đúng trang qua Reader của TV3.
- [ ] TV2 đối chiếu số môn, số PDF READY, số bài, điểm trung bình, số thẻ đến hạn, streak, tiến độ từng môn và tối đa 5 chủ đề yếu với dữ liệu mẫu đã biết. Kiểm tra nút ôn tập truyền đúng môn và chủ đề sang Quiz hoặc Tutor.

## 3. API Backend Sử Dụng Trong Sprint 3
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/auth/me` | TV1 (`features/profile`) |
| `GET` | `/api/v1/progress/summary` | TV2 (`features/progress`, `features/dashboard` + bổ sung `streak_days` & 7 ngày) |
| `POST` | `/api/v1/flashcards/generate` | TV4 (`features/flashcards`) |
| `GET` | `/api/v1/flashcards/review` | TV4 (`features/flashcards`), TV2 (`features/dashboard`) |
| `POST` | `/api/v1/flashcards/{id}/review` | TV4 (`features/flashcards`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Release MVP)
- [ ] Toàn bộ các cụm màn hình MVP (và màn con phát sinh) hoạt động mượt mà trên Emulator/Simulator và điện thoại thật qua IP LAN, đúng chuẩn Material 3 Light/Dark Mode.
- [ ] 100% các module `lib/features/` tuân thủ kiến trúc **MVVM + UDF** và tách độc lập theo **Nested Feature Routing**.
- [ ] Bộ `pytest` backend (sau các bản vá lõi), `flutter analyze`, Unit/Widget Test (`test/`) và Integration Test (`integration_test/`) pass 100%, không crash khi mất mạng hoặc LLM lỗi, không lộ API key trong APK/IPA.
- [ ] Kịch bản demo chạy trọn vẹn trong 5–7 phút.

## 5. Quy ước dữ liệu và nghiệm thu bổ sung
- [ ] Biểu đồ dùng bảy ngày lịch gần nhất, tính cả hôm nay theo múi giờ thiết bị; nhãn là thứ tương ứng. TV2 bổ sung tham số `timezone` theo SRS §7.1, kiểm tra các hoạt động sát nửa đêm và ngày chuyển tuần.
- [ ] TV2 dùng phút từ các phiên học có thời lượng xác định cho biểu đồ, quy đổi sang giờ cho TV1 hiển thị ở Profile; không suy diễn thời lượng từ số lượt hoạt động. Nếu chưa có dữ liệu đáng tin cậy, hiển thị chưa có dữ liệu.
- [ ] Kiểm thử bốn mức ôn tập, dữ liệu tiến độ, cache khi mất mạng và xóa cache khi đăng xuất; kiểm tra Light/Dark, tương phản 4.5:1 và vùng chạm 48.
- [ ] Đo NFR-1 trên LAN: CRUD < 300ms, vector < 200ms, upload trả 202 < 1 giây, RAG mục tiêu ≤ 5 giây; ghi điều kiện, mẫu đo và kết quả.
- [ ] Kiểm tra phân quyền hai tài khoản, khóa LLM không nằm trong APK/IPA, fallback LLM và trạng thái FAILED khi ingest; ghi kết quả và phiên bản build.
