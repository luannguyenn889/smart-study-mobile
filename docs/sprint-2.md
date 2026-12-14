# Sprint 2 (Tuần 3–4): RAG Tutor (Citation), PDF Reader, Quiz Engine & Home Dashboard

## 1. Mục Tiêu Sprint
Hoàn thiện toàn bộ **luồng học tập AI cốt lõi** trên Frontend Android Jetpack Compose (theo chuẩn MVVM), kết nối trực tiếp với API RAG & Quiz của `smart-study-backend/`:
1. **AI Gia sư (RAG Tutor)**: Hỏi đáp bám sát tài liệu PDF đã `READY`, hiển thị **Citation Chips** mở BottomSheet đoạn trích, đánh giá 👍/👎 và xử lý Fallback an toàn.
2. **Xem tài liệu (PDF Reader)**: Mở đúng số trang từ Citation/Thư viện, highlight trích dẫn, thanh thao tác nhanh **Hỏi AI / Tóm tắt / Tạo Quiz**.
3. **Luyện tập (Quiz Engine)**: Tạo bài trắc nghiệm, làm bài 1 câu/màn hình, nộp bài, chấm điểm và xem lại giải thích kèm nguồn trang.
4. **Trang chủ (Home Dashboard)**: Dựng hoàn chỉnh giao diện trang chủ nối danh sách môn học thật & lối tắt 1 chạm tới các tính năng AI.

---

## 2. Phân Công Chi Tiết Theo Mô Hình MVVM (4 Thành Viên)

### TV1 – Màn 06: Luyện tập – Quiz Engine (`feature/quiz` theo MVVM)
- [ ] **Data Layer**:
  - Implement `QuizApi` & `QuizRepositoryImpl` (`POST /quizzes/generate`, `GET /quizzes`, `GET /quizzes/{id}`, `POST /quizzes/{id}/submit`), xử lý lỗi `503`/timeout khi LLM sinh câu hỏi.
- [ ] **ViewModel Layer**:
  - `QuizConfigViewModel` (`QuizConfigUiState`, `QuizConfigUiEvent`): chọn môn/tài liệu qua `CourseDocumentPickerSheet`, số câu (`5/10/15`), chủ đề tùy chọn, xem lịch sử quiz đã tạo.
  - `QuizPlayViewModel` (`QuizPlayUiState`, `QuizPlayUiEvent`): quản lý câu hỏi hiện tại (`rememberSaveable` / `SavedStateHandle`), bộ đếm thời gian, đáp án đã chọn, điều hướng sang kết quả.
  - `QuizResultViewModel`: hiển thị điểm số, tỷ lệ đúng, giải thích từng câu + badge nguồn trang.
- [ ] **Compose View Layer**:
  - `QuizHubRoute` / `QuizHubScreen` (danh sách quiz + nút tạo mới).
  - `QuizPlayRoute` / `QuizPlayScreen` (1 câu hỏi/màn hình, thanh tiến độ câu, radio card bấm toàn chiều ngang `fillMaxWidth`, nút Câu trước/Tiếp theo/Nộp bài).
  - `QuizResultRoute` / `QuizResultScreen` (hiển thị đúng/sai, giải thích và `CitationChip` bấm nhảy sang PDF Reader).

### TV2 – Màn 02: Trang chủ – Home Dashboard (`feature/dashboard` theo MVVM)
- [ ] **Data & ViewModel Layer**:
  - `DashboardRepository` (Sprint 2 nối `GET /courses` thật + dữ liệu thống kê tạm/mặc định chờ `GET /progress/summary` ở Sprint 3).
  - `DashboardViewModel` (`DashboardUiState` `@Immutable`, `DashboardUiEvent` điều hướng 1 chạm).
- [ ] **Compose View Layer**:
  - `DashboardRoute` / `DashboardScreen` tuân thủ bố cục tối đa 3 khối ưu tiên của [design-rule.md](./design-rule.md):
    1. Lời chào & Card tiến độ tuần.
    2. Banner gọi nhanh **AI Gia sư**.
    3. **Tiếp tục học** (tối đa 3 môn gần nhất + nút *Xem tất cả*) & **Ôn tập hôm nay** (Quiz nhanh / Flashcards).
  - Đảm bảo đủ 4 trạng thái (`LoadingSkeleton`, `Empty`, `ErrorRetry`, `Success`) và `contentPadding` tránh bị Bottom Bar che.

