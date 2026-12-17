# Sprint 2 (Tuần 3–4): RAG Tutor (Citation), PDF Reader, Quiz Engine & Home Dashboard

## 1. Mục Tiêu Sprint
Hoàn thiện toàn bộ **luồng học tập AI cốt lõi** trên Frontend Android Jetpack Compose (theo chuẩn MVVM + Nested NavGraph), đồng thời **vá triệt để các lỗi/thiếu sót lõi Backend RAG, Quiz và PDF** liên quan trực tiếp tới từng màn hình:
1. **AI Gia sư (RAG Tutor)**: Hỏi đáp bám sát tài liệu PDF đã `READY`, lọc ngưỡng tương đồng để không bịa citation, hiển thị **Citation Chips** mở BottomSheet đoạn trích, đánh giá 👍/👎 và xử lý Fallback an toàn.
2. **Xem tài liệu (PDF Reader)**: Tải file PDF từ server và mở đúng số trang từ Citation/Thư viện, highlight trích dẫn, thanh thao tác nhanh **Hỏi AI / Tóm tắt / Tạo Quiz**.
3. **Luyện tập (Quiz Engine)**: Tạo bài trắc nghiệm (chặn tạo quiz rỗng khi LLM lỗi), làm bài 1 câu/màn hình, nộp bài, chấm điểm và xem lại giải thích kèm nguồn trang.
4. **Trang chủ (Home Dashboard)**: Dựng hoàn chỉnh giao diện trang chủ nối danh sách môn học thật & lối tắt 1 chạm tới các tính năng AI.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM + Vá Lõi Backend (4 Thành Viên)

### TV1 – Account & Quiz Domain (`feature/quiz`) + Vá Lỗi Quiz Backend
- [ ] **Vá lỗi Quiz Service (`smart-study-backend/app/services/quiz/quiz_service.py`)**:
  - Khi `topic` là `None`, lọc bắt buộc `Document.status == DocumentStatus.READY` (và lấy chunk phân bố đều thay vì chỉ lấy các chunk đầu).
  - Kiểm tra số câu hỏi hợp lệ sau khi parse JSON LLM (`len(options) == 4`): nếu bằng `0`, **không commit `Quiz` rỗng** vào DB mà raise `503 Service Unavailable` để Android hiện nút thử lại.
- [ ] **Data Layer (`feature/quiz`)**:
  - Implement `QuizApi` & `QuizRepositoryImpl` (`POST /quizzes/generate`, `GET /quizzes`, `GET /quizzes/{id}`, `POST /quizzes/{id}/submit`), xử lý lỗi `503`/timeout.
- [ ] **ViewModel Layer**:
  - `QuizConfigViewModel` (`QuizConfigUiState`, `QuizConfigUiEvent`): chọn môn/tài liệu qua `CourseDocumentPickerSheet`, số câu từ `1–20` (gợi ý `5/10/15`), chủ đề tùy chọn, xem lịch sử quiz.
  - `QuizPlayViewModel` (`QuizPlayUiState`, `QuizPlayUiEvent`): quản lý câu hỏi hiện tại (`SavedStateHandle`), bộ đếm thời gian, đáp án đã chọn.
  - `QuizResultViewModel`: hiển thị điểm số, tỷ lệ đúng, giải thích từng câu + nguồn trang.
- [ ] **Compose View & Nested Nav (`QuizNavGraph.kt`)**:
  - `QuizHubRoute/Screen` (danh sách quiz + cấu hình tạo mới), `QuizPlayRoute/Screen` (1 câu/màn hình, thanh tiến độ, radio card `fillMaxWidth`, Câu trước/Tiếp theo/Nộp bài), `QuizResultRoute/Screen` (đúng/sai, giải thích, `CitationChip` nhảy sang PDF Reader). Tự mở rộng thêm màn con trong `QuizNavGraph.kt` nếu phát sinh.

