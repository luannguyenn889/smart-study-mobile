# Sprint 2 (Tuần 3–4): RAG Tutor (Citation) & Hệ Thống Quiz

## 1. Mục Tiêu Sprint
Hoàn thiện 2 tính năng AI cốt lõi của ứng dụng:
1. **RAG Tutor**: Hỏi đáp bám sát nội dung PDF đã upload, trả lời kèm **citation xác thực** (tên tài liệu, số trang, đoạn trích) và lưu lịch sử phiên chat.
2. **Quiz Engine**: Sinh bài trắc nghiệm 4 đáp án (1 đáp án đúng, giải thích, nguồn trang), làm bài trên Android, nộp bài, chấm điểm và xem lại đáp án.

---

## 2. Phân Công Chi Tiết Cho 4 Thành Viên

### TV1 – Backend Core & DevOps
- [ ] **Database & Alembic Migration (Đợt 2)**:
  - Thiết kế ORM models & migration cho `chat_sessions`, `chat_messages` (lưu JSON `citations` + `feedback`), `quizzes`, `questions`, `quiz_attempts`, `quiz_answers`.
- [ ] **Chat & Feedback API (`api/v1/chat.py`)**:
  - `POST /api/v1/chat`: xác thực quyền sở hữu `course_id`/`document_ids`, tạo hoặc nối tiếp `chat_session`, gọi `RAGService` của TV2, lưu câu hỏi & câu trả lời + citations vào DB.
  - `GET /api/v1/chat/sessions`, `GET /api/v1/chat/sessions/{id}/messages`.
  - `POST /api/v1/chat/messages/{id}/feedback` (lưu đánh giá `helpful` / `unhelpful` + ghi chú tùy chọn).
- [ ] **Quiz API (`api/v1/quizzes.py`)**:
  - `POST /api/v1/quizzes/generate`: gọi `QuizService` của TV2, lưu `quizzes` và `questions` vào DB.
  - `GET /api/v1/quizzes` (lọc theo `course_id`), `GET /api/v1/quizzes/{id}` (ẩn đáp án đúng khi đang làm bài nếu cần).
  - `POST /api/v1/quizzes/{id}/submit`: chấm điểm tự động, lưu `quiz_attempts` và `quiz_answers`, trả về chi tiết đúng/sai, giải thích và nguồn trang.

### TV2 – AI / RAG Pipeline Engineer
- [ ] **LLM Abstraction & Fallback (`services/llm/`)**:
  - Xây dựng `BaseLLMClient` hỗ trợ cấu hình qua `.env` cho **Ollama** và **API LLM** (Gemini / OpenAI).
  - Xử lý timeout, retry (backoff nhẹ) và trả về thông báo fallback an toàn khi LLM hết quota hoặc mất kết nối.
- [ ] **RAG Pipeline (`services/rag/`)**:
  - Preprocess câu hỏi → embed query bằng MiniLM → vector search (cosine distance `<=>` trên `pgvector`) có lọc bắt buộc theo `user_id` + `course_id` (và `document_ids` nếu user chọn).
  - Chọn Top-K chunks (có ngưỡng similarity tối thiểu; nếu không đủ ngữ cảnh thì yêu cầu LLM trả lời "không tìm thấy trong tài liệu").
  - Build prompt chỉ dẫn LLM trả lời bám ngữ cảnh, **không tự bịa số trang**.
  - Gắn `citations` 100% từ metadata của Top-K chunks: `[{ document_id, document_name, page, chunk_id, excerpt }]`.
- [ ] **Quiz Generation (`services/quiz/`)**:
  - Retrieval các chunks đa dạng trong môn/tài liệu → prompt ép LLM trả về **JSON có cấu trúc** (4 options A/B/C/D, `correct_option`, `explanation`, `topic`, `source_chunk_id`).
  - Map `source_chunk_id` sang `document_id` và `page_number` từ DB; validate JSON nghiêm ngặt (Pydantic) và retry nếu LLM trả sai format.
- [ ] **Đánh giá chất lượng Retrieval**:
  - Tạo bộ 15–20 câu hỏi mẫu trên tài liệu thật để kiểm tra tỷ lệ trả lời đúng nguồn trang.

### TV3 – Android Core & Management UI
- [ ] **Network & Repository tầng Chat + Quiz (`core/network`, `data/`)**:
  - Định nghĩa DTO & Retrofit interfaces cho `ChatApi` và `QuizApi`.
  - Xây dựng `ChatRepository` và `QuizRepository` theo chuẩn MVVM + Flow, xử lý mã lỗi fallback từ LLM (`503` / `429` / timeout).
