-- =============================================================
--  ONLINE LEARNING PLATFORM — FULL SCHEMA (FIXED & COMPLETE)
--  MySQL 8.0+  |  3NF  |  All 10 issues from review resolved
--
--  FIXES IN THIS VERSION vs previous:
--  FIX-01  enrollment_type validated against course_type (trigger)
--  FIX-02  Active-course limit also enforced on UPDATE
--  FIX-03  "1 correct answer" also enforced on UPDATE
--  FIX-04  grade auto-calculated in trg_exam_submit
--  FIX-05  Auto-complete cross-checks lesson → course match
--  FIX-06  questions cross-validates lesson belongs to course
--  FIX-07  payment_id FK added to enrollments for auditability
--  FIX-08  attempt_answers validates question belongs to course
--  FIX-09  trg_exam_submit self-UPDATE loop guarded safely
--  FIX-10  duration_hours made NOT NULL (required metadata)
--  KEPT    All original fixes (min 25q, min 4 opts, score calc,
--          auto-cert, TEXT check, max-12 lessons, etc.)
-- =============================================================

DROP DATABASE IF EXISTS online_learning;
CREATE DATABASE online_learning
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE online_learning;


-- =============================================================
-- TABLE 1 : tutors
-- =============================================================
CREATE TABLE tutors (
    tutor_id        INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    first_name      VARCHAR(100)    NOT NULL,
    last_name       VARCHAR(100)    NOT NULL,
    email           VARCHAR(255)    NOT NULL,
    password_hash   VARCHAR(255)    NOT NULL,
    bio             TEXT                DEFAULT NULL,
    is_active       TINYINT(1)      NOT NULL DEFAULT 1,
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (tutor_id),
    UNIQUE KEY uq_tutor_email (email)
);


-- =============================================================
-- TABLE 2 : students
-- =============================================================
CREATE TABLE students (
    student_id      INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    first_name      VARCHAR(100)    NOT NULL,
    last_name       VARCHAR(100)    NOT NULL,
    email           VARCHAR(255)    NOT NULL,
    password_hash   VARCHAR(255)    NOT NULL,
    date_of_birth   DATE                DEFAULT NULL,
    is_active       TINYINT(1)      NOT NULL DEFAULT 1,
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (student_id),
    UNIQUE KEY uq_student_email (email)
);


