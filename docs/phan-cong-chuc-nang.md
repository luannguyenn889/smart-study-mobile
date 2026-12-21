# Phân công chức năng và gợi ý vấn đáp

Mỗi bạn có thể bắt đầu bằng một thao tác trên ứng dụng, giải thích dữ liệu cần dùng rồi chỉ ra kết quả và cách xử lý khi có lỗi. Các ví dụ dưới đây dựa trên [yêu cầu của đồ án](./SRS.md). Khi báo cáo, hãy nói rõ phần nào đã chạy được, phần nào dùng dữ liệu mẫu.

| Thành viên | [Sprint 1](./sprint-1.md) | [Sprint 2](./sprint-2.md) | [Sprint 3](./sprint-3.md) |
|---|---|---|---|
| TV1 | Đăng ký, đăng nhập và đăng xuất | Tạo, làm và xem lại bài trắc nghiệm | Hồ sơ và cài đặt |
| TV2 | Điều hướng và giao diện chung | Trang chủ học tập | Theo dõi tiến độ học tập |
| TV3 | Quản lý môn và tải PDF | Đọc và tra cứu giáo trình | Xem dữ liệu đã lưu khi mất mạng |
| TV4 | Chọn tài liệu và xem trích dẫn | Hỏi đáp theo tài liệu | Tạo và ôn thẻ ghi nhớ |

## TV1 – Quản lý tài khoản và thi trắc nghiệm

### Sprint 1 – Đăng ký, đăng nhập và đăng xuất

- **Đầu vào** — Họ tên, email và mật khẩu.
- **Cách xử lý** — Tạo tài khoản, xác thực và xác định người đang dùng máy.
- **Cách demo và kết quả cần thấy** — Đăng nhập rồi đăng xuất. Kiểm tra nút Quay lại không mở dữ liệu cũ.
- **Trường hợp cần lưu ý** — Email đã đăng ký hoặc mật khẩu sai phải có thông báo rõ ràng.

### Sprint 2 – Tạo, làm và xem lại bài trắc nghiệm

- **Đầu vào** — Môn, tài liệu đã sẵn sàng, 1–20 câu và chủ đề nếu có.
- **Cách xử lý** — Tạo câu hỏi có bốn lựa chọn, nhận đáp án và chấm khi nộp.
- **Cách demo và kết quả cần thấy** — Nộp bài có cả câu đúng và sai. Đối chiếu điểm, lời giải và trang nguồn.
- **Trường hợp cần lưu ý** — Nếu không tạo được câu hợp lệ, cho thử lại và không lưu bài rỗng.

### Sprint 3 – Hồ sơ và cài đặt

- **Đầu vào** — Thông tin người dùng và lựa chọn giao diện.
- **Cách xử lý** — Hiển thị hồ sơ, lưu chế độ sáng hoặc tối và dùng lại luồng đăng xuất.
- **Cách demo và kết quả cần thấy** — Đổi giao diện, mở lại ứng dụng để kiểm tra rồi đăng xuất.
- **Trường hợp cần lưu ý** — Nếu phiên hết hiệu lực, yêu cầu đăng nhập lại và dọn dữ liệu phiên cũ.

**Phối hợp với nhóm.** TV4 cung cấp bộ chọn tài liệu. TV3 mở trang PDF từ lời giải.

**Câu hỏi thường gặp.** Điểm được tính như thế nào?

> Với bài có 5 câu và 4 câu đúng, điểm là 4/5 × 100 = 80%. Em mở phần xem lại để chỉ ra câu sai, lời giải và trang nguồn.

**Nếu cô hỏi về kỹ thuật.** Dio gửi yêu cầu. Kho bảo mật lưu thông tin phiên.

## TV2 – Trang chủ và theo dõi tiến độ học tập

### Sprint 1 – Điều hướng và giao diện chung

- **Đầu vào** — Trạng thái đăng nhập và tab được chọn.
- **Cách xử lý** — Mở màn hình phù hợp và chặn truy cập riêng tư khi hết phiên.
- **Cách demo và kết quả cần thấy** — Chuyển qua 5 tab, mở Thư viện rồi đăng xuất. Thử mở lại màn hình cần đăng nhập.
- **Trường hợp cần lưu ý** — Tab chưa hoàn thiện chỉ hiện khung trang. Màn riêng tư đưa người chưa đăng nhập về Đăng nhập.