### TV2 – Dashboard & Analytics Domain (`feature/dashboard`)
- [ ] **Data & ViewModel Layer**:
  - `DashboardRepository` (Sprint 2 nối `GET /courses` thật + dữ liệu thống kê tạm/mặc định chờ `GET /progress/summary` ở Sprint 3).
  - `DashboardViewModel` (`DashboardUiState` `@Immutable`, `DashboardUiEvent` điều hướng 1 chạm).
- [ ] **Compose View & Nested Nav (`DashboardNavGraph.kt`)**:
  - `DashboardRoute/Screen` tuân thủ bố cục tối đa 3 khối ưu tiên của [design-rule.md](./design-rule.md):
    1. Lời chào & Card tiến độ tuần.
    2. Banner gọi nhanh **AI Gia sư**.
    3. **Tiếp tục học** (tối đa 3 môn gần nhất + nút *Xem tất cả*) & **Ôn tập hôm nay** (Quiz nhanh / Flashcards).
  - Đảm bảo đủ 4 trạng thái (`LoadingSkeleton`, `Empty`, `ErrorRetry`, `Success`) và `contentPadding` tránh bị Bottom Bar che.

### TV3 – Library & Reader Domain (`feature/reader`) + Endpoint PDF File
- [ ] **Bổ sung Endpoint tải file PDF (`smart-study-backend/app/api/documents.py`)**:
  - Thêm `GET /api/v1/documents/{document_id}/file` (kiểm tra `current_user.id`, kiểm tra file tồn tại, trả `FileResponse` `application/pdf`) để app Android tải và render trang PDF thực tế.
- [ ] **Data & ViewModel Layer (`feature/reader`)**:
  - `PdfReaderRepository`: tải/cache file PDF vào app cache dir, cung cấp trang PDF dạng bitmap qua Android `PdfRenderer` theo `pageIndex`.
  - `PdfReaderViewModel` (`PdfReaderUiState`: `currentPage`, `totalPages`, `highlightExcerpt`, `isLoading`, `error`; nhận `documentId`, `initialPage`, `excerpt` từ Navigation Route).
- [ ] **Compose View & Nested Nav (`LibraryNavGraph.kt`)**:
  - `PdfReaderRoute/Screen`: hiển thị trang PDF thoáng (`16dp` padding), hỗ trợ chuyển trang / zoom, banner/highlight đoạn trích dẫn từ Citation, thanh thao tác nổi ở đáy màn hình (**Hỏi AI / Tóm tắt / Tạo Quiz**) trong vùng ngón cái truyền `courseId` + `documentId` + `page` sang Tutor/Quiz.

