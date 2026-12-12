# Phân Tích & Thiết Kế Cơ Sở Dữ Liệu – Smart Study

## 1. Kiến Trúc Lưu Trữ Hybrid (PostgreSQL + ChromaDB)

Hệ thống tách biệt rõ **dữ liệu quan hệ có cấu trúc** và **dữ liệu vector cho RAG**:

| Thành phần | Công nghệ | Dữ liệu lưu trữ | Vai trò |
| :--- | :--- | :--- | :--- |
| **Relational DB** | **PostgreSQL** | 13 bảng nghiệp vụ (`users`, `courses`, `documents`, `document_chunks`, `chat_*`, `quiz*`, `flashcard*`, `study_sessions`) | Lưu trữ nguồn sự thật (Source of Truth), phân quyền theo `user_id`, toàn vẹn khóa ngoại (`CASCADE`), thống kê tiến độ |
| **Vector Store** | **ChromaDB** (`PersistentClient`) | Vector embedding (`384` chiều từ `paraphrase-multilingual-MiniLM-L12-v2`) + metadata lọc (`user_id`, `course_id`, `document_id`, `document_name`, `page_number`, `chunk_index`) | Tìm kiếm ngữ nghĩa (Cosine Similarity) tốc độ cao cho RAG Tutor & Quiz |
| **File Storage** | Local Disk (`storage/uploads/<user_id>/`) | File PDF gốc | Nguồn để PyMuPDF trích xuất text theo trang |

> [!IMPORTANT]
> **Liên kết đồng bộ PostgreSQL ↔ ChromaDB**
> - Mỗi bản ghi trong `document_chunks` có `id` (UUID) trùng khớp **1-1** với `id` của vector trong ChromaDB collection `smart_study_chunks`.
> - Citation của RAG lấy trực tiếp từ metadata (`document_id`, `document_name`, `page_number`, `chunk_id`, `content`), tuyệt đối không để LLM tự sinh số trang.
> - Khi xóa `document` hoặc `course`: Backend **bắt buộc** xóa vector tương ứng trong ChromaDB (`delete_by_document` / `delete_by_course`), xóa file PDF trên đĩa, sau đó xóa dòng trong PostgreSQL (`ON DELETE CASCADE` tự dọn toàn bộ `document_chunks`).

---

## 2. Sơ Đồ Quan Hệ Thực Thể (ERD)

```mermaid
erDiagram
    users ||--o{ courses : owns
    users ||--o{ documents : uploads
    users ||--o{ chat_sessions : starts
    users ||--o{ quizzes : creates
    users ||--o{ quiz_attempts : submits
    users ||--o{ flashcards : owns
    users ||--o{ flashcard_reviews : logs
    users ||--o{ study_sessions : tracks

    courses ||--o{ documents : contains
    courses ||--o{ chat_sessions : scopes
    courses ||--o{ quizzes : scopes
    courses ||--o{ flashcards : scopes
    courses ||--o{ study_sessions : links

    documents ||--o{ document_chunks : splits_into

    chat_sessions ||--o{ chat_messages : contains

    quizzes ||--o{ questions : has
    quizzes ||--o{ quiz_attempts : has
    quiz_attempts ||--o{ quiz_answers : records
    questions ||--o{ quiz_answers : answered_by

    flashcards ||--o{ flashcard_reviews : reviewed_in
```

---

## 3. Phân Tích Chi Tiết 13 Bảng (PostgreSQL)

### Nhóm 1: Người dùng & Học liệu
1. **`users`**: Tài khoản người dùng (`id`, `email` unique, `full_name`, `hashed_password`, `created_at`). Mọi dữ liệu khác đều gắn `user_id` để cách ly dữ liệu giữa các user.
2. **`courses`**: Danh sách môn học theo từng user (`id`, `user_id`, `name`, `description`, `color_hex`, `created_at`, `updated_at`).
3. **`documents`**: Metadata tài liệu PDF (`id`, `user_id`, `course_id`, `filename`, `storage_path`, `file_size_bytes`, `page_count`, `chunk_count`, `status` enum `UPLOADED | PROCESSING | READY | FAILED`, `error_message`).
4. **`document_chunks`**: Văn bản đã tách theo trang (`id`, `document_id`, `page_number`, `chunk_index`, `content`). Khóa `id` đồng bộ trực tiếp với ChromaDB; có index `(document_id, page_number, chunk_index)`.

