-- ============================================================================
-- Smart Study - AI Learning Assistant
-- PostgreSQL Relational Schema (Hybrid with ChromaDB for RAG Vector Storage)
-- Compatible with PostgreSQL 14+
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. ENUM TYPES
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_status') THEN
        CREATE TYPE document_status AS ENUM ('UPLOADED', 'PROCESSING', 'READY', 'FAILED');
    END IF;
END$$;

-- ----------------------------------------------------------------------------
-- 2. USERS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
    id              VARCHAR(36)  PRIMARY KEY,
    email           VARCHAR(255) NOT NULL UNIQUE,
    full_name       VARCHAR(255) NOT NULL,
    hashed_password VARCHAR(255) NOT NULL,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_email ON users (email);

-- ----------------------------------------------------------------------------
-- 3. COURSES
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS courses (
    id          VARCHAR(36)  PRIMARY KEY,
    user_id     VARCHAR(36)  NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    name        VARCHAR(255) NOT NULL,
    description TEXT,
    color_hex   VARCHAR(16),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_courses_user_id ON courses (user_id);

-- ----------------------------------------------------------------------------
-- 4. DOCUMENTS & DOCUMENT CHUNKS
--    Note: Vector embeddings are stored in ChromaDB keyed by document_chunks.id
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS documents (
    id              VARCHAR(36)     PRIMARY KEY,
    user_id         VARCHAR(36)     NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id       VARCHAR(36)     NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    filename        VARCHAR(255)    NOT NULL,
    storage_path    VARCHAR(512)    NOT NULL,
    file_size_bytes INTEGER         NOT NULL DEFAULT 0 CHECK (file_size_bytes >= 0),
    page_count      INTEGER         NOT NULL DEFAULT 0 CHECK (page_count >= 0),
    chunk_count     INTEGER         NOT NULL DEFAULT 0 CHECK (chunk_count >= 0),
    status          document_status NOT NULL DEFAULT 'UPLOADED',
    error_message   TEXT,
    created_at      TIMESTAMPTZ     NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ     NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_documents_user_course_status
    ON documents (user_id, course_id, status);

CREATE TABLE IF NOT EXISTS document_chunks (
    id          VARCHAR(36) PRIMARY KEY,
    document_id VARCHAR(36) NOT NULL REFERENCES documents (id) ON DELETE CASCADE,
    page_number INTEGER     NOT NULL CHECK (page_number >= 1),
    chunk_index INTEGER     NOT NULL CHECK (chunk_index >= 0),
    content     TEXT        NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_document_chunk_order UNIQUE (document_id, chunk_index)
);

CREATE INDEX IF NOT EXISTS idx_document_chunks_doc_page
    ON document_chunks (document_id, page_number);

-- ----------------------------------------------------------------------------
-- 5. RAG CHAT SESSIONS & MESSAGES
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS chat_sessions (
    id         VARCHAR(36)  PRIMARY KEY,
    user_id    VARCHAR(36)  NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id  VARCHAR(36)  REFERENCES courses (id) ON DELETE CASCADE,
    title      VARCHAR(255) NOT NULL DEFAULT 'New Chat',
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_sessions_user_course
    ON chat_sessions (user_id, course_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS chat_messages (
    id         VARCHAR(36) PRIMARY KEY,
    session_id VARCHAR(36) NOT NULL REFERENCES chat_sessions (id) ON DELETE CASCADE,
    role       VARCHAR(32) NOT NULL CHECK (role IN ('user', 'assistant')),
    content    TEXT        NOT NULL,
    citations  JSONB,
    feedback   VARCHAR(32) CHECK (feedback IS NULL OR feedback IN ('helpful', 'unhelpful')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_messages_session_created
    ON chat_messages (session_id, created_at ASC);

-- ----------------------------------------------------------------------------
-- 6. QUIZZES, QUESTIONS, ATTEMPTS & ANSWERS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS quizzes (
    id         VARCHAR(36)  PRIMARY KEY,
    user_id    VARCHAR(36)  NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id  VARCHAR(36)  NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    title      VARCHAR(255) NOT NULL,
    topic      VARCHAR(255),
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_quizzes_user_course
    ON quizzes (user_id, course_id, created_at DESC);

CREATE TABLE IF NOT EXISTS questions (
    id                   VARCHAR(36)  PRIMARY KEY,
    quiz_id              VARCHAR(36)  NOT NULL REFERENCES quizzes (id) ON DELETE CASCADE,
    prompt               TEXT         NOT NULL,
    options              JSONB        NOT NULL,
    correct_index        INTEGER      NOT NULL CHECK (correct_index BETWEEN 0 AND 3),
    explanation          TEXT         NOT NULL,
    topic                VARCHAR(255),
    source_document_id   VARCHAR(36)  REFERENCES documents (id) ON DELETE SET NULL,
    source_document_name VARCHAR(255),
    source_page          INTEGER      CHECK (source_page IS NULL OR source_page >= 1)
);

CREATE INDEX IF NOT EXISTS idx_questions_quiz_id ON questions (quiz_id);
CREATE INDEX IF NOT EXISTS idx_questions_topic ON questions (topic);

CREATE TABLE IF NOT EXISTS quiz_attempts (
    id              VARCHAR(36)      PRIMARY KEY,
    quiz_id         VARCHAR(36)      NOT NULL REFERENCES quizzes (id) ON DELETE CASCADE,
    user_id         VARCHAR(36)      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    score           DOUBLE PRECISION NOT NULL DEFAULT 0.0 CHECK (score >= 0.0 AND score <= 100.0),
    correct_count   INTEGER          NOT NULL DEFAULT 0 CHECK (correct_count >= 0),
    total_questions INTEGER          NOT NULL DEFAULT 0 CHECK (total_questions >= 0),
    submitted_at    TIMESTAMPTZ      NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_quiz_attempts_user_submitted
    ON quiz_attempts (user_id, submitted_at DESC);

CREATE TABLE IF NOT EXISTS quiz_answers (
    id             VARCHAR(36) PRIMARY KEY,
    attempt_id     VARCHAR(36) NOT NULL REFERENCES quiz_attempts (id) ON DELETE CASCADE,
    question_id    VARCHAR(36) NOT NULL REFERENCES questions (id) ON DELETE CASCADE,
    selected_index INTEGER     NOT NULL CHECK (selected_index BETWEEN -1 AND 3),
    is_correct     BOOLEAN     NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_quiz_answers_attempt_id ON quiz_answers (attempt_id);
CREATE INDEX IF NOT EXISTS idx_quiz_answers_question_correct
    ON quiz_answers (question_id, is_correct);

-- ----------------------------------------------------------------------------
-- 7. FLASHCARDS, SPACED REPETITION REVIEWS & STUDY SESSIONS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS flashcards (
    id                 VARCHAR(36)      PRIMARY KEY,
    user_id            VARCHAR(36)      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id          VARCHAR(36)      NOT NULL REFERENCES courses (id) ON DELETE CASCADE,
    front              TEXT             NOT NULL,
    back               TEXT             NOT NULL,
    source_document_id VARCHAR(36)      REFERENCES documents (id) ON DELETE SET NULL,
    source_page        INTEGER          CHECK (source_page IS NULL OR source_page >= 1),
    ease_factor        DOUBLE PRECISION NOT NULL DEFAULT 2.5 CHECK (ease_factor >= 1.3),
    interval_days      INTEGER          NOT NULL DEFAULT 0 CHECK (interval_days >= 0),
    repetitions        INTEGER          NOT NULL DEFAULT 0 CHECK (repetitions >= 0),
    next_review_at     TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
    created_at         TIMESTAMPTZ      NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_flashcards_user_due
    ON flashcards (user_id, next_review_at ASC);

CREATE INDEX IF NOT EXISTS idx_flashcards_user_course
    ON flashcards (user_id, course_id);

CREATE TABLE IF NOT EXISTS flashcard_reviews (
    id           VARCHAR(36) PRIMARY KEY,
    flashcard_id VARCHAR(36) NOT NULL REFERENCES flashcards (id) ON DELETE CASCADE,
    user_id      VARCHAR(36) NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    rating       VARCHAR(16) NOT NULL CHECK (rating IN ('again', 'hard', 'good', 'easy')),
    reviewed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_flashcard_reviews_card
    ON flashcard_reviews (flashcard_id, reviewed_at DESC);

CREATE TABLE IF NOT EXISTS study_sessions (
    id               VARCHAR(36) PRIMARY KEY,
    user_id          VARCHAR(36) NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    course_id        VARCHAR(36) REFERENCES courses (id) ON DELETE SET NULL,
    activity_type    VARCHAR(32) NOT NULL CHECK (activity_type IN ('rag_chat', 'quiz', 'flashcard')),
    duration_seconds INTEGER     NOT NULL DEFAULT 0 CHECK (duration_seconds >= 0),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_study_sessions_user_created
    ON study_sessions (user_id, created_at DESC);

COMMIT;