### TV4 – AI Interactive Domain (`feature/tutor`) + Vá Lõi RAG Core & LLM Client
- [ ] **Vá lõi RAG & LLM Client (`smart-study-backend/`)**:
  - **[rag_service.py](file:///D:/smart-study-mobile/smart-study-backend/app/services/rag/rag_service.py) & [vector_store.py](file:///D:/smart-study-mobile/smart-study-backend/app/core/vector_store.py)**: thêm ngưỡng lọc cosine `distance` (`similarity threshold`) để câu hỏi ngoài tài liệu không trả về chunk/citation sai lệch; bảo vệ trường hợp `collection.count() == 0` hoặc số phần tử ít hơn `top_k`.
  - **[llm_client.py](file:///D:/smart-study-mobile/smart-study-backend/app/services/rag/llm_client.py)**: bổ sung retry với backoff nhẹ khi gặp `429` hoặc timeout tạm thời trước khi chuyển sang `LLMError` fallback.
- [ ] **Data & ViewModel Layer (`feature/tutor`)**:
  - Implement `ChatApi` & `ChatRepositoryImpl` (`POST /chat`, `GET /chat/sessions`, `GET /chat/sessions/{id}/messages`, `POST /chat/messages/{id}/feedback`), kết hợp Room cache cho `chat_sessions`.
  - `TutorSessionsViewModel` & `TutorChatViewModel` (`TutorUiState` `@Immutable`, `TutorUiEvent` qua `Channel`): quản lý ngữ cảnh môn/tài liệu (`CourseDocumentPickerSheet`), gửi câu hỏi, trạng thái đang suy nghĩ, feedback 👍/👎, xử lý `fallback = true` / lỗi mạng.
- [ ] **Compose View & Nested Nav (`TutorNavGraph.kt`)**:
  - `TutorSessionsRoute/Screen` (danh sách phiên chat + nút tạo phiên mới) & `TutorChatRoute/Screen` (bong bóng User & AI với `LazyColumn(key = { it.id })`, gợi ý câu hỏi nhanh, `imePadding()`, khối **Citation Chips** mở `CitationBottomSheet` + nút **"Mở trang PDF"** nhảy tới `PdfReader`, dòng lưu ý AI và thẻ **Fallback** kèm nút Thử lại).

---

## 3. API Backend Sử Dụng Trong Sprint 2
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/chat` | TV4 (`feature/tutor` + vá ngưỡng RAG & retry LLM) |
| `GET` | `/api/v1/chat/sessions` | TV4 (`feature/tutor`) |
| `GET` | `/api/v1/chat/sessions/{id}/messages` | TV4 (`feature/tutor`) |
| `POST` | `/api/v1/chat/messages/{id}/feedback` | TV4 (`feature/tutor`) |
| `GET` | `/api/v1/documents/{id}/file` *(bổ sung mới)* | TV3 (`feature/reader`) |
| `POST` | `/api/v1/quizzes/generate` | TV1 (`feature/quiz` + vá lọc `READY` & chặn Quiz rỗng) |
| `GET` | `/api/v1/quizzes` | TV1 (`feature/quiz`) |
| `GET` | `/api/v1/quizzes/{id}` | TV1 (`feature/quiz`) |
| `POST` | `/api/v1/quizzes/{id}/submit` | TV1 (`feature/quiz`) |
| `GET` | `/api/v1/courses` | TV2 (`feature/dashboard`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Sprint 2)
- [ ] Hỏi câu có trong PDF trên màn `Tutor` nhận câu trả lời kèm `Citation Chips`, bấm mở BottomSheet xem đoạn trích và nhảy thẳng tới đúng số trang ở `PDF Reader`.
- [ ] Hỏi câu ngoài tài liệu trả lời rõ không tìm thấy trong giáo trình, không gắn nhầm citation nhờ ngưỡng lọc `distance`.
- [ ] Ngắt kết nối LLM/Gemini không làm crash app; `Tutor` hiển thị thông báo fallback rõ ràng và giữ nguyên đoạn trích tìm được; `Quiz` không sinh bài 0 câu và hiển thị nút thử lại hợp lý.
- [ ] Tạo Quiz, làm bài (1 câu/màn hình), nộp bài, xem điểm & giải thích nguồn trang chạy trọn vẹn theo chuẩn MVVM + Nested NavGraph; quỹ buffer ~15–20% cuối Sprint xử lý tốt màn con phát sinh (nếu có).

## 5. Kiểm thử và nghiệm thu bổ sung
- [ ] Tạo phiên, xem lại lịch sử và gửi helpful/unhelpful; kiểm tra cách ly giữa hai tài khoản.
- [ ] Kiểm thử số câu quiz 1 và 20, đầu vào ngoài phạm vi, tài liệu chưa READY và lỗi LLM; kiểm tra điểm, giải thích và nguồn.
- [ ] Kiểm tra cảnh báo AI chỉ mang tính tham khảo, bốn trạng thái UI, mất mạng và hết phiên; viết test cho thay đổi backend và ViewModel trong sprint.
- [ ] Xác minh endpoint PDF và hợp đồng API trước khi tích hợp; theo dõi và phân công phần backend còn thiếu.