### Nhóm 2: RAG Tutor (Hỏi đáp có Citation)
5. **`chat_sessions`**: Phiên hội thoại gắn với `user_id` và `course_id`.
6. **`chat_messages`**: Tin nhắn trong phiên (`role` ∈ `user | assistant`, `content`, `citations` lưu kiểu `JSONB` chứa danh sách `{ document_id, document_name, page, chunk_id, excerpt }`, `feedback` ∈ `helpful | unhelpful`).

### Nhóm 3: Quiz & Chấm điểm
7. **`quizzes`**: Bộ đề trắc nghiệm sinh từ môn học (`id`, `user_id`, `course_id`, `title`, `topic`).
8. **`questions`**: Câu hỏi 4 đáp án (`prompt`, `options` dạng `JSONB` mảng 4 chuỗi, `correct_index` kiểm tra `0..3`, `explanation`, `topic`, `source_document_id`, `source_document_name`, `source_page`).
9. **`quiz_attempts`**: Lần làm bài của user (`score`, `correct_count`, `total_questions`, `submitted_at`).
10. **`quiz_answers`**: Chi tiết từng câu trả lời (`attempt_id`, `question_id`, `selected_index`, `is_correct`). Dùng để tính **chủ đề yếu** (group by `questions.topic` với `is_correct = FALSE`).

### Nhóm 4: Flashcards & Tiến độ
11. **`flashcards`**: Thẻ học tập có trạng thái Spaced Repetition (`front`, `back`, `source_document_id`, `source_page`, `ease_factor`, `interval_days`, `repetitions`, `next_review_at`).
12. **`flashcard_reviews`**: Nhật ký mỗi lần ôn thẻ (`rating` ∈ `again | hard | good | easy`, `reviewed_at`).
13. **`study_sessions`**: Ghi nhận thời lượng học theo hoạt động (`activity_type` ∈ `rag_chat | quiz | flashcard`, `duration_seconds`) để hiển thị tiến độ học tập.

---

## 4. Chiến Lược Index & Toàn Vẹn Dữ Liệu

- **Cô lập dữ liệu theo user**: Toàn bộ bảng chính đều đánh index `user_id` (và `course_id`) giúp truy vấn nhanh khi số lượng user tăng.
- **Ôn tập Flashcards**: Đánh composite index `(user_id, next_review_at)` trên `flashcards` để query `GET /flashcards/review` (thẻ đến hạn) đạt tốc độ O(log N).
- **Trạng thái PDF**: Index `(user_id, course_id, status)` trên `documents` tối ưu cho màn hình thư viện PDF và đếm số tài liệu `READY` ở Progress Dashboard.
- **Xóa tầng (`ON DELETE CASCADE`)**:
  - Xóa `course` → tự xóa `documents`, `document_chunks`, `chat_sessions`, `quizzes`, `flashcards` liên quan; `study_sessions.course_id` đặt `SET NULL` để không mất lịch sử thời lượng học.
  - Xóa `document` → tự xóa `document_chunks` (và Backend gọi ChromaDB xóa vector).

---

## 5. Cách Áp Dụng File `schema.sql`

File DDL đầy đủ nằm tại [schema.sql](./schema.sql).

```powershell
# Tạo database mới trên PostgreSQL
psql -U postgres -c "CREATE DATABASE smart_study;"

# Nạp toàn bộ schema + constraints + indexes
psql -U postgres -d smart_study -f d:\smart-study-mobile\docs\schema.sql
```