- [ ] **Tích hợp điều hướng từ Môn học / Tài liệu**:
  - Từ màn hình Chi tiết môn học hoặc Tài liệu (`READY`), thêm nút hành động nhanh: **"Hỏi AI về môn/tài liệu này"** và **"Tạo Quiz"**.
  - Bộ chọn ngữ cảnh (chọn cả môn hoặc tick chọn cụ thể 1–nhiều file PDF đã `READY`).
- [ ] **Room Cache cơ bản**:
  - Lưu cache danh sách `chat_sessions` gần đây để mở lại nhanh.

### TV4 – Android AI Features & QA
- [ ] **Màn hình RAG Tutor (`feature/tutor/`)**:
  - Danh sách `chat_sessions` + tạo phiên chat mới theo môn/tài liệu.
  - Giao diện chat (bong bóng user & AI), hiển thị trạng thái đang suy nghĩ.
  - Hiển thị **Citation Chips** dưới mỗi câu trả lời AI (ví dụ: `Chuong1.pdf • Tr. 12`); nhấn vào chip mở **ModalBottomSheet** hiển thị đầy đủ tên tài liệu, số trang và đoạn trích (`excerpt`).
  - Thêm nút phản hồi (👍 / 👎) và dòng lưu ý ngắn (*"Câu trả lời AI dựa trên tài liệu đã tải lên, vui lòng đối chiếu nguồn trích dẫn"*).
- [ ] **Màn hình Quiz (`feature/quiz/`)**:
  - Màn hình cấu hình tạo Quiz (chọn môn/tài liệu, số câu 5/10/15, chủ đề tùy chọn).
  - Màn hình làm bài: hiển thị câu hỏi, 4 lựa chọn, thanh tiến độ câu, chuyển câu trước/sau, nút Nộp bài.
  - Màn hình Kết quả & Xem lại: hiển thị điểm số, tỷ lệ đúng, danh sách từng câu với đáp án đã chọn, đáp án đúng, giải thích và badge nguồn (`Tên file • Tr. X`).
- [ ] **Kiểm thử luồng AI & Fallback**:
  - Test kịch bản ngắt kết nối Ollama/API LLM → đảm bảo app hiện thông báo fallback rõ ràng, không crash.

---

## 3. API Contract Chốt Trong Sprint 2

### Response mẫu của `POST /api/v1/chat`
```json
{
  "session_id": "uuid",
  "message_id": "uuid",
  "answer": "Nội dung trả lời dựa trên giáo trình...",
  "citations": [
    {
      "document_id": "uuid",
      "document_name": "GiaiTich_Chuong2.pdf",
      "page": 14,
      "chunk_id": "uuid",
      "excerpt": "Đoạn trích nguyên văn từ chunk..."
    }
  ],
  "fallback": false
}
```

### Danh sách Endpoint Sprint 2
| Method | Endpoint | Mô tả |
| :--- | :--- | :--- |
| `POST` | `/api/v1/chat` | Gửi câu hỏi RAG, nhận câu trả lời + citations |
| `GET` | `/api/v1/chat/sessions` | Danh sách phiên chat của user |
| `GET` | `/api/v1/chat/sessions/{id}/messages` | Lịch sử tin nhắn trong phiên |
| `POST` | `/api/v1/chat/messages/{id}/feedback` | Gửi phản hồi chất lượng câu trả lời |
| `POST` | `/api/v1/quizzes/generate` | Sinh bộ câu hỏi trắc nghiệm từ tài liệu |
| `GET` | `/api/v1/quizzes/{id}` | Lấy nội dung bài quiz |
| `POST` | `/api/v1/quizzes/{id}/submit` | Nộp bài, chấm điểm và trả về giải thích + nguồn |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done)
- [ ] Hỏi câu hỏi có trong PDF trả lời chính xác kèm tên file + số trang khớp 100% metadata trong DB.
- [ ] Hỏi câu ngoài tài liệu trả lời rõ ràng là không tìm thấy trong giáo trình, không bịa đặt citation.
- [ ] Sinh quiz, làm bài, nộp bài, chấm điểm và xem lại giải thích chạy mượt từ đầu đến cuối trên Android.
- [ ] Tắt dịch vụ LLM không làm sập backend hay crash app Android; hiển thị thông báo fallback hợp lý.
