# Sprint 1 (tuần 1–2) – Tài khoản, điều hướng và thư viện tài liệu

## 1. Chức năng cần trình diễn

Sinh viên đăng nhập, tạo môn và tải giáo trình lên. Cuối sprint, nhóm kiểm tra việc đổi tài khoản trên cùng điện thoại. TV4 trình diễn phần chọn tài liệu và xem trích dẫn bằng dữ liệu mẫu.

| Người phụ trách | Chức năng | Cách kiểm tra khi demo | Yêu cầu |
|---|---|---|---|
| TV1 | Đăng ký, đăng nhập và đăng xuất | Đăng nhập rồi đăng xuất. Kiểm tra nút Quay lại không mở dữ liệu cũ. | FR-S1.1–3, FR-S1.8 |
| TV2 | Điều hướng và giao diện chung | Chuyển qua 5 tab, mở Thư viện rồi đăng xuất. Thử mở lại màn hình cần đăng nhập. | FR-S1.8 |
| TV3 | Quản lý môn và tải PDF | Mở chi tiết môn, tải PDF, xem trạng thái rồi xóa tài liệu và môn thử nghiệm. | FR-S1.4–7 |
| TV4 | Chọn tài liệu và xem trích dẫn | Dùng bản mẫu để chọn PDF, xem tên tệp, trang và đoạn trích. Kiểm tra số trang được chuyển đi khi bấm mở. | FR-S1.8 |

Xem [câu hỏi vấn đáp và các tình huống lỗi](./phan-cong-chuc-nang.md).

## 2. Công việc triển khai và kiểm thử

### TV1 – Đăng ký, đăng nhập và đăng xuất
- [ ] **Cấu hình `pubspec.yaml` & hạ tầng dự án (`smart-study-flutter/`)**:
  - Cấu hình các package theo [quy ước Flutter](./coding_convention.md), commit `pubspec.yaml` và `pubspec.lock`.
  - Cấu hình `BASE_URL` qua `--dart-define=BASE_URL=...` (mặc định `http://10.0.2.2:8000/api/v1` cho Android Emulator, `http://localhost:8000/api/v1` cho iOS Simulator/Web, IP LAN cho máy thật).
  - Cấu hình quyền mạng khi kết nối HTTP local trong phát triển: Android `INTERNET` & `usesCleartextTraffic` (bản debug/dev), iOS App Transport Security (bản dev).
- [ ] **Data & Network Core (`lib/core/network`, `lib/core/storage`, `lib/core/common`)**:
  - Lưu cặp token trong `flutter_secure_storage`. Lưu tùy chọn giao diện riêng trong `shared_preferences`.
  - Auth & Refresh Token Interceptor (gắn `Bearer` token; tự động gọi `POST /api/v1/auth/refresh`, chỉ kết thúc phiên khi refresh bị từ chối, cho thử lại nếu mất mạng).
  - Kiểu trạng thái/lỗi chuẩn (`Result` / `AppError`) và pattern sự kiện một lần (one-shot events) dùng chung cho cả nhóm.
- [ ] **Cụm màn 01 – Onboarding & Auth (`lib/features/auth` theo MVVM)**:
  - **Data**: `AuthApi`, `AuthModels`, `AuthRepository`.
  - **ViewModel**: `AuthViewModel` / Controller (state bất biến, sự kiện một lần, kiểm tra họ tên khi đăng ký, email hợp lệ và mật khẩu ≥ 6 ký tự).
  - **View & Nav**: `auth_routes.dart` + `OnboardingScreen` (2–3 slide + nút *Bỏ qua*), `LoginScreen`, `RegisterScreen` (hỗ trợ `AutofillGroup` và tránh bàn phím che ô nhập).

- [ ] **Phiên đăng nhập (FR-S1.1–FR-S1.3)**. Sau đăng ký chuyển sang Login. Lấy `GET /auth/me` sau đăng nhập và khi khôi phục phiên. Nhiều lỗi 401 cùng phiên chỉ kích hoạt một lần refresh đồng thời. Thử lại mỗi yêu cầu tối đa một lần, loại trừ các API đăng nhập, đăng ký và refresh.
- [ ] **Đăng xuất tối thiểu**. TV1 đặt nút xác nhận ở tab Cá nhân. Khi đăng xuất hoặc refresh bị từ chối, vô hiệu hóa phiên, bỏ phản hồi đến muộn, xóa token và state, gọi `clearUserData(userId)` của TV3 và báo trạng thái cho router TV2. S3 dùng lại luồng này trong Profile.