### TV3 – Màn 05: Xem tài liệu – PDF Reader (`feature/reader` theo MVVM)
- [ ] **Backend & Data hỗ trợ nhỏ cho PDF Reader**:
  - Bổ sung endpoint `GET /api/v1/documents/{document_id}/file` trong [documents.py](file:///D:/smart-study-mobile/smart-study-backend/app/api/documents.py) (kiểm tra `current_user.id`, trả `FileResponse`) để app Android tải và render trang PDF thực tế bằng `PdfRenderer`.
  - `PdfReaderRepository`: tải/cache file PDF vào app cache dir, cung cấp trang PDF dạng bitmap theo `pageIndex`.
- [ ] **ViewModel Layer**:
  - `PdfReaderViewModel` (`PdfReaderUiState`: `currentPage`, `totalPages`, `highlightExcerpt`, `isLoading`, `error`; nhận `documentId`, `initialPage`, `excerpt` từ Navigation Route).
- [ ] **Compose View Layer**:
  - `PdfReaderRoute` / `PdfReaderScreen`: hiển thị trang PDF thoáng (`16dp` padding), hỗ trợ chuyển trang / zoom, banner/highlight đoạn trích dẫn từ Citation, thanh thao tác nổi ở đáy màn hình (**Hỏi AI / Tóm tắt / Tạo Quiz**) trong vùng ngón cái truyền `courseId` + `documentId` + `page` sang Tutor/Quiz.

### TV4 – Màn 04: AI Gia sư – RAG Tutor (`feature/tutor` theo MVVM)
- [ ] **Data Layer**:
  - Implement `ChatApi` & `ChatRepositoryImpl` (`POST /chat`, `GET /chat/sessions`, `GET /chat/sessions/{id}/messages`, `POST /chat/messages/{id}/feedback`), kết hợp Room cache cho danh sách `chat_sessions`.
- [ ] **ViewModel Layer**:
  - `TutorSessionsViewModel` & `TutorChatViewModel` (`TutorUiState` `@Immutable`, `TutorUiEvent` qua `Channel`): quản lý ngữ cảnh môn/tài liệu đã chọn (`CourseDocumentPickerSheet`), gửi câu hỏi, trạng thái đang suy nghĩ, gửi feedback 👍/👎, xử lý `fallback = true` / lỗi mạng.
- [ ] **Compose View Layer**:
  - `TutorSessionsRoute` / `TutorSessionsScreen` (danh sách phiên chat + nút tạo phiên mới).
  - `TutorChatRoute` / `TutorChatScreen`: bong bóng User & AI (`LazyColumn` với `key = { it.id }`), gợi ý câu hỏi nhanh, ô nhập chat có `imePadding()`, khối **Citation Chips** tách riêng dưới câu trả lời AI → nhấn mở `CitationBottomSheet` xem `excerpt` + nút **"Mở trang PDF"** điều hướng tới Màn 05 (`PdfReader`).
  - Hiển thị dòng lưu ý về độ chính xác AI và thẻ **Fallback** kèm nút Thử lại + các đoạn trích tham khảo khi LLM lỗi.

---

## 3. API Backend Sử Dụng Trong Sprint 2
| Method | Endpoint | Sử dụng bởi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/chat` | TV4 (`feature/tutor`) |
| `GET` | `/api/v1/chat/sessions` | TV4 (`feature/tutor`) |
| `GET` | `/api/v1/chat/sessions/{id}/messages` | TV4 (`feature/tutor`) |
| `POST` | `/api/v1/chat/messages/{id}/feedback` | TV4 (`feature/tutor`) |
| `GET` | `/api/v1/documents/{id}/file` *(bổ sung nhẹ)* | TV3 (`feature/reader`) |
| `POST` | `/api/v1/quizzes/generate` | TV1 (`feature/quiz`) |
| `GET` | `/api/v1/quizzes` | TV1 (`feature/quiz`) |
| `GET` | `/api/v1/quizzes/{id}` | TV1 (`feature/quiz`) |
| `POST` | `/api/v1/quizzes/{id}/submit` | TV1 (`feature/quiz`) |
| `GET` | `/api/v1/courses` | TV2 (`feature/dashboard`) |

---

## 4. Tiêu Chí Hoàn Thành (Definition of Done – Sprint 2)
- [ ] Hỏi câu có trong PDF trên màn `Tutor` nhận câu trả lời kèm `Citation Chips`, bấm mở BottomSheet xem đoạn trích và nhảy thẳng tới đúng số trang ở `PDF Reader`.
- [ ] Ngắt kết nối LLM/Gemini không làm crash app; `Tutor` hiển thị thông báo fallback rõ ràng và giữ nguyên đoạn trích tìm được; `Quiz` hiển thị nút thử lại hợp lý.
- [ ] Tạo Quiz, làm bài (1 câu/màn hình), nộp bài, xem điểm & giải thích nguồn trang chạy trọn vẹn trên Android theo chuẩn MVVM.
- [ ] `Home Dashboard` hiển thị danh sách môn đang học và điều hướng ≤ 2 chạm tới `Tutor`, `Quiz`, `Thư viện`.