-- =============================================================
-- TABLE 3 : courses
-- CHECK : FREE → price = 0 | PAID → price > 0
-- CHECK : passing_marks_percent between 0 and 100
-- FIX-10: duration_hours is NOT NULL (required course metadata)
-- Added is_active flag so courses can be disabled without delete
-- =============================================================
CREATE TABLE courses (
    course_id                   INT UNSIGNED        NOT NULL AUTO_INCREMENT,
    tutor_id                    INT UNSIGNED        NOT NULL,
    title                       VARCHAR(255)        NOT NULL,
    description                 TEXT                    DEFAULT NULL,
    course_type                 ENUM('FREE','PAID') NOT NULL,
    duration_hours              DECIMAL(5,2)        NOT NULL,                 -- FIX-10: was DEFAULT NULL
    price                       DECIMAL(10,2)       NOT NULL DEFAULT 0.00,
    passing_marks_percent       DECIMAL(5,2)        NOT NULL DEFAULT 50.00,
    allow_multiple_attempts     TINYINT(1)          NOT NULL DEFAULT 1,
    is_active                   TINYINT(1)          NOT NULL DEFAULT 1,
    created_at                  DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at                  DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP
                                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (course_id),

    CONSTRAINT fk_course_tutor
        FOREIGN KEY (tutor_id) REFERENCES tutors(tutor_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    CONSTRAINT chk_course_price CHECK (
        (course_type = 'FREE' AND price = 0.00)
        OR
        (course_type = 'PAID' AND price > 0.00)
    ),

    CONSTRAINT chk_passing_percent CHECK (
        passing_marks_percent BETWEEN 0.00 AND 100.00
    ),

    CONSTRAINT chk_duration CHECK (duration_hours > 0)
);

CREATE INDEX idx_course_tutor  ON courses (tutor_id);
CREATE INDEX idx_course_type   ON courses (course_type);
CREATE INDEX idx_course_active ON courses (is_active);


-- =============================================================
-- TABLE 4 : lessons
-- CHECK  : lesson_number must be 1–12
-- UNIQUE : no duplicate lesson_number per course
-- TRIGGER: max 12 lessons per course (cannot do with CHECK alone)
-- =============================================================
CREATE TABLE lessons (
    lesson_id       INT UNSIGNED        NOT NULL AUTO_INCREMENT,
    course_id       INT UNSIGNED        NOT NULL,
    lesson_number   TINYINT UNSIGNED    NOT NULL,
    title           VARCHAR(255)        NOT NULL,
    created_at      DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP
                                        ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (lesson_id),
    UNIQUE KEY uq_course_lesson_number (course_id, lesson_number),

    CONSTRAINT fk_lesson_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,

    CONSTRAINT chk_lesson_number CHECK (lesson_number BETWEEN 1 AND 12)
);

CREATE INDEX idx_lesson_course ON lessons (course_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_lessons_max_12
-- Blocks INSERT if course already has 12 lessons.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_lessons_max_12
BEFORE INSERT ON lessons
FOR EACH ROW
BEGIN
    DECLARE v_lesson_count INT;

    SELECT COUNT(*) INTO v_lesson_count
    FROM lessons
    WHERE course_id = NEW.course_id;

    IF v_lesson_count >= 12 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A course cannot have more than 12 lessons.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 5 : lesson_contents
-- Stores TEXT / IMAGE / VIDEO blocks per lesson.
-- CHECK : TEXT type must have content_text filled.
-- CHECK : IMAGE / VIDEO must have content_url filled.
-- TRIGGER on progress_logs enforces min 1 TEXT per lesson
--         at the point of student access (see TABLE 8).
-- =============================================================
CREATE TABLE lesson_contents (
    content_id      INT UNSIGNED                    NOT NULL AUTO_INCREMENT,
    lesson_id       INT UNSIGNED                    NOT NULL,
    content_type    ENUM('TEXT','IMAGE','VIDEO')    NOT NULL,
    content_text    LONGTEXT                            DEFAULT NULL,
    content_url     VARCHAR(1000)                       DEFAULT NULL,
    sort_order      TINYINT UNSIGNED                NOT NULL DEFAULT 1,
    created_at      DATETIME                        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME                        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (content_id),

    CONSTRAINT fk_content_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(lesson_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,

    -- TEXT type must have actual text
    CONSTRAINT chk_text_not_null CHECK (
        content_type != 'TEXT' OR content_text IS NOT NULL
    ),

    -- IMAGE and VIDEO must have a URL
    CONSTRAINT chk_media_url CHECK (
        content_type = 'TEXT' OR content_url IS NOT NULL
    )
);

CREATE INDEX idx_content_lesson ON lesson_contents (lesson_id);


-- =============================================================
-- TABLE 6 : payments
-- Only created for PAID enrollments.
-- CHECK : amount must be > 0
-- CHECK : paid_at only set when payment_status = 'completed'
--         (application must set both fields in one UPDATE)
-- =============================================================
CREATE TABLE payments (
    payment_id      INT UNSIGNED                                        NOT NULL AUTO_INCREMENT,
    student_id      INT UNSIGNED                                        NOT NULL,
    course_id       INT UNSIGNED                                        NOT NULL,
    amount          DECIMAL(10,2)                                       NOT NULL,
    payment_status  ENUM('pending','completed','failed','refunded')     NOT NULL DEFAULT 'pending',
    paid_at         DATETIME                                                DEFAULT NULL,
    created_at      DATETIME                                            NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME                                            NOT NULL DEFAULT CURRENT_TIMESTAMP
                                                                        ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (payment_id),

    CONSTRAINT fk_payment_student
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_payment_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_payment_amount CHECK (amount > 0),

    -- NOTE: Application must update payment_status AND paid_at
    --       in a single statement to satisfy this constraint.
    CONSTRAINT chk_paid_at CHECK (
        (payment_status = 'completed' AND paid_at IS NOT NULL)
        OR (payment_status != 'completed' AND paid_at IS NULL)
    )
);

CREATE INDEX idx_payment_student_course ON payments (student_id, course_id);
CREATE INDEX idx_payment_status         ON payments (payment_status);


-- =============================================================
-- TABLE 7 : enrollments
-- Junction table : student ↔ course
-- UNIQUE  : one enrollment per student per course
-- CHECK   : completed_at only set when status = 'completed'
-- FIX-07  : payment_id FK added for full auditability
-- TRIGGER : max 6 active enrollments (INSERT + UPDATE)
-- TRIGGER : PAID course needs a completed payment
-- TRIGGER : enrollment_type must match course_type     (FIX-01)
-- =============================================================
CREATE TABLE enrollments (
    enrollment_id   INT UNSIGNED                            NOT NULL AUTO_INCREMENT,
    student_id      INT UNSIGNED                            NOT NULL,
    course_id       INT UNSIGNED                            NOT NULL,
    payment_id      INT UNSIGNED                                DEFAULT NULL,   -- FIX-07
    enrollment_type ENUM('FREE','PAID')                     NOT NULL,
    status          ENUM('active','completed','abandoned')  NOT NULL DEFAULT 'active',
    enrolled_at     DATETIME                                NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at    DATETIME                                    DEFAULT NULL,

    PRIMARY KEY (enrollment_id),
    UNIQUE KEY uq_student_course (student_id, course_id),

    CONSTRAINT fk_enroll_student
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_enroll_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE RESTRICT,

    -- FIX-07: FK to the payment that authorized this enrollment
    CONSTRAINT fk_enroll_payment
        FOREIGN KEY (payment_id) REFERENCES payments(payment_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_enrollment_completed_at CHECK (
        (status = 'completed' AND completed_at IS NOT NULL)
        OR (status != 'completed' AND completed_at IS NULL)
    )
);

CREATE INDEX idx_enroll_student        ON enrollments (student_id);
CREATE INDEX idx_enroll_course         ON enrollments (course_id);
CREATE INDEX idx_enroll_student_status ON enrollments (student_id, status);
CREATE INDEX idx_enroll_payment        ON enrollments (payment_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_enrollment_before_insert
-- Rule 1 : Student must not have 6 or more active enrollments.
-- Rule 2 : PAID course requires a completed payment row.
-- FIX-01  Rule 3 : enrollment_type must match course_type.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_enrollment_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
BEGIN
    DECLARE v_active_count      INT;
    DECLARE v_payment_count     INT;
    DECLARE v_course_type       ENUM('FREE','PAID');

    -- Rule 1: max 6 active enrollments
    SELECT COUNT(*) INTO v_active_count
    FROM enrollments
    WHERE student_id = NEW.student_id
      AND status = 'active';

    IF v_active_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Student already has 6 active courses. Complete or abandon one first.';
    END IF;

    -- Fetch course type for Rules 2 & 3
    SELECT course_type INTO v_course_type
    FROM courses
    WHERE course_id = NEW.course_id;

    -- FIX-01 Rule 3: enrollment_type must match course_type
    IF NEW.enrollment_type != v_course_type THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'enrollment_type must match the course type (FREE or PAID).';
    END IF;

    -- Rule 2: PAID course needs completed payment
    IF v_course_type = 'PAID' THEN
        SELECT COUNT(*) INTO v_payment_count
        FROM payments
        WHERE student_id      = NEW.student_id
          AND course_id       = NEW.course_id
          AND payment_status  = 'completed';

        IF v_payment_count = 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment must be completed before enrolling in a paid course.';
        END IF;
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------
-- FIX-02  TRIGGER : trg_enrollment_before_update
-- Prevents a status flip back to 'active' that would push
-- the student over the 6-active-course limit.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_enrollment_before_update
BEFORE UPDATE ON enrollments
FOR EACH ROW
BEGIN
    DECLARE v_active_count INT;

    -- Only check when status changes TO 'active' from a non-active state
    IF NEW.status = 'active' AND OLD.status != 'active' THEN

        SELECT COUNT(*) INTO v_active_count
        FROM enrollments
        WHERE student_id = NEW.student_id
          AND status     = 'active'
          AND enrollment_id != OLD.enrollment_id;

        IF v_active_count >= 6 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Student already has 6 active courses. Cannot reactivate this enrollment.';
        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 8 : progress_logs
-- One row per (enrollment, lesson). Tracks access + completion.
-- UNIQUE  : one log per lesson per enrollment
-- CHECK   : completed_at only set when is_completed = 1
-- TRIGGER : at least 1 TEXT content must exist for the lesson
-- TRIGGER : auto-complete enrollment when all 12 lessons done
-- =============================================================
CREATE TABLE progress_logs (
    progress_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id   INT UNSIGNED    NOT NULL,
    lesson_id       INT UNSIGNED    NOT NULL,
    accessed_at     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    is_completed    TINYINT(1)      NOT NULL DEFAULT 0,
    completed_at    DATETIME            DEFAULT NULL,

    PRIMARY KEY (progress_id),
    UNIQUE KEY uq_enrollment_lesson (enrollment_id, lesson_id),

    CONSTRAINT fk_progress_enrollment
        FOREIGN KEY (enrollment_id) REFERENCES enrollments(enrollment_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_progress_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(lesson_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_progress_completed_at CHECK (
        (is_completed = 1 AND completed_at IS NOT NULL)
        OR (is_completed = 0 AND completed_at IS NULL)
    )
);

CREATE INDEX idx_progress_enrollment ON progress_logs (enrollment_id);
CREATE INDEX idx_progress_lesson     ON progress_logs (lesson_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_lesson_text_check
-- Fires BEFORE INSERT on progress_logs.
-- A student cannot access a lesson unless it has at least
-- one TEXT content block.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_lesson_text_check
BEFORE INSERT ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_text_count INT;

    SELECT COUNT(*) INTO v_text_count
    FROM lesson_contents
    WHERE lesson_id    = NEW.lesson_id
      AND content_type = 'TEXT';

    IF v_text_count = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lesson must have at least one TEXT content block before it can be accessed.';
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------
-- FIX-05  TRIGGER : trg_course_auto_complete
-- Fires AFTER UPDATE on progress_logs when is_completed flips.
-- Counts completed lessons that BELONG TO THE ENROLLED COURSE
-- (cross-checks lesson → course via JOIN, not raw count).
-- If all 12 lessons of that course are done → auto-complete.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_course_auto_complete
AFTER UPDATE ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_completed_lessons INT;
    DECLARE v_course_id         INT UNSIGNED;

    IF NEW.is_completed = 1 AND OLD.is_completed = 0 THEN

        -- Get the course this enrollment belongs to
        SELECT course_id INTO v_course_id
        FROM enrollments
        WHERE enrollment_id = NEW.enrollment_id;

        -- FIX-05: JOIN ensures we only count lessons of the correct course
        SELECT COUNT(*) INTO v_completed_lessons
        FROM progress_logs pl
        JOIN lessons l ON l.lesson_id = pl.lesson_id
        WHERE pl.enrollment_id = NEW.enrollment_id
          AND pl.is_completed  = 1
          AND l.course_id      = v_course_id;   -- cross-check lesson belongs to enrolled course

        IF v_completed_lessons = 12 THEN
            UPDATE enrollments
            SET status       = 'completed',
                completed_at = NOW()
            WHERE enrollment_id = NEW.enrollment_id;
        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 9 : questions
-- Each question is linked to a specific lesson (topic mapping).
-- CHECK : marks must be > 0
-- CHECK : negative_marks must be >= 0 if set (NULL = disabled)
-- FIX-06: TRIGGER validates lesson belongs to the same course.
-- =============================================================
CREATE TABLE questions (
    question_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    course_id       INT UNSIGNED    NOT NULL,
    lesson_id       INT UNSIGNED    NOT NULL,
    question_text   TEXT            NOT NULL,
    marks           DECIMAL(5,2)    NOT NULL DEFAULT 1.00,
    negative_marks  DECIMAL(5,2)        DEFAULT NULL,
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (question_id),

    CONSTRAINT fk_question_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_question_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(lesson_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_question_marks   CHECK (marks > 0),
    CONSTRAINT chk_negative_marks   CHECK (negative_marks IS NULL OR negative_marks >= 0)
);

CREATE INDEX idx_question_course ON questions (course_id);
CREATE INDEX idx_question_lesson ON questions (lesson_id);

-- ---------------------------------------------------------------
-- FIX-06  TRIGGER : trg_question_lesson_course_match
-- Fires BEFORE INSERT on questions.
-- Validates that the lesson_id actually belongs to the course_id
-- supplied in the same row — prevents cross-course question data.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_question_lesson_course_match
BEFORE INSERT ON questions
FOR EACH ROW
BEGIN
    DECLARE v_actual_course_id INT UNSIGNED;

    SELECT course_id INTO v_actual_course_id
    FROM lessons
    WHERE lesson_id = NEW.lesson_id;

    IF v_actual_course_id != NEW.course_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Question lesson_id does not belong to the specified course_id.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 10 : answer_options
-- 4–6 options per question, exactly 1 correct.
-- CHECK   : is_correct can only be 0 or 1
-- TRIGGER : max 6 options per question (INSERT)
-- FIX-03  TRIGGER : only 1 correct answer (INSERT + UPDATE)
-- Min 4 options enforced at exam attempt time (TABLE 11).
-- =============================================================
CREATE TABLE answer_options (
    option_id       INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    question_id     INT UNSIGNED    NOT NULL,
    option_text     TEXT            NOT NULL,
    is_correct      TINYINT(1)      NOT NULL DEFAULT 0,

    PRIMARY KEY (option_id),

    CONSTRAINT fk_option_question
        FOREIGN KEY (question_id) REFERENCES questions(question_id)
        ON DELETE CASCADE,

    CONSTRAINT chk_is_correct CHECK (is_correct IN (0, 1))
);

CREATE INDEX idx_option_question ON answer_options (question_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_answer_options_before_insert
-- Rule 1 : Max 6 options per question.
-- Rule 2 : Only 1 correct answer per question.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_answer_options_before_insert
BEFORE INSERT ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_option_count  INT;
    DECLARE v_correct_count INT;

    -- Rule 1: max 6 options
    SELECT COUNT(*) INTO v_option_count
    FROM answer_options
    WHERE question_id = NEW.question_id;

    IF v_option_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A question cannot have more than 6 answer options.';
    END IF;

    -- Rule 2: only 1 correct answer
    IF NEW.is_correct = 1 THEN
        SELECT COUNT(*) INTO v_correct_count
        FROM answer_options
        WHERE question_id = NEW.question_id
          AND is_correct  = 1;

        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A question can only have one correct answer.';
        END IF;
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------
-- FIX-03  TRIGGER : trg_answer_options_before_update
-- Prevents UPDATE from creating a second correct answer.
-- Example: UPDATE answer_options SET is_correct = 1 WHERE ...
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_answer_options_before_update
BEFORE UPDATE ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_correct_count INT;

    -- Only check when is_correct is being set to 1
    IF NEW.is_correct = 1 AND OLD.is_correct = 0 THEN

        SELECT COUNT(*) INTO v_correct_count
        FROM answer_options
        WHERE question_id = NEW.question_id
          AND is_correct  = 1
          AND option_id  != OLD.option_id;   -- exclude the current row being updated

        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A question can only have one correct answer. Another option is already marked correct.';
        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 11 : exam_attempts
-- One row per attempt per enrollment.
-- total_marks_obtained and is_passed are NULL until submitted.
-- Auto-calculated by trg_exam_submit on submission.
--
-- BEFORE INSERT trigger:
--   Rule 1 : Enrollment must be completed
--   Rule 2 : Course must have >= 25 questions
--   Rule 3 : Every question must have >= 4 options
--   Rule 4 : Block second attempt if not allowed
--
-- AFTER UPDATE trigger (FIX-09: guarded against self-loop):
--   On submit: calculate score with negative marking
--   If passed: auto insert certificate with grade
-- =============================================================
CREATE TABLE exam_attempts (
    attempt_id              INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id           INT UNSIGNED    NOT NULL,
    course_id               INT UNSIGNED    NOT NULL,
    started_at              DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    submitted_at            DATETIME            DEFAULT NULL,
    total_marks_obtained    DECIMAL(8,2)        DEFAULT NULL,
    is_passed               TINYINT(1)          DEFAULT NULL,
    is_scored               TINYINT(1)      NOT NULL DEFAULT 0,   -- FIX-09: guard flag

    PRIMARY KEY (attempt_id),

    CONSTRAINT fk_attempt_enrollment
        FOREIGN KEY (enrollment_id) REFERENCES enrollments(enrollment_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_attempt_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE RESTRICT
);

CREATE INDEX idx_attempt_enrollment ON exam_attempts (enrollment_id);
CREATE INDEX idx_attempt_course     ON exam_attempts (course_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_exam_attempt_checks  (BEFORE INSERT)
-- Rule 1 : Enrollment must be completed.
-- Rule 2 : Course must have >= 25 questions.
-- Rule 3 : Every question must have >= 4 options.
-- Rule 4 : Block second attempt if not allowed.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_exam_attempt_checks
BEFORE INSERT ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_enroll_status         ENUM('active','completed','abandoned');
    DECLARE v_question_count        INT;
    DECLARE v_questions_under_4     INT;
    DECLARE v_multi_attempt_flag    TINYINT(1);
    DECLARE v_attempt_count         INT;

    -- Rule 1: enrollment must be completed
    SELECT status INTO v_enroll_status
    FROM enrollments
    WHERE enrollment_id = NEW.enrollment_id;

    IF v_enroll_status != 'completed' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Student must complete all 12 lessons before attempting the exam.';
    END IF;

    -- Rule 2: course must have at least 25 questions
    SELECT COUNT(*) INTO v_question_count
    FROM questions
    WHERE course_id = NEW.course_id;

    IF v_question_count < 25 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Exam cannot be started. Course must have at least 25 questions.';
    END IF;

    -- Rule 3: every question must have at least 4 options
    SELECT COUNT(*) INTO v_questions_under_4
    FROM questions q
    WHERE q.course_id = NEW.course_id
      AND (
          SELECT COUNT(*) FROM answer_options ao
          WHERE ao.question_id = q.question_id
      ) < 4;

    IF v_questions_under_4 > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Exam cannot be started. All questions must have at least 4 answer options.';
    END IF;

    -- Rule 4: block second attempt if not allowed
    SELECT allow_multiple_attempts INTO v_multi_attempt_flag
    FROM courses
    WHERE course_id = NEW.course_id;

    IF v_multi_attempt_flag = 0 THEN
        SELECT COUNT(*) INTO v_attempt_count
        FROM exam_attempts
        WHERE enrollment_id = NEW.enrollment_id
          AND course_id     = NEW.course_id;

        IF v_attempt_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Multiple attempts are not allowed for this course.';
        END IF;
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------
-- FIX-09  TRIGGER : trg_exam_submit  (AFTER UPDATE)
-- Fires when submitted_at changes from NULL to a value.
-- Guard: is_scored flag prevents re-entry / self-loop.
--
-- Score calculation:
--   Correct answer   → add question.marks
--   Wrong answer     → subtract question.negative_marks (if set)
--   Score floor      → 0 (cannot go negative)
--
-- Pass/Fail:
--   passed if (obtained / max_marks) * 100 >= passing_marks_percent
--
-- FIX-04  Grade calculation (A / B / C / D / F):
--   >= 90%  → A
--   >= 75%  → B
--   >= 60%  → C
--   >= passing_percent → D
--   else    → F
--
-- FIX-05  Auto certificate if passed.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_exam_submit
AFTER UPDATE ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_total_obtained    DECIMAL(8,2) DEFAULT 0;
    DECLARE v_max_marks         DECIMAL(8,2) DEFAULT 0;
    DECLARE v_passing_percent   DECIMAL(5,2);
    DECLARE v_passed            TINYINT(1);
    DECLARE v_grade             VARCHAR(10);
    DECLARE v_score_pct         DECIMAL(8,4);
    DECLARE v_student_name      VARCHAR(255);
    DECLARE v_course_name       VARCHAR(255);
    DECLARE v_student_id        INT UNSIGNED;
    DECLARE v_completion_date   DATE;

    -- FIX-09: Only act when submitted_at just got set AND not yet scored
    IF NEW.submitted_at IS NOT NULL
       AND OLD.submitted_at IS NULL
       AND NEW.is_scored = 0
    THEN

        -- ── Mark as scored first to block re-entry ────────────────
        UPDATE exam_attempts
        SET is_scored = 1
        WHERE attempt_id = NEW.attempt_id;

        -- ── Calculate marks for correct answers ───────────────────
        SELECT COALESCE(SUM(q.marks), 0) INTO v_total_obtained
        FROM attempt_answers  aa
        JOIN answer_options   ao ON ao.option_id  = aa.selected_option_id
        JOIN questions        q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id
          AND ao.is_correct = 1;

        -- ── Subtract negative marks for wrong answers ─────────────
        SELECT v_total_obtained - COALESCE(SUM(q.negative_marks), 0)
        INTO v_total_obtained
        FROM attempt_answers  aa
        JOIN answer_options   ao ON ao.option_id  = aa.selected_option_id
        JOIN questions        q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id    = NEW.attempt_id
          AND ao.is_correct    = 0
          AND q.negative_marks IS NOT NULL;

        -- ── Score floor = 0 ───────────────────────────────────────
        IF v_total_obtained < 0 THEN
            SET v_total_obtained = 0;
        END IF;

        -- ── Calculate max possible marks for this course ──────────
        SELECT COALESCE(SUM(marks), 0) INTO v_max_marks
        FROM questions
        WHERE course_id = NEW.course_id;

        -- ── Get passing percent ───────────────────────────────────
        SELECT passing_marks_percent INTO v_passing_percent
        FROM courses
        WHERE course_id = NEW.course_id;

        -- ── Pass / Fail ───────────────────────────────────────────
        IF v_max_marks > 0 THEN
            SET v_score_pct = (v_total_obtained / v_max_marks) * 100;
        ELSE
            SET v_score_pct = 0;
        END IF;

        IF v_score_pct >= v_passing_percent THEN
            SET v_passed = 1;
        ELSE
            SET v_passed = 0;
        END IF;

        -- ── FIX-04  Grade calculation ─────────────────────────────
        IF v_score_pct >= 90.00 THEN
            SET v_grade = 'A';
        ELSEIF v_score_pct >= 75.00 THEN
            SET v_grade = 'B';
        ELSEIF v_score_pct >= 60.00 THEN
            SET v_grade = 'C';
        ELSEIF v_score_pct >= v_passing_percent THEN
            SET v_grade = 'D';
        ELSE
            SET v_grade = 'F';
        END IF;

        -- ── Write results back to this attempt ────────────────────
        UPDATE exam_attempts
        SET total_marks_obtained = v_total_obtained,
            is_passed            = v_passed
        WHERE attempt_id = NEW.attempt_id;

        -- ── Auto certificate if passed ────────────────────────────
        IF v_passed = 1 THEN

            -- Get student_id from enrollment
            SELECT e.student_id INTO v_student_id
            FROM enrollments e
            WHERE e.enrollment_id = NEW.enrollment_id;

            -- Snapshot student full name
            SELECT CONCAT(s.first_name, ' ', s.last_name) INTO v_student_name
            FROM students s
            WHERE s.student_id = v_student_id;

            -- Snapshot course title
            SELECT c.title INTO v_course_name
            FROM courses c
            WHERE c.course_id = NEW.course_id;

            SET v_completion_date = CURDATE();

            -- Insert certificate (UUID = globally unique code)
            INSERT INTO certificates (
                enrollment_id,
                attempt_id,
                unique_code,
                student_name,
                course_name,
                completion_date,
                score,
                grade
            )
            VALUES (
                NEW.enrollment_id,
                NEW.attempt_id,
                UUID(),
                v_student_name,
                v_course_name,
                v_completion_date,
                v_total_obtained,
                v_grade                  -- FIX-04: grade now populated
            );

        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 12 : attempt_answers
-- One row per question per attempt.
-- UNIQUE : one answer per question per attempt.
-- FIX-08 : TRIGGER validates question belongs to the attempt's course.
-- =============================================================
CREATE TABLE attempt_answers (
    answer_id           INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    attempt_id          INT UNSIGNED    NOT NULL,
    question_id         INT UNSIGNED    NOT NULL,
    selected_option_id  INT UNSIGNED    NOT NULL,

    PRIMARY KEY (answer_id),
    UNIQUE KEY uq_attempt_question (attempt_id, question_id),

    CONSTRAINT fk_ans_attempt
        FOREIGN KEY (attempt_id) REFERENCES exam_attempts(attempt_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_ans_question
        FOREIGN KEY (question_id) REFERENCES questions(question_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_ans_option
        FOREIGN KEY (selected_option_id) REFERENCES answer_options(option_id)
        ON DELETE RESTRICT
);

CREATE INDEX idx_ans_attempt ON attempt_answers (attempt_id);

-- ---------------------------------------------------------------
-- FIX-08  TRIGGER : trg_attempt_answer_course_check
-- Validates that the question being answered actually belongs
-- to the same course as the exam attempt.
-- Prevents cross-course question injection.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_attempt_answer_course_check
BEFORE INSERT ON attempt_answers
FOR EACH ROW
BEGIN
    DECLARE v_attempt_course_id  INT UNSIGNED;
    DECLARE v_question_course_id INT UNSIGNED;

    -- Get course from the attempt
    SELECT course_id INTO v_attempt_course_id
    FROM exam_attempts
    WHERE attempt_id = NEW.attempt_id;

    -- Get course from the question
    SELECT course_id INTO v_question_course_id
    FROM questions
    WHERE question_id = NEW.question_id;

    IF v_attempt_course_id != v_question_course_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Question does not belong to the course being examined.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 13 : certificates
-- Auto-generated by trigger when exam is passed.
-- UNIQUE : one cert per enrollment.
-- UNIQUE : unique_code is globally unique (UUID).
-- Snapshots student name + course name at issue time.
-- FIX-04 : grade column is now always populated.
-- =============================================================
CREATE TABLE certificates (
    certificate_id  INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id   INT UNSIGNED    NOT NULL,
    attempt_id      INT UNSIGNED    NOT NULL,
    unique_code     VARCHAR(64)     NOT NULL,
    student_name    VARCHAR(255)    NOT NULL,
    course_name     VARCHAR(255)    NOT NULL,
    completion_date DATE            NOT NULL,
    score           DECIMAL(8,2)    NOT NULL,
    grade           VARCHAR(10)     NOT NULL,           -- FIX-04: NOT NULL, always set
    issued_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (certificate_id),
    UNIQUE KEY uq_cert_enrollment (enrollment_id),
    UNIQUE KEY uq_cert_code       (unique_code),

    CONSTRAINT fk_cert_enrollment
        FOREIGN KEY (enrollment_id) REFERENCES enrollments(enrollment_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_cert_attempt
        FOREIGN KEY (attempt_id) REFERENCES exam_attempts(attempt_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_cert_score CHECK (score >= 0)
);


-- =============================================================
-- FULL CONSTRAINT & FIX SUMMARY
-- =============================================================
--
-- RULE                                              TYPE       WHERE
-- ─────────────────────────────────────────────────────────────────────
-- One account per email (tutor / student)           UNIQUE     tutors, students
-- FREE price=0 / PAID price>0                       CHECK      courses
-- duration_hours > 0 and NOT NULL          FIX-10   CHECK      courses
-- passing_marks_percent between 0 and 100           CHECK      courses
-- lesson_number between 1 and 12                    CHECK      lessons
-- No duplicate lesson number per course             UNIQUE     lessons
-- Max 12 lessons per course                         TRIGGER    trg_lessons_max_12
-- TEXT content must have content_text               CHECK      lesson_contents
-- IMAGE/VIDEO must have content_url                 CHECK      lesson_contents
-- Min 1 TEXT block per lesson on access             TRIGGER    trg_lesson_text_check
-- payment_id FK in enrollments             FIX-07   FK         enrollments
-- enrollment_type matches course_type      FIX-01   TRIGGER    trg_enrollment_before_insert
-- One enrollment per student per course             UNIQUE     enrollments
-- completed_at only when status=completed           CHECK      enrollments
-- Max 6 active enrollments (INSERT)                 TRIGGER    trg_enrollment_before_insert
-- Max 6 active enrollments (UPDATE)        FIX-02   TRIGGER    trg_enrollment_before_update
-- PAID course needs completed payment               TRIGGER    trg_enrollment_before_insert
-- One log per lesson per enrollment                 UNIQUE     progress_logs
-- completed_at only when is_completed=1             CHECK      progress_logs
-- Auto-complete checks lesson→course match FIX-05   TRIGGER    trg_course_auto_complete
-- question lesson_id belongs to course_id  FIX-06   TRIGGER    trg_question_lesson_course_match
-- is_correct only 0 or 1                            CHECK      answer_options
-- Max 6 options per question                        TRIGGER    trg_answer_options_before_insert
-- Only 1 correct answer (INSERT)                    TRIGGER    trg_answer_options_before_insert
-- Only 1 correct answer (UPDATE)           FIX-03   TRIGGER    trg_answer_options_before_update
-- Enrollment must be completed for exam             TRIGGER    trg_exam_attempt_checks
-- Min 25 questions before exam starts               TRIGGER    trg_exam_attempt_checks
-- All questions must have min 4 options             TRIGGER    trg_exam_attempt_checks
-- Block second attempt if not allowed               TRIGGER    trg_exam_attempt_checks
-- attempt_answers question→course match    FIX-08   TRIGGER    trg_attempt_answer_course_check
-- Auto score calc with negative marking             TRIGGER    trg_exam_submit
-- Self-UPDATE loop guarded with is_scored  FIX-09   TRIGGER    trg_exam_submit
-- Grade auto-calculated (A/B/C/D/F)        FIX-04   TRIGGER    trg_exam_submit
-- Auto certificate generation on pass               TRIGGER    trg_exam_submit
-- One certificate per enrollment                    UNIQUE     certificates
-- unique_code is globally unique (UUID)             UNIQUE     certificates
-- Certificate score must be >= 0                    CHECK      certificates
-- grade NOT NULL in certificates           FIX-04   NOT NULL   certificates
-- All referential integrity                         FK         all tables
-- =============================================================