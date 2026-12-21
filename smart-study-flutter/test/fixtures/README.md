# Test Fixtures – Smart Study Flutter (Sprint 1)

Bộ JSON mẫu do **TV4** chuẩn hóa, đối chiếu trực tiếp với các Pydantic schema trong `smart-study-backend/app/schemas/`.

## Danh mục file & Hợp đồng dữ liệu

| File | Schema Backend | Người sử dụng | Ghi chú |
| :--- | :--- | :--- | :--- |
| `chat_response.json` | `ChatResponse` (`schemas/chat.py`) | **TV4** | Phản hồi RAG chuẩn kèm 2 `citations` từ `Giao_trinh_Java_OOP_PTIT.pdf` (Tr. 42) và `Slide_Chuong_4_Da_hinh.pdf` (Tr. 15) |
| `chat_response_fallback.json` | `ChatResponse` (`schemas/chat.py`) | **TV4** | Phản hồi khi `fallback = true` (mất kết nối/hết quota LLM nhưng vẫn giữ đoạn trích tham khảo) |
| `chat_sessions_response.json` | `list[ChatSessionResponse]` (`schemas/chat.py`) | **TV4** | Danh sách phiên hỏi đáp |
| `chat_messages_response.json` | `list[ChatMessageResponse]` (`schemas/chat.py`) | **TV4** | Lịch sử tin nhắn (`user` + `assistant`, có `citations` và `feedback`) |
| `flashcards_review_response.json` | `list[FlashcardResponse]` (`schemas/flashcard.py`) | **TV4** (và TV2 đọc số thẻ đến hạn) | 3 thẻ mẫu Java OOP đến hạn ôn tập SM-2 |
| `quiz_generate_response.json` | `QuizResponse` (`schemas/quiz.py`) | **TV1** | Bàn giao mẫu tạo bài 5 câu trắc nghiệm 4 lựa chọn |
| `quiz_submit_response.json` | `QuizSubmitResponse` (`schemas/quiz.py`) | **TV1** | Bàn giao mẫu nộp bài 4/5 = `80.0%` kèm giải thích và nguồn trang |
| `progress_summary_response.json` | `ProgressSummaryResponse` (`schemas/progress.py`) | **TV2** | Bàn giao mẫu tổng quan tiến độ học tập |

## Ghi chú khoảng trống API Backend (Backlog từ Sprint 1)

Các thay đổi backend dự kiến ở Sprint 1–3 (đã đối chiếu mã nguồn):
- **Sprint 1 (TV3)**: `delete_course()` (`app/api/courses.py`) chưa xóa file PDF vật lý; `delete_document()` (`app/services/documents/document_service.py`) đang nuốt `OSError`.
- **Sprint 2 (TV3)**: Cần bổ sung endpoint `GET /api/v1/documents/{id}/file` trả `FileResponse` (`application/pdf`).
- **Sprint 2 (TV4)**: `RAGService` / `ChromaVectorStore` cần ngưỡng lọc cosine `distance` & guard collection rỗng/`< top_k`; `LLMClient` cần retry/backoff nhẹ cho `429`/timeout.
- **Sprint 2 (TV1)**: `QuizService.generate_quiz()` cần lọc `DocumentStatus.READY` và chặn commit quiz rỗng (trả `503`).
- **Sprint 3 (TV4)**: `FlashcardService.generate_flashcards()` cần lọc `DocumentStatus.READY`.
- **Sprint 3 (TV2)**: `ProgressSummaryResponse` sẽ được mở rộng thêm `streak_days`, mảng hoạt động 7 ngày gần nhất và query param `timezone`.