### TV2 – Điều hướng và giao diện chung
- [ ] **Design System theo [design-rule.md](./design-rule.md) (`lib/core/designsystem/`)**:
  - Định nghĩa `SmartStudyTheme` (Light Mode & Dark Mode `ThemeData` / `ColorScheme` / `ThemeExtension`), Typography (`Plus Jakarta Sans`/`Inter`, `JetBrains Mono`), Spacing/Radius tokens.
  - Xây dựng các stateless widget tái sử dụng: `SmartStudyTopBar`, `SmartStudyCard`, `PrimaryButton`, `StatusBadge` (`UPLOADED` / `PROCESSING` / `READY` / `FAILED`), `LoadingSkeleton` (shimmer), `EmptyStateView`, `ErrorRetryView`.
- [ ] **Khung Nested Feature Routing tổng (`lib/app/navigation/`)**:
  - Dùng `go_router` quản lý 8 nhóm route thuộc 4 miền nghiệp vụ theo bảng mục 6. Chặn màn riêng tư khi chưa đăng nhập, xóa lịch sử điều hướng khi kết thúc phiên.
  - Xây dựng shell điều hướng & **Bottom `NavigationBar` 5 tab**: `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân` (touch target `≥ 48`, tôn trọng `SafeArea`).
  - Tạo sẵn các route placeholder để mỗi TV tự mở rộng màn hình con trong `lib/features/<tên>/navigation/` nội bộ mà không sửa đè router gốc.

### TV3 – Quản lý môn và tải PDF
- [ ] **Local Offline Cache Core (`lib/core/database/`)**:
  - Thiết kế schema cache cục bộ (`courses`, `documents` và bảng bổ sung ở Sprint 2–3) phục vụ hiển thị tức thì danh sách môn học và tài liệu.
  - Phân vùng cache theo `user_id`, chỉ đọc sau khi xác định tài khoản. Triển khai `clearUserData(userId)` theo giao diện TV1 cung cấp và bỏ kết quả bất đồng bộ của phiên cũ.
- [ ] **Cụm màn 03 – Thư viện của tôi (`lib/features/courses` & `lib/features/documents` theo MVVM)**:
  - **Data**: `CourseApi`, `DocumentApi`, DTO/Models, `CourseRepository`, `DocumentRepository` (kết hợp cache cục bộ + API, hỗ trợ upload multipart PDF và polling `GET /api/v1/documents/{id}/status`).
  - **ViewModel**: `LibraryViewModel` / Controller (state bất biến: từ khóa tìm kiếm, chip lọc, trạng thái upload/polling, sự kiện `SnackBar`/error một lần).
  - **View & Nav**: `library_routes.dart` + `LibraryScreen` (thanh tìm kiếm, chip lọc, danh sách Môn học dùng `ValueKey(item.id)`, Tài liệu gần đây kèm `StatusBadge`, Dialog tạo/sửa/xóa môn có `color_hex`, chọn PDF qua `file_picker`, `AlertDialog` xác nhận xóa tài liệu; bắt buộc có màn *Chi tiết môn học* hiển thị tên, mô tả, màu và danh sách PDF theo môn).
- [ ] **Upload và polling (FR-S1.5–7)**. Kiểm tra đuôi và dung lượng trước khi gửi. Xác minh backend kiểm tra quyền sở hữu, file rỗng, đuôi `.pdf`, header `%PDF-` và tối đa 20 MB. Hiển thị lỗi 400/413 và cho chọn lại.
  - Sau 202, theo dõi từng PDF đang xử lý. Dừng khi READY, FAILED, rời màn hình, xóa hoặc kết thúc phiên. Khi quay lại, tải trạng thái mới rồi tiếp tục nếu cần. Hiện `error_message` khi FAILED và cho thử lại khi mất mạng.
