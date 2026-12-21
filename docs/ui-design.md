# Thiết Kế Giao Diện (UI/UX) – Smart Study Mobile

Chi tiết môn học thuộc Sprint 1. Định tuyến, quyền truy cập và thời điểm mở từng lối tắt theo [bảng điều hướng](./sprint-1.md#6-điều-hướng-và-mốc-bàn-giao).

## 1. Tổng Quan 9 Cụm Màn Hình Thiết Kế (MVP Baseline)

> [!NOTE]
> Bộ 9 màn hình dưới đây là **khung chuẩn MVP** (Baseline). Trong quá trình phát triển, mỗi cụm có thể mở rộng thành nhiều màn hình con (VD: *Login / Register / Quên mật khẩu*, *Quiz Hub / Play / Result*, *Sessions / Chat*...) qua **Nested Feature Routing** nội bộ theo đúng Feature Domain của thành viên phụ trách (chi tiết tại [README.md](./README.md)).

![Smart Study UI Screens Overview](./assets/ui-screens-overview.png)

---

## 2. Ánh Xạ Cụm Màn Hình → Feature Domain, API Backend & Phân Công Sprint

| STT | Cụm màn hình | Mô tả chính (gồm màn con mở rộng) | Module Flutter (`smart-study-flutter/lib/`) | API Backend (`smart-study-backend/`) | Sprint & Phụ trách |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | **Onboarding / Welcome** | Giới thiệu ứng dụng (*"Học thông minh hơn mỗi ngày"*), nút **Bắt đầu học →** và **Đăng nhập** | `features/auth` | `POST /auth/register`, `POST /auth/login`, `POST /auth/refresh`, `GET /auth/me` | Sprint 1 – **TV1** |
| **2** | **Trang chủ (Home / Dashboard)** | Lời chào, tiến độ 7 ngày gần nhất, banner gọi nhanh **AI Gia sư**, mục **Tiếp tục học** theo môn, **Ôn tập hôm nay** (Quiz nhanh & Flashcards) | `features/dashboard` | `GET /courses`, `GET /progress/summary`, `GET /flashcards/review` | Sprint 2 (môn học, Tutor, Quiz) và Sprint 3 (thống kê, Flashcards) – **TV2** |
| **3** | **Thư viện của tôi (Courses & PDF)** | Tìm kiếm, lọc loại tài liệu, danh sách và chi tiết **Môn học**, tạo, sửa, xóa môn, **Tài liệu gần đây** kèm badge trạng thái (`Đã tải lên` / `Đang phân tích` / `Đã phân tích` / `Thất bại`), nút **+ Thêm tài liệu** | `features/courses`, `features/documents` | `GET/POST /courses`, `GET/PATCH/DELETE /courses/{id}`, `POST /documents/upload`, `GET /documents`, `GET /documents/{id}/status`, `DELETE /documents/{id}` | Sprint 1 – **TV3** |
| **4** | **AI Gia sư (RAG Tutor)** | Hội thoại theo ngữ cảnh môn học, câu trả lời kèm thẻ **Citation** (`Tên file • Trang X`), nút gợi ý nhanh và ô nhập câu hỏi | `features/tutor` | `POST /chat`, `GET /chat/sessions`, `GET /chat/sessions/{id}/messages`, `POST /chat/messages/{id}/feedback` | Sprint 2 – **TV4** |
| **5** | **Xem tài liệu (PDF Reader)** | Xem nội dung tài liệu theo trang, highlight đoạn trích dẫn từ citation, thanh thao tác nhanh: **Hỏi AI / Tóm tắt / Tạo Quiz** | `features/reader` | `GET /documents/{id}/status`, `GET /documents/{id}/file`, liên kết `citations[].page` | Sprint 2 – **TV3** |
| **6** | **Luyện tập (Quiz)** | Trắc nghiệm 4 đáp án, đồng hồ đếm thời gian, thanh tiến độ câu hỏi, nộp bài & xem giải thích nguồn trang | `features/quiz` | `POST /quizzes/generate`, `GET /quizzes`, `GET /quizzes/{id}`, `POST /quizzes/{id}/submit` | Sprint 2 – **TV1** |
| **7** | **Flashcards** | Lật thẻ ghi nhớ (*Chạm để xem đáp án*) kèm 4 nút Spaced Repetition: **Chưa nhớ / Khó / Gần nhớ / Rất dễ** (`again` / `hard` / `good` / `easy`) | `features/flashcards` | `POST /flashcards/generate`, `GET /flashcards/review`, `POST /flashcards/{id}/review` | Sprint 3 – **TV4** |
| **8** | **Tiến độ học tập (Progress)** | Thẻ chỉ số (Chuỗi ngày, Điểm TB Quiz, Số bài), biểu đồ thời gian học 7 ngày gần nhất, mục **Kiến thức cần cải thiện** (chủ đề yếu) | `features/progress` | `GET /progress/summary` | Sprint 3 – **TV2** |
| **9** | **Cá nhân (Profile & Settings)** | Thông tin tài khoản, tổng giờ học / số tài liệu / streak, cài đặt (Mục tiêu học tập, Nhắc nhở, Giao diện, Ngôn ngữ, Đăng xuất) | `features/profile` | `GET /auth/me` | Sprint 1 (đăng xuất), Sprint 3 (hồ sơ đầy đủ) – **TV1** |

---

## 3. Chi Tiết 9 Màn Hình Độ Phân Giải Cao (`756×1344` PNG)

| 01. Onboarding | 02. Home / Dashboard | 03. Thư viện của tôi |
| :---: | :---: | :---: |
| ![01 Onboarding](./assets/screens/01-onboarding.png) | ![02 Home Dashboard](./assets/screens/02-home-dashboard.png) | ![03 Library Courses](./assets/screens/03-library-courses.png) |

| 04. AI Gia sư (RAG Tutor) | 05. Xem tài liệu (PDF Reader) | 06. Luyện tập (Quiz) |
| :---: | :---: | :---: |
| ![04 AI Tutor Chat](./assets/screens/04-ai-tutor-chat.png) | ![05 PDF Reader](./assets/screens/05-pdf-reader.png) | ![06 Quiz Practice](./assets/screens/06-quiz-practice.png) |

| 07. Flashcards | 08. Tiến độ học tập | 09. Cá nhân |
| :---: | :---: | :---: |
| ![07 Flashcards](./assets/screens/07-flashcards.png) | ![08 Progress Analytics](./assets/screens/08-progress-analytics.png) | ![09 Profile Settings](./assets/screens/09-profile-settings.png) |

---

## 4. Quy Ước Design System (Material 3 – `lib/core/designsystem`)
- **Màu chủ đạo (Primary)**: Xanh dương học thuật (`#0B63CE` / `#1976D2`) trên nền sáng sạch (`#F7F9FC`, thẻ trắng `#FFFFFF` bo góc `16`).
- **Màu trạng thái & Spaced Repetition**:
  - `Chưa nhớ (Again)` / Lỗi: Đỏ nhạt (`#FEE2E2` / `#DC2626`)
  - `Khó (Hard)` / Đang xử lý: Vàng cam nhạt (`#FEF3C7` / `#D97706`)
  - `Gần nhớ (Good)`: Xanh dương nhạt (`#DBEAFE` / `#2563EB`)
  - `Rất dễ (Easy)` / Đã phân tích (`READY`): Xanh lá nhạt (`#DCFCE7` / `#16A34A`)
- **Bottom `NavigationBar` (5 tab)**: `Home` · `Thư viện` · `Luyện tập` · `Tiến độ` · `Cá nhân`.