### Sprint 2 – Trang chủ học tập

- **Đầu vào** — Thông tin tài khoản và danh sách môn.
- **Cách xử lý** — Hiển thị lời chào, tối đa ba môn và lối tắt học tập.
- **Cách demo và kết quả cần thấy** — Mở Trang chủ, chọn môn, thử lối tắt Gia sư và Trắc nghiệm.
- **Trường hợp cần lưu ý** — Tài khoản mới thấy trạng thái chưa có môn. Thống kê thật và thẻ ôn tập có ở Sprint 3.

### Sprint 3 – Theo dõi tiến độ học tập

- **Đầu vào** — Kết quả bài làm, lượt ôn thẻ và phiên học.
- **Cách xử lý** — Tổng hợp điểm, hoạt động bảy ngày gần nhất và tối đa năm chủ đề yếu.
- **Cách demo và kết quả cần thấy** — Đối chiếu điểm với bài vừa làm, chọn một chủ đề yếu và mở đúng bài ôn.
- **Trường hợp cần lưu ý** — Khi thiếu thời lượng, hiển thị chưa có dữ liệu. Số lượt làm bài không cho biết số phút học.

**Phối hợp với nhóm.** TV1 cung cấp luồng làm bài, TV4 phụ trách ôn thẻ. TV2 tổng hợp kết quả và hiển thị.

**Câu hỏi thường gặp.** Bảy ngày gần nhất có phải từ thứ Hai đến Chủ nhật không?

> Nếu hôm nay là thứ Tư, biểu đồ bắt đầu từ thứ Năm tuần trước và kết thúc hôm nay. Em đối chiếu một bài đã nộp với ngày trên biểu đồ.

**Nếu cô hỏi về kỹ thuật.** go_router điều hướng. Riverpod cập nhật giao diện khi dữ liệu thay đổi.

## TV3 – Quản lý môn học và tài liệu

### Sprint 1 – Quản lý môn và tải PDF

- **Đầu vào** — Tên môn, mô tả, màu và tệp PDF.
- **Cách xử lý** — Tạo môn, kiểm tra tệp, gửi lên máy chủ và theo dõi quá trình xử lý.
- **Cách demo và kết quả cần thấy** — Mở chi tiết môn, tải PDF, xem trạng thái rồi xóa tài liệu và môn thử nghiệm.
- **Trường hợp cần lưu ý** — Từ chối tệp sai định dạng hoặc quá 20 MB. Nếu xử lý thất bại, hiển thị nguyên nhân.

### Sprint 2 – Đọc và tra cứu giáo trình

- **Đầu vào** — Tài liệu và số trang từ trích dẫn.
- **Cách xử lý** — Kiểm tra quyền truy cập, tải tệp và mở đúng trang.
- **Cách demo và kết quả cần thấy** — Mở cùng PDF từ Thư viện và từ trích dẫn. Đối chiếu trang đầu, trang cuối và thử nút Hỏi AI.
- **Trường hợp cần lưu ý** — Nếu tệp đã xóa hoặc không thuộc tài khoản, báo không thể mở.

### Sprint 3 – Xem dữ liệu đã lưu khi mất mạng

- **Đầu vào** — Dữ liệu đã tải của tài khoản hiện tại.
- **Cách xử lý** — Đọc bản lưu trên máy và cập nhật khi có mạng.
- **Cách demo và kết quả cần thấy** — Mở danh sách môn, tắt mạng, xem lại rồi kết nối để cập nhật. Đổi tài khoản để kiểm tra cách ly.
- **Trường hợp cần lưu ý** — Nếu máy chưa lưu dữ liệu, báo tình trạng và cho thử lại. Hỏi AI vẫn cần mạng.

**Phối hợp với nhóm.** TV3 bàn giao danh sách tài liệu và trình đọc. TV4 dùng tài liệu đã sẵn sàng để hỏi đáp.