- [ ] **Vá lỗi Backend Storage khi xóa tài liệu và xóa môn (`smart-study-backend/`)**:
  - Sửa `delete_course()` trong [courses.py](../smart-study-backend/app/api/courses.py) để xóa đồng thời các **file PDF vật lý trên đĩa** (`storage_path`) của toàn bộ document thuộc môn bị xóa (hiện mới xóa ChromaDB và DB cascade, còn sót file vật lý).

  - Rà soát [delete_document](../smart-study-backend/app/services/documents/document_service.py). Xử lý lỗi xóa file thay vì bỏ qua `OSError`. Cả hai luồng phải báo lỗi và giữ thông tin để thử lại nếu dọn file thất bại. Cập nhật cache sau khi xóa thành công.

### TV4 – Chọn tài liệu và xem trích dẫn
- [ ] **Chuẩn hóa Data Layer dùng chung cho cụm AI (`lib/features/tutor/data/` và `lib/features/flashcards/data/`)**:
  - Đối chiếu `smart-study-backend/app/schemas/` để khai báo đầy đủ DTO/Models và Repository Interfaces cho `Chat` (`POST /chat`, `sessions`, `messages`, `feedback`), `Flashcard` (`generate`, `review`). Dùng HTTP client của TV1.
  - Tạo fake repository cho Tutor và Flashcards. Giao mẫu JSON Quiz cho TV1 và Progress cho TV2 trong `test/fixtures/`. TV1 và TV2 tự viết DTO, repository và fake của mình.
- [ ] **Shared AI Widgets (`lib/core/widgets/ai/`)**:
  - `CourseDocumentPickerSheet`: BottomSheet chọn môn học hoặc nhiều tài liệu đã `READY` (dùng chung cho Tutor, Quiz, Flashcards).
  - `CitationChip` & `CitationBottomSheet`: chip nguồn (`Tên file • Tr. X`) và `showModalBottomSheet` hiển thị `excerpt` và callback `onOpenPage(documentId, page, excerpt)`. S1 kiểm thử bằng callback giả. S2 TV3 cung cấp Reader thật, TV4 nối nút và kiểm tra đúng trang.
- [ ] **Prototype & Widget Test mẫu Sprint 1**:
  - Dựng bộ Widget Test mẫu (`test/`) kiểm chứng các component của TV2 ở cả Light/Dark Mode, `360` width và Unit Test mẫu cho MVVM `ViewModel` + `Repository` để cả nhóm tham chiếu.

---

- [ ] Viết test hồi quy backend cho cả hai luồng xóa, phối hợp TV3 chuẩn bị dữ liệu và kiểm thử đổi tài khoản trên cùng thiết bị.

## 3. API Backend Sử Dụng Trong Sprint 1
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | TV1 (`features/auth`) |
| `POST` | `/api/v1/auth/login` | TV1 (`features/auth`) |
| `POST` | `/api/v1/auth/refresh` | TV1 (Refresh Token Interceptor) |
| `GET` | `/api/v1/auth/me` | TV1 (xác định tài khoản) |
| `GET / POST` | `/api/v1/courses` | TV3 (`features/courses`) |
| `GET / PATCH / DELETE` | `/api/v1/courses/{id}` | TV3 (`features/courses` + vá xóa file vật lý) |
| `POST` | `/api/v1/documents/upload` | TV3 (`features/documents`) |
| `GET` | `/api/v1/documents` | TV3 (`features/documents`) |
| `GET` | `/api/v1/documents/{id}/status` | TV3 (`features/documents`) |
| `DELETE` | `/api/v1/documents/{id}` | TV3 (`features/documents`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Sprint 1)
- [ ] Cấu trúc `smart-study-flutter/` chia rõ `lib/core/`, `lib/app/navigation/` (Nested Feature Routing) và `lib/features/<tên>/{data,presentation,navigation}/`, tuân thủ chặt mô hình **MVVM** (Screen kết nối state ↔ Widget stateless ↔ ViewModel/Controller ↔ Repository).
- [ ] `SmartStudyTheme` (Light/Dark), `NavigationBar` 5 tab và bộ Shared Widgets hoạt động đồng bộ, không hardcode màu/kích thước trong `lib/features/`.
- [ ] App Flutter chạy ổn định với `flutter analyze` & `flutter test` pass, kết nối `smart-study-backend/` qua `--dart-define=BASE_URL=...`, đăng nhập/refresh token mượt, tạo/sửa/xóa môn, upload PDF qua `file_picker` và thấy trạng thái tự chuyển sang `READY`.
- [ ] Xóa tài liệu hoặc xóa môn học xóa sạch dữ liệu trên DB, ChromaDB và file PDF vật lý trên đĩa (`pytest` pass 100%).
- [ ] Quỹ buffer cuối Sprint (~15–20%) dùng để rà soát PR chéo và bổ sung màn phụ phát sinh (nếu có) trong domain.

