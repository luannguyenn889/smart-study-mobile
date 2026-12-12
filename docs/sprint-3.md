# Sprint 3 (Tuần 5–6): Progress Dashboard, Flashcards & Hoàn Thiện

## 1. Mục Tiêu Sprint
Hoàn thiện vòng khép kín của ứng dụng học tập cá nhân:
1. **Progress Dashboard**: Thống kê điểm quiz, tiến độ theo môn học và phát hiện chủ đề yếu cần ôn lại.
2. **Flashcards + Spaced Repetition**: Sinh thẻ ghi nhớ từ tài liệu và ôn tập theo 4 mức `Again / Hard / Good / Easy`.
3. **Hoàn thiện & Kiểm thử**: Tối ưu RAG, đồng bộ UI/UX Material 3, viết test tự động, kiểm thử trên điện thoại thật qua mạng LAN và chuẩn bị demo/báo cáo.

---

## 2. Phân Công Chi Tiết Cho 4 Thành Viên

### TV1 – Backend Core & DevOps
- [ ] **Database & Alembic Migration (Đợt 3)**:
  - Thiết kế ORM models & migration cho `flashcards`, `flashcard_reviews`, `study_sessions`.
- [ ] **Progress Summary API (`services/progress/`, `api/v1/progress.py`)**:
  - `GET /api/v1/progress/summary`: tổng hợp tổng số môn, số tài liệu `READY`, điểm trung bình quiz, lịch sử điểm gần nhất, tiến độ từng môn, và top **chủ đề yếu** (tổng hợp từ các câu trả lời sai trong `quiz_answers`).
  - Ghi nhận `study_sessions` khi user hoàn thành quiz hoặc phiên ôn tập flashcard.
- [ ] **Flashcards API (`api/v1/flashcards.py`)**:
  - `POST /api/v1/flashcards/generate`: gọi service sinh thẻ của TV2 và lưu DB.
  - `GET /api/v1/flashcards/review`: trả về danh sách thẻ đến hạn ôn (`next_review_at <= now()`, lọc tùy chọn theo `course_id`).
  - `POST /api/v1/flashcards/{id}/review`: nhận rating (`again` / `hard` / `good` / `easy`), gọi thuật toán lặp lại ngắt quãng của TV2 và lưu lịch sử review.
- [ ] **Backend Test Suite & Đóng gói**:
  - Viết `pytest` cho luồng Auth, Ownership, Upload/Delete cascade, Quiz scoring, Progress summary.
  - Viết hướng dẫn chạy nhanh backend (`backend/README.md`) qua mạng LAN cho cả nhóm.

### TV2 – AI / RAG Pipeline Engineer
- [ ] **Flashcards Generation (`services/flashcards/generator.py`)**:
  - Retrieve chunks quan trọng từ tài liệu → gọi LLM sinh cặp `front` (khái niệm/câu hỏi ngắn) và `back` (định nghĩa/giải thích súc tích), gắn nguồn `document_id` + `page_number`.
- [ ] **Spaced Repetition Engine (`services/flashcards/scheduler.py`)**:
  - Triển khai thuật toán SM-2 rút gọn với 4 mức đánh giá:
    - `Again`: reset interval (ôn lại sớm, VD: 10 phút / 1 ngày), giảm ease factor.
    - `Hard`: tăng nhẹ interval (~1.2x).
    - `Good`: tăng chuẩn theo ease factor.
    - `Easy`: tăng mạnh hơn (~1.3x bonus).
  - Viết unit test cho toàn bộ nhánh chuyển trạng thái của scheduler.
- [ ] **Tối ưu chất lượng RAG & Quiz**:
  - Tinh chỉnh `chunk_size`, `chunk_overlap`, `top_k` và prompt tiếng Việt/Anh dựa trên kết quả test từ Sprint 2.
  - Kiểm tra và tối ưu latency cho truy vấn `pgvector` (index HNSW/IVFFlat).

### TV3 – Android Core & Management UI
- [ ] **Dashboard & Progress (`feature/dashboard/`, `feature/progress/`)**:
  - Màn hình Home/Dashboard: tổng quan nhanh (thẻ thống kê điểm TB, số thẻ cần ôn hôm nay, truy cập nhanh các môn gần đây).
  - Màn hình Progress: tiến độ theo từng môn (progress bar), biểu đồ/danh sách lịch sử điểm quiz, danh sách **Chủ đề yếu** có nút bấm nhanh sang ôn tập/tạo quiz lại.
- [ ] **Tầng Data cho Progress & Flashcards**:
  - Định nghĩa DTO, `ProgressApi`, `FlashcardApi`, `ProgressRepository`, `FlashcardRepository`.
- [ ] **Offline/Cache nhẹ & Ổn định mạng**:
  - Hoàn thiện Room cache cho danh sách môn học & tóm tắt tiến độ để hiển thị tức thì khi mở app.
  - Rà soát xử lý lỗi mất mạng, timeout, refresh token hết hạn (tự điều hướng về màn hình Login sạch sẽ).

### TV4 – Android AI Features & QA
- [ ] **Màn hình Flashcards (`feature/flashcards/`)**:
  - Màn hình chọn môn/tài liệu để sinh flashcard mới & xem số thẻ đến hạn ôn.
  - Màn hình ôn tập (Review): thẻ lật 3D/fade (`front` ↔ `back`), hiển thị nguồn trang ở mặt sau, 4 nút đánh giá `Again / Hard / Good / Easy` kèm gợi ý thời gian ôn kế tiếp.
  - Màn hình hoàn thành phiên ôn tập.
- [ ] **UI Polish toàn app**:
  - Rà soát đồng nhất khoảng cách, font chữ, Dark/Light mode (Material 3), Empty/Loading/Error states trên tất cả các màn hình.
- [ ] **Kiểm thử tổng thể & Demo**:
  - Viết Unit test cho các ViewModel chính (Auth, Tutor, Quiz, Flashcards).
  - Test end-to-end trên **điện thoại Android thật** kết nối backend qua **IP LAN**.
  - Chuẩn bị kịch bản demo (file PDF mẫu, câu hỏi mẫu, luồng Quiz & Flashcards) và tài liệu báo cáo cuối kỳ.

---

## 3. API Contract Chốt Trong Sprint 3
| Method | Endpoint | Mô tả |
| :--- | :--- | :--- |
| `GET` | `/api/v1/progress/summary` | Tổng hợp điểm quiz, tiến độ môn, chủ đề yếu |
| `POST` | `/api/v1/flashcards/generate` | Sinh bộ flashcard từ môn/tài liệu |
| `GET` | `/api/v1/flashcards/review` | Lấy danh sách flashcard đến hạn ôn tập |
| `POST` | `/api/v1/flashcards/{id}/review` | Ghi nhận đánh giá `again`/`hard`/`good`/`easy` và tính lịch ôn kế tiếp |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Release MVP)
- [ ] Toàn bộ 6 tính năng MVP (Auth, Courses/PDF, RAG Tutor, Quiz, Progress Dashboard, Flashcards) hoạt động trơn tru trên Emulator và điện thoại thật qua IP LAN.
- [ ] Bộ test Backend (`pytest`) và Android Unit Test pass 100%.
- [ ] Không còn lỗi crash, không lộ API key trong APK/source Android, phân quyền user chặt chẽ.
- [ ] Kịch bản demo chạy trọn vẹn trong 5–7 phút và hoàn tất tài liệu báo cáo.
