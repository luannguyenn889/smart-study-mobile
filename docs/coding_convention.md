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