**Câu hỏi thường gặp.** Vì sao tải PDF thành công mà chưa hỏi AI được?

> Máy chủ đã nhận tệp nhưng còn phải đọc và chia nội dung để tìm kiếm. Em chỉ cho cô trạng thái của tệp và thời điểm tài liệu sẵn sàng.

**Nếu cô hỏi về kỹ thuật.** Drift lưu danh sách trên máy. Máy chủ xử lý PDF và báo trạng thái.

## TV4 – Trợ lý AI và ôn tập bằng thẻ ghi nhớ

### Sprint 1 – Chọn tài liệu và xem trích dẫn

- **Đầu vào** — Danh sách tài liệu và trích dẫn mẫu.
- **Cách xử lý** — Lọc tài liệu đã xử lý xong và hiển thị nguồn của đoạn trích.
- **Cách demo và kết quả cần thấy** — Dùng bản mẫu để chọn PDF, xem tên tệp, trang và đoạn trích. Kiểm tra số trang được chuyển đi khi bấm mở.
- **Trường hợp cần lưu ý** — Tài liệu đang xử lý chưa chọn được. Mở PDF thật thuộc Sprint 2.

### Sprint 2 – Hỏi đáp theo tài liệu

- **Đầu vào** — Câu hỏi, môn và tài liệu được chọn.
- **Cách xử lý** — Tìm đoạn liên quan, tạo câu trả lời và gắn nguồn từ giáo trình.
- **Cách demo và kết quả cần thấy** — Hỏi một câu có trong bài, kiểm tra nguồn, xem lại cuộc trò chuyện và đánh giá câu trả lời.
- **Trường hợp cần lưu ý** — Nếu thiếu căn cứ, báo chưa tìm thấy. Khi AI lỗi, giữ đoạn liên quan nếu có và cho thử lại.

### Sprint 3 – Tạo và ôn thẻ ghi nhớ

- **Đầu vào** — Tài liệu đã sẵn sàng, 1–20 thẻ và mức độ ghi nhớ.
- **Cách xử lý** — Tạo hai mặt thẻ, nhận đánh giá sau khi lật và tính lịch ôn tiếp theo.
- **Cách demo và kết quả cần thấy** — Lật thẻ, xem nguồn, chọn một trong bốn mức và kiểm tra lịch ôn được cập nhật.
- **Trường hợp cần lưu ý** — Nếu chưa có thẻ đến hạn, hiển thị trạng thái đã ôn xong.

**Phối hợp với nhóm.** TV4 xác định nguồn và chuyển số trang. TV3 mở PDF. TV2 hiển thị số thẻ đến hạn trên Trang chủ.

**Câu hỏi thường gặp.** Làm sao kiểm tra AI trả lời có căn cứ?

> Em mở đoạn trích, đối chiếu tên tệp, số trang và nội dung gốc. Sau đó em hỏi một câu ngoài giáo trình để kiểm tra ứng dụng có gắn nhầm nguồn không.

**Nếu cô hỏi về kỹ thuật.** RAG tìm đoạn liên quan trước khi AI trả lời. Lịch ôn phụ thuộc mức ghi nhớ người học chọn.

## Kịch bản demo chung trong 5–7 phút

Chuẩn bị một tài khoản đã có lịch sử học, một PDF có đoạn dễ kiểm chứng và một thẻ đến hạn. Chọn trước câu hỏi mà cả nhóm biết trang chứa đáp án.

1. **TV1** đăng nhập. **TV2** giới thiệu Trang chủ và mở Thư viện.
2. **TV3** tải một tệp mới để minh họa trạng thái xử lý. Chuyển sang giáo trình đã sẵn sàng để tiếp tục.
3. **TV4** hỏi về đoạn đã chọn và bấm vào nguồn. **TV3** đối chiếu trang trong PDF.
4. **TV1** làm bài ngắn và xem lại câu sai. **TV4** lật thẻ rồi chọn mức ghi nhớ.
5. **TV2** mở Tiến độ, đối chiếu kết quả và chọn chủ đề cần ôn. **TV1** kết thúc bằng đăng xuất.
