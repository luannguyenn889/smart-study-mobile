# Quy ước lập trình và phối hợp nhóm

Áp dụng cho bốn thành viên Smart Study. Khi có khác biệt, SRS và quyết định được nhóm thống nhất cho yêu cầu cụ thể là căn cứ; cập nhật tài liệu khi thay đổi hợp đồng chung.

## Phối hợp và quản lý công việc

- Mỗi đầu việc có người phụ trách, phạm vi, phụ thuộc, ước lượng và tiêu chí nghiệm thu. Chủ động báo nhóm khi bị chặn hoặc có nguy cơ trễ; thống nhất lại phạm vi trước khi thay đổi.
- Chủ sở hữu domain theo [kế hoạch nhóm](./README.md) chịu trách nhiệm phối hợp tích hợp, không ngăn thành viên khác đóng góp. Thống nhất sớm DTO, API, navigation và thay đổi file dùng chung.
- Trước sprint kiểm tra API thực tế; dùng mock có hợp đồng rõ ràng khi cần. Không coi dữ liệu mẫu là dữ liệu thật khi nghiệm thu.

## Git và review

- `main` là nhánh ổn định, `develop` là nhánh tích hợp; tạo nhánh `feat/s<sprint>-<tv>-<ten-ngan>` từ `develop`. Dùng tên tương tự với `fix/` cho sửa lỗi.
- Commit nhỏ, mô tả hành động và phạm vi, ví dụ `feat(quiz): add answer review` hoặc `fix(auth): handle expired refresh token`. Không commit secret, file cấu hình cá nhân, dữ liệu thật hay sản phẩm build.
- Tạo PR vào `develop`, mô tả mục đích, thay đổi, cách kiểm thử và hạn chế; liên kết đầu việc nếu có. Cần ít nhất một thành viên khác review, xử lý góp ý và đạt kiểm tra liên quan trước khi merge. Không tự ý ghi đè thay đổi của người khác.

## Flutter và Dart

Dự án dùng Riverpod (`flutter_riverpod`) cho state và dependency injection, `go_router` cho điều hướng, Dio cho HTTP, Drift trên SQLite cho cache, `file_picker` để chọn PDF, `flutter_secure_storage` cho token và `shared_preferences` cho tùy chọn giao diện. TV1 quản lý phiên bản trong `pubspec.yaml` và `pubspec.lock`.

| Người phụ trách | Tệp và thư mục chung trong `lib/` | Feature và hợp đồng dữ liệu |
|---|---|---|
| TV1 | `core/network/`, `core/storage/`, `core/common/` | Auth, Quiz, Profile và giao diện phiên |
| TV2 | `app/navigation/`, `core/designsystem/` | Dashboard, Progress và router gốc |
| TV3 | `core/database/` | Courses, Documents, Reader và route con của Library |
| TV4 | `core/widgets/ai/`, mẫu JSON trong `test/fixtures/` ở gốc dự án Flutter | Tutor, Flashcards và callback citation |

Mỗi chủ feature quản lý DTO, API, repository và fake trong phạm vi của mình. Khi nhiều màn hình cần cùng dữ liệu, dùng lại repository của chủ feature. Ví dụ, Home dùng CourseRepository của TV3 và FlashcardRepository của TV4. TV3 cung cấp DAO, chủ feature nối DAO vào repository.

