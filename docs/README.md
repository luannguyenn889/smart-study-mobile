# Smart Study – Phân công nhóm trong 6 tuần

Smart Study giúp sinh viên lưu giáo trình, hỏi đáp theo tài liệu, làm bài trắc nghiệm và ôn lại kiến thức còn yếu.

**[Mở bản ôn vấn đáp và kịch bản demo của 4 thành viên](./phan-cong-chuc-nang.md)**

## 1. Ai phụ trách chức năng nào?

- **TV1** phụ trách quản lý tài khoản và thi trắc nghiệm.
- **TV2** phụ trách trang chủ và theo dõi tiến độ học tập.
- **TV3** phụ trách quản lý môn học và tài liệu.
- **TV4** phụ trách trợ lý ai và ôn tập bằng thẻ ghi nhớ.

| Thành viên | [Sprint 1](./sprint-1.md) | [Sprint 2](./sprint-2.md) | [Sprint 3](./sprint-3.md) |
|---|---|---|---|
| TV1 | Đăng ký, đăng nhập và đăng xuất | Tạo, làm và xem lại bài trắc nghiệm | Hồ sơ và cài đặt |
| TV2 | Điều hướng và giao diện chung | Trang chủ học tập | Theo dõi tiến độ học tập |
| TV3 | Quản lý môn và tải PDF | Đọc và tra cứu giáo trình | Xem dữ liệu đã lưu khi mất mạng |
| TV4 | Chọn tài liệu và xem trích dẫn | Hỏi đáp theo tài liệu | Tạo và ôn thẻ ghi nhớ |

## 2. Kết quả bàn giao

- **[Tuần 1–2 · Tài khoản, điều hướng và thư viện tài liệu](./sprint-1.md)**. Sinh viên đăng nhập, tạo môn và tải giáo trình lên. Cuối sprint, nhóm kiểm tra việc đổi tài khoản trên cùng điện thoại. TV4 trình diễn phần chọn tài liệu và xem trích dẫn bằng dữ liệu mẫu.
- **[Tuần 3–4 · Hỏi đáp, đọc giáo trình và làm trắc nghiệm](./sprint-2.md)**. Từ Trang chủ, sinh viên mở một môn, hỏi về nội dung giáo trình, kiểm chứng câu trả lời trên đúng trang PDF rồi làm bài trắc nghiệm.
- **[Tuần 5–6 · Ôn tập, theo dõi tiến độ và quản lý hồ sơ](./sprint-3.md)**. Sinh viên ôn thẻ đến hạn, xem kết quả học tập và chọn chủ đề cần luyện thêm. Nhóm kiểm tra dữ liệu khi mất mạng và khi đổi tài khoản.

### Tài liệu tra cứu

- [Yêu cầu và tiêu chí nghiệm thu](./SRS.md)
- [Màn hình và chức năng](./ui-design.md) · [Quy tắc giao diện](./design-rule.md)
- [Quy ước lập trình và phối hợp](./coding_convention.md) · [Lịch bàn giao Sprint 1](./sprint-1.md#6-điều-hướng-và-mốc-bàn-giao)
- [Thiết kế dữ liệu](./database-design.md) · [Lược đồ cơ sở dữ liệu](./schema.sql)

## 3. Khi có thêm màn hình

Ứng dụng thực tế không cố định ở 9 màn hình (mỗi cụm như `Auth`, `Quiz`, `Tutor`, `Flashcards` đã gồm nhiều màn con và có thể phát sinh thêm *Tìm kiếm*, *Quên/Đổi mật khẩu*, *Lịch sử làm bài*, *Thông báo*...). Nhóm áp dụng 3 quy tắc sau:

1. **Tự động tiếp nhận theo Feature Domain**:
   - Màn hình mới phát sinh thuộc domain nào thì **chủ sở hữu domain đó** (mục 1) tự động phụ trách đủ 3 lớp MVVM (`Screen/Widget` + `ViewModel/Controller/Notifier` + `Repository`):
     - Tài khoản / Bảo mật / Quiz → **TV1**
     - Tổng quan / Thống kê / Nhắc nhở → **TV2**
     - Môn học / Tài liệu / Đọc PDF / Tìm kiếm học liệu → **TV3**
     - Chat AI / Flashcards / Công cụ AI → **TV4**
2. **Nested Feature Routing theo từng Feature (`*_routes.dart`)**:
   - TV2 chỉ quản lý cấp định tuyến gốc (`auth`, `dashboard`, `library`, `quiz`, `tutor`, `flashcards`, `progress`, `profile`) trong `lib/app/navigation/`.
   - Mỗi TV tự quản lý các route con và cấu hình route bên trong thư mục `lib/features/<tên>/navigation/`. Khi thêm màn hình phụ mới, TV chỉ sửa nội bộ file của mình — **không sửa router gốc dùng chung**, triệt tiêu xung đột Git.
3. **Quỹ Buffer (~15–20% cuối mỗi Sprint)**:
   - Mỗi Sprint giữ khoảng 15–20% buffer ở cuối tuần thứ 2. Ưu tiên tích hợp, sửa lỗi và review. Tính năng mới ngoài SRS được ghi vào backlog để nhóm ước lượng và thống nhất phạm vi.

---

## 4. Lập kế hoạch và theo dõi thực tế

Trước mỗi sprint, nhóm kiểm tra API và dữ liệu backend thực tế, chia backlog thành đầu việc có người phụ trách, phụ thuộc, tiêu chí nghiệm thu và ước lượng; đối chiếu với thời gian thực có của từng thành viên. Giữ 15–20% năng lực làm buffer, ưu tiên luồng MVP và báo sớm khi vượt năng lực. Kiểm thử và review xuyên suốt mỗi sprint; mục chưa đạt được ghi nhận, phân công và đưa vào kế hoạch tiếp theo.

Quy tắc làm việc chung: [Coding convention](./coding_convention.md).