## 5. Kiểm thử và nghiệm thu bổ sung
- [ ] TV1 kiểm thử email trùng, đăng nhập sai, refresh thành công và thất bại; kiểm tra cách ly dữ liệu giữa hai tài khoản.
- [ ] TV3 kiểm thử PDF sai định dạng, quá 20 MB, ingest thất bại và xóa môn/tài liệu; ghi môi trường và kết quả.
- [ ] TV2 kiểm tra `Loading / Empty / Error / Success` trên màn dữ liệu. TV3 kiểm tra riêng badge PDF `UPLOADED / PROCESSING / READY / FAILED`. Cả nhóm viết test và review ngay trong sprint. Đối chiếu API thực tế, ghi nhận và phân công xử lý endpoint còn thiếu.

- [ ] TV1 kiểm tra 401 đồng thời, refresh bị từ chối và mất mạng. TV4 đăng xuất A trong lúc polling, đăng nhập B rồi ngắt mạng. B không thấy dữ liệu A qua cache, nút Back hoặc phản hồi cũ. Khi có mạng, B không thể đọc, sửa, xóa hay upload vào môn của A.
- [ ] TV3 thử PDF hợp lệ đúng 20 MB, vượt một byte (413), rỗng, sai đuôi hoặc sai header (400). Ghi kết quả CRUD dưới 300 ms và upload trả 202 dưới 1 giây trên LAN.
- [ ] TV4 xóa riêng một PDF rồi xóa môn có nhiều PDF. Kiểm tra file, chunk, vector, bản ghi và cache đã được dọn, dữ liệu ngoài phạm vi còn nguyên. Mô phỏng lỗi xóa file và thử lại.

## 6. Điều hướng và mốc bàn giao

| Nhóm route | Chủ trì | Điểm vào | S1 | Bàn giao tiếp |
|---|---|---|---|---|
| `auth` | TV1 | Ngoài thanh tab | Onboarding, đăng ký, đăng nhập | Kiểm thử lại mỗi sprint |
| `dashboard` | TV2 | Home | Khung trang | S2 môn học, S3 thống kê |
| `library` | TV3 | Thư viện | CRUD, chi tiết, PDF | S2 Reader là route con |
| `quiz` | TV1 | Luyện tập | Khung trang | S2 tạo, làm và xem lại bài |
| `progress` | TV2 | Tiến độ | Khung trang | S3 thống kê |
| `profile` | TV1 | Cá nhân | Đăng xuất | S3 hồ sơ và cài đặt |
| `tutor` | TV4 | Home, Reader | Khai báo route | S2 mở chat |
| `flashcards` | TV4 | Home, Luyện tập | Khai báo route | S3 tạo và ôn thẻ |

Sau đăng nhập mở Thư viện ở S1, Home từ S2. Chỉ bật lối tắt khi màn đích đã tích hợp.

| Ngày dự kiến | TV1 | TV2 | TV3 | TV4 |
|---|---|---|---|---|
| 1–2 | Package, HTTP, giao diện phiên và dọn cache | Theme, router với phiên giả | Model môn và PDF, schema cache | Đối chiếu API, mẫu JSON |
| 3–4 | Form và API Auth | Widget chung, chặn route | CRUD, chi tiết môn | Picker, fake repository |
| 5–6 | Refresh, đăng xuất | Nối phiên thật | Upload, polling | Citation, test xóa |
| 7–8 | Test phiên | Test tab và Back | Sửa hai luồng xóa, tích hợp cache | Test hai tài khoản |
| 9–10 | Review TV4 | Review TV3 | Review TV2 | Review TV1 |

Ngày 2 ghi các API thiếu, người xử lý và hạn bàn giao vào backlog. Mỗi người viết test cùng chức năng. Dành thời gian cuối sprint để sửa lỗi và demo.