Khi thay đổi hợp đồng dùng chung, ghi tại đầu việc tên hàm hoặc route, tham số, kết quả, lỗi và ví dụ dữ liệu. Người cung cấp bàn giao interface trước, người dùng kiểm thử bằng fake rồi xác nhận lại với triển khai thật. Nếu sửa tệp chung, phối hợp với người phụ trách và mời họ review. Xem [lịch bàn giao](./sprint-1.md#6-điều-hướng-và-mốc-bàn-giao).


- Tuân thủ Effective Dart: đặt tên class, widget, enum bằng `PascalCase`, hàm và biến bằng `camelCase`, tên file và thư mục bằng `snake_case` (không viết hoa). Tên thể hiện nghiệp vụ, tránh viết tắt khó hiểu.
- Tổ chức theo `lib/core/` và `lib/features/`; mỗi feature sở hữu navigation (`navigation/`) và các lớp dữ liệu (`data/`), ViewModel/Controller (`presentation/`), giao diện. Dùng MVVM + UDF, state bất biến, sự kiện một lần và repository; không gọi API trực tiếp trong hàm `build()`.
- Tách widget màn hình kết nối state khỏi widget trình bày stateless chỉ nhận state và callback; dùng `const` constructor khi có thể, design tokens (`SmartStudyTheme`), chuỗi tiếng Việt nhất quán và đủ bốn trạng thái loading, empty, error, success. Kiểm tra accessibility theo [design-rule.md](./design-rule.md).
- Quản lý dependency qua `pubspec.yaml` và commit `pubspec.lock`; không tự thêm package trùng chức năng khi chưa thống nhất. Không hardcode URL hoặc khóa bí mật — cấu hình API URL qua `--dart-define=BASE_URL=...`.

## Backend và API

- Python dùng `snake_case` cho hàm, biến và module, `PascalCase` cho class; tổ chức API, schema, service, repository và model theo cấu trúc hiện có. Dùng type hints cho mã mới và xử lý lỗi rõ ràng.
- Kiểm tra quyền sở hữu ở mọi đường truy cập dữ liệu người dùng; validate đầu vào, không ghi token, mật khẩu hay nội dung nhạy cảm vào log. Không đưa API key vào mã nguồn Flutter, APK hay IPA.
- Thay đổi endpoint, DTO hoặc mã lỗi phải thông báo người phụ trách frontend, cập nhật tài liệu và kiểm thử tương thích. Không thay đổi schema dữ liệu mà thiếu phương án migration và đồng thuận nhóm.

## Kiểm thử và hoàn thành

- Kiểm thử trong từng sprint: test logic và trường hợp lỗi quan trọng, kiểm tra tích hợp API và các luồng bị ảnh hưởng. Với thay đổi backend chạy bộ `pytest` liên quan; với Flutter chạy `flutter analyze` và `flutter test` (kèm `integration_test` khi kiểm thử luồng chính). Ghi lệnh, kết quả và các kiểm tra chưa chạy trong PR.
- Một đầu việc hoàn thành khi đáp ứng tiêu chí nghiệm thu, đã được review, kiểm thử phù hợp và cập nhật tài liệu liên quan. Không đánh dấu đạt nếu còn lỗi chặn hoặc kiểm thử bắt buộc chưa chạy; ghi rõ người xử lý và kế hoạch tiếp theo.


## Phạm vi mã nguồn của từng thành viên

| Thành viên | Trụ cột Core Flutter | Feature Domain & Cụm màn hình MVP | Bản vá Backend / RAG đi kèm (`smart-study-backend/`) |
| :--- | :--- | :--- | :--- |
| **TV1** | `pubspec.yaml` + Riverpod + `lib/core/network` (HTTP Client, Auth/Refresh Token Interceptor) + `lib/core/storage` + `lib/core/common` | **Account & Quiz Domain**:<br>• `lib/features/auth` (Onboarding, Login, Register, màn phụ tài khoản)<br>• `lib/features/quiz` (Hub, Config, Play, Result/Review)<br>• `lib/features/profile` (Profile, Settings, Dark/Light Mode) | • **Quiz Integrity** (`app/services/quiz/quiz_service.py`): lọc `DocumentStatus.READY`, chặn lưu Quiz rỗng 0 câu khi LLM trả sai JSON (trả `503`) |
| **TV2** | `lib/core/designsystem` (`SmartStudyTheme`, Tokens, Shared Widgets, Shimmer) + `lib/app/navigation` (Nested Feature Routing + Bottom `NavigationBar` 5 tab) | **Dashboard & Analytics Domain**:<br>• `lib/features/dashboard` (Trang chủ, Quick Actions)<br>• `lib/features/progress` (Thống kê, biểu đồ `CustomPaint` / chart widget 7 ngày, Chủ đề yếu) | • **Progress Analytics** (`app/services/progress/progress_service.py`, `app/schemas/progress.py`): bổ sung `streak_days` và mảng hoạt động 7 ngày gần nhất |
| **TV3** | `lib/core/database` (Local Offline Cache dùng Drift trên SQLite) + UI/UX Accessibility Audit toàn app ([design-rule.md](./design-rule.md)) | **Library & Reader Domain**:<br>• `lib/features/courses` & `lib/features/documents` (Thư viện, CRUD môn, Upload PDF qua `file_picker`, Polling)<br>• `lib/features/reader` (PDF Reader, Jump to Page, Quick Bar) | • **PDF Stream & Cleanup**: thêm `GET /api/v1/documents/{id}/file` (`app/api/documents.py`) cho PDF Reader; kiểm tra `delete_document()` và sửa `delete_course()` (`app/api/courses.py`) xóa sạch file PDF vật lý trên đĩa |
| **TV4** | DTO và repository Tutor, Flashcards + Shared AI Widgets (`CourseDocumentPickerSheet`, `CitationChip`, `CitationBottomSheet`) + Widget/Integration Test (`test/`, `integration_test/`) & Demo LAN | **AI Interactive Domain**:<br>• `lib/features/tutor` (Sessions, RAG Chat, Citation Sheet, Feedback, Fallback)<br>• `lib/features/flashcards` (Hub, Tạo thẻ, Review lật 3D SM-2, Tổng kết) | • **RAG Core & LLM Reliability**: thêm ngưỡng lọc cosine `distance` (`app/services/rag/rag_service.py`), guard collection rỗng/nhỏ hơn `top_k` (`app/core/vector_store.py`), retry/backoff nhẹ `429`/timeout (`app/services/rag/llm_client.py`) |

## Kiến trúc Flutter và luồng dữ liệu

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

## Quy trình tích hợp

### Nhánh Git (Branching)
- `main`: nhánh ổn định cho demo cuối mỗi Sprint.
- `develop`: nhánh tích hợp chung.
- Feature branch theo định dạng: `feat/s<sprint>-<tv>-<ten-ngan>`
  - Ví dụ: `feat/s1-tv1-core-auth`, `feat/s1-tv2-designsystem-nav`, `feat/s1-tv3-library-cache`, `feat/s2-tv4-tutor-mvvm`.
- Mọi Pull Request vào `develop` cần tối thiểu **1 thành viên khác review** (ưu tiên review chéo cặp `TV1 ↔ TV4`, `TV2 ↔ TV3`) và phải đạt checklist tại [design-rule.md](./design-rule.md).

### Ràng Buộc Bắt Buộc
1. **Bảo mật API Key**: Không lưu API key LLM trong `smart-study-flutter/`. Mọi gọi LLM đi qua `smart-study-backend/`.
2. **Kết nối mạng đa nền tảng**: Không hardcode `localhost` cho thiết bị thật. Dùng `--dart-define=BASE_URL=...` (mặc định `http://10.0.2.2:8000/api/v1` cho Android Emulator, `http://localhost:8000/api/v1` cho iOS Simulator/Web, cấu hình IP LAN `http://<IP_LAN>:8000/api/v1` cho điện thoại Android/iOS thật).
3. **Tuân thủ Design Tokens**: Mọi màn hình trong `lib/features/` dùng 100% `SmartStudyTheme` từ `lib/core/designsystem`, không hardcode hex/kích thước rải rác.
4. **MVVM & UDF nghiêm ngặt**: Không gọi API trực tiếp trong `build()`; không truyền `BuildContext` vào ViewModel/Controller; mọi danh sách `ListView.builder`/`GridView.builder` có `ValueKey` ổn định và đủ 4 trạng thái `Loading / Empty / Error / Success`.
5. **Fallback AI**: Khi backend trả `fallback = true` hoặc lỗi `503`/timeout, ứng dụng Flutter phải hiển thị trạng thái fallback/lỗi rõ ràng kèm nút thử lại, không crash app.
6. **Kiểm thử Backend sau khi vá lõi**: Mọi chỉnh sửa trong `smart-study-backend/` phải chạy pass `pytest` (`tests/test_api_and_rag.py`) trước khi merge.
