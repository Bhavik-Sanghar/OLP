-- =============================================================
--  ONLINE LEARNING PLATFORM — SCHEMA
--  MySQL 8.0+  |  3NF  |  Clean & minimal
-- =============================================================

DROP DATABASE IF EXISTS online_learning_2;
CREATE DATABASE online_learning_2
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE online_learning_2;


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
    created_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP
                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (student_id),
    UNIQUE KEY uq_student_email (email)
);


-- =============================================================
-- TABLE 3 : courses
-- CHECK : FREE → price = 0  |  PAID → price > 0
-- CHECK : duration_hours > 0 (required metadata per doc)
-- CHECK : passing_marks_percent 0–100 (configurable per doc)
-- =============================================================
CREATE TABLE courses (
    course_id                   INT UNSIGNED        NOT NULL AUTO_INCREMENT,
    tutor_id                    INT UNSIGNED        NOT NULL,
    title                       VARCHAR(255)        NOT NULL,
    description                 TEXT                    DEFAULT NULL,
    course_type                 ENUM('FREE','PAID') NOT NULL,
    duration_hours              DECIMAL(5,2)        NOT NULL,
    price                       DECIMAL(10,2)       NOT NULL DEFAULT 0.00,
    passing_marks_percent       DECIMAL(5,2)        NOT NULL DEFAULT 50.00,
    allow_multiple_attempts     TINYINT(1)          NOT NULL DEFAULT 1,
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

    CONSTRAINT chk_duration CHECK (duration_hours > 0),

    CONSTRAINT chk_passing_percent CHECK (
        passing_marks_percent BETWEEN 0.00 AND 100.00
    )
);

CREATE INDEX idx_course_tutor ON courses (tutor_id);
CREATE INDEX idx_course_type  ON courses (course_type);


-- =============================================================
-- TABLE 4 : lessons
-- Doc requires exactly 12 lessons per course.
-- CHECK  : lesson_number 1–12 prevents invalid numbers.
-- UNIQUE : (course_id, lesson_number) prevents duplicates.
-- TRIGGER: trg_lessons_max_12 enforces the hard cap of 12.
--          (CHECK alone can't count rows, so trigger needed.)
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

DELIMITER $$

CREATE TRIGGER trg_lessons_max_12
BEFORE INSERT ON lessons
FOR EACH ROW
BEGIN
    DECLARE v_count INT;
    SELECT COUNT(*) INTO v_count FROM lessons WHERE course_id = NEW.course_id;
    IF v_count >= 12 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A course cannot have more than 12 lessons.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 5 : lesson_contents
-- Doc: each lesson supports TEXT, IMAGE, VIDEO.
--      At minimum, text-based content must exist per lesson.
-- CHECK : TEXT → content_text must be filled.
-- CHECK : IMAGE/VIDEO → content_url must be filled.
-- The min-1-TEXT rule is enforced in trg_lesson_text_check
-- (TABLE 8) at the moment a student first accesses the lesson.
-- =============================================================
CREATE TABLE lesson_contents (
    content_id      INT UNSIGNED                    NOT NULL AUTO_INCREMENT,
    lesson_id       INT UNSIGNED                    NOT NULL,
    content_type    ENUM('TEXT','IMAGE','VIDEO')    NOT NULL,
    content_text    LONGTEXT                            DEFAULT NULL,
    content_url     VARCHAR(1000)                       DEFAULT NULL,
    created_at      DATETIME                        NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (content_id),

    CONSTRAINT fk_content_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(lesson_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,

    CONSTRAINT chk_text_content CHECK (
        content_type != 'TEXT' OR content_text IS NOT NULL
    ),

    CONSTRAINT chk_media_url CHECK (
        content_type = 'TEXT' OR content_url IS NOT NULL
    )
);

CREATE INDEX idx_content_lesson ON lesson_contents (lesson_id);


-- =============================================================
-- TABLE 6 : payments
-- Only created for PAID courses before enrollment.
-- CHECK : amount > 0
-- CHECK : paid_at must be set when status = completed, and
--         must be NULL otherwise. Application must update
--         both fields in a single statement.
-- =============================================================
CREATE TABLE payments (
    payment_id      INT UNSIGNED                                        NOT NULL AUTO_INCREMENT,
    student_id      INT UNSIGNED                                        NOT NULL,
    course_id       INT UNSIGNED                                        NOT NULL,
    amount          DECIMAL(10,2)                                       NOT NULL,
    payment_status  ENUM('pending','completed','failed','refunded')     NOT NULL DEFAULT 'pending',
    paid_at         DATETIME                                                DEFAULT NULL,
    created_at      DATETIME                                            NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (payment_id),

    CONSTRAINT fk_payment_student
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_payment_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_payment_amount CHECK (amount > 0),

    CONSTRAINT chk_paid_at CHECK (
        (payment_status = 'completed' AND paid_at IS NOT NULL)
        OR (payment_status != 'completed' AND paid_at IS NULL)
    )
);

CREATE INDEX idx_payment_student_course ON payments (student_id, course_id);
CREATE INDEX idx_payment_status         ON payments (payment_status);


-- =============================================================
-- TABLE 7 : enrollments
-- UNIQUE  : one enrollment per student per course.
-- CHECK   : completed_at only populated when status = completed.
-- TRIGGER : trg_enrollment_before_insert handles:
--   Rule 1 → max 6 active enrollments per student (doc requirement)
--   Rule 2 → PAID course requires a completed payment row
-- =============================================================
CREATE TABLE enrollments (
    enrollment_id   INT UNSIGNED                            NOT NULL AUTO_INCREMENT,
    student_id      INT UNSIGNED                            NOT NULL,
    course_id       INT UNSIGNED                            NOT NULL,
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

    CONSTRAINT chk_enrollment_completed_at CHECK (
        (status = 'completed' AND completed_at IS NOT NULL)
        OR (status != 'completed' AND completed_at IS NULL)
    )
);

CREATE INDEX idx_enroll_student        ON enrollments (student_id);
CREATE INDEX idx_enroll_course         ON enrollments (course_id);
CREATE INDEX idx_enroll_student_status ON enrollments (student_id, status);

DELIMITER $$

CREATE TRIGGER trg_enrollment_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
BEGIN
    DECLARE v_active_count  INT;
    DECLARE v_course_type   ENUM('FREE','PAID');
    DECLARE v_payment_count INT;

    -- Rule 1: max 6 active courses per student
    SELECT COUNT(*) INTO v_active_count
    FROM enrollments
    WHERE student_id = NEW.student_id AND status = 'active';

    IF v_active_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Student already has 6 active courses. Complete or abandon one first.';
    END IF;

    -- Rule 2: PAID course requires a completed payment
    SELECT course_type INTO v_course_type
    FROM courses WHERE course_id = NEW.course_id;

    IF v_course_type = 'PAID' THEN
        SELECT COUNT(*) INTO v_payment_count
        FROM payments
        WHERE student_id = NEW.student_id
          AND course_id  = NEW.course_id
          AND payment_status = 'completed';

        IF v_payment_count = 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment must be completed before enrolling in a paid course.';
        END IF;
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 8 : progress_logs
-- One row per (enrollment, lesson) — tracks access & completion.
-- UNIQUE  : one log per lesson per enrollment.
-- CHECK   : completed_at only set when is_completed = 1.
-- TRIGGER : trg_lesson_text_check — student cannot access a
--           lesson that has no TEXT content (doc requirement).
-- TRIGGER : trg_course_auto_complete — auto-marks enrollment
--           as completed when all 12 lessons are done.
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

DELIMITER $$

CREATE TRIGGER trg_lesson_text_check
BEFORE INSERT ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_text_count INT;
    SELECT COUNT(*) INTO v_text_count
    FROM lesson_contents
    WHERE lesson_id = NEW.lesson_id AND content_type = 'TEXT';

    IF v_text_count = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lesson must have at least one TEXT content block before it can be accessed.';
    END IF;
END$$

DELIMITER ;

DELIMITER $$

-- Fires after a lesson is marked complete.
-- Counts lessons completed that belong to the enrolled course
-- (JOIN to lessons ensures we only count the right course's lessons).
-- Auto-completes the enrollment when all 12 are done.
CREATE TRIGGER trg_course_auto_complete
AFTER UPDATE ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_done    INT;
    DECLARE v_course  INT UNSIGNED;

    IF NEW.is_completed = 1 AND OLD.is_completed = 0 THEN

        SELECT course_id INTO v_course
        FROM enrollments WHERE enrollment_id = NEW.enrollment_id;

        SELECT COUNT(*) INTO v_done
        FROM progress_logs pl
        JOIN lessons l ON l.lesson_id = pl.lesson_id
        WHERE pl.enrollment_id = NEW.enrollment_id
          AND pl.is_completed  = 1
          AND l.course_id      = v_course;

        IF v_done = 12 THEN
            UPDATE enrollments
            SET status = 'completed', completed_at = NOW()
            WHERE enrollment_id = NEW.enrollment_id;
        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 9 : questions
-- Mapped to a lesson (topic) as required by doc.
-- Both course_id and lesson_id are stored: course_id enables
-- fast COUNT(*) per course without joining through lessons.
-- CHECK : marks > 0
-- CHECK : negative_marks >= 0 if set (NULL = disabled)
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

    CONSTRAINT chk_question_marks  CHECK (marks > 0),
    CONSTRAINT chk_negative_marks  CHECK (negative_marks IS NULL OR negative_marks >= 0)
);

CREATE INDEX idx_question_course ON questions (course_id);
CREATE INDEX idx_question_lesson ON questions (lesson_id);


-- =============================================================
-- TABLE 10 : answer_options
-- Doc: 4–6 options per question, exactly 1 correct.
-- CHECK   : is_correct ∈ {0, 1}
-- TRIGGER : trg_answer_options_before_insert enforces:
--   Rule 1 → max 6 options per question
--   Rule 2 → only 1 correct answer per question (on INSERT)
-- TRIGGER : trg_answer_options_before_update enforces:
--   Rule 2 → only 1 correct answer per question (on UPDATE)
--            needed because UPDATE can bypass INSERT trigger.
-- Min 4 options is enforced at exam-start time (TABLE 11).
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

DELIMITER $$

CREATE TRIGGER trg_answer_options_before_insert
BEFORE INSERT ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_opt_count     INT;
    DECLARE v_correct_count INT;

    SELECT COUNT(*) INTO v_opt_count
    FROM answer_options WHERE question_id = NEW.question_id;

    IF v_opt_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A question cannot have more than 6 answer options.';
    END IF;

    IF NEW.is_correct = 1 THEN
        SELECT COUNT(*) INTO v_correct_count
        FROM answer_options
        WHERE question_id = NEW.question_id AND is_correct = 1;

        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A question can only have one correct answer.';
        END IF;
    END IF;
END$$

DELIMITER ;

DELIMITER $$

-- Handles the case where someone does:
--   UPDATE answer_options SET is_correct = 1 WHERE option_id = X
-- without going through INSERT — INSERT trigger won't fire.
CREATE TRIGGER trg_answer_options_before_update
BEFORE UPDATE ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_correct_count INT;

    IF NEW.is_correct = 1 AND OLD.is_correct = 0 THEN
        SELECT COUNT(*) INTO v_correct_count
        FROM answer_options
        WHERE question_id = NEW.question_id
          AND is_correct  = 1
          AND option_id  != OLD.option_id;

        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A question can only have one correct answer.';
        END IF;
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 11 : exam_attempts
-- One row per attempt per enrollment.
-- total_marks_obtained and is_passed stay NULL until submitted.
--
-- TRIGGER trg_exam_attempt_checks (BEFORE INSERT):
--   Rule 1 → enrollment must be completed
--   Rule 2 → course must have >= 25 questions (doc requirement)
--   Rule 3 → every question must have >= 4 options
--   Rule 4 → block second attempt if allow_multiple_attempts = 0
--
-- TRIGGER trg_exam_submit (AFTER UPDATE):
--   Fires only when submitted_at flips NULL → value
--   AND is_passed is still NULL (prevents self-loop on the
--   subsequent UPDATE that writes the score back).
--   Calculates score + negative marking, sets pass/fail + grade,
--   auto-inserts certificate if passed.
-- =============================================================
CREATE TABLE exam_attempts (
    attempt_id              INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id           INT UNSIGNED    NOT NULL,
    course_id               INT UNSIGNED    NOT NULL,
    started_at              DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    submitted_at            DATETIME            DEFAULT NULL,
    total_marks_obtained    DECIMAL(8,2)        DEFAULT NULL,
    is_passed               TINYINT(1)          DEFAULT NULL,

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

DELIMITER $$

CREATE TRIGGER trg_exam_attempt_checks
BEFORE INSERT ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_status            ENUM('active','completed','abandoned');
    DECLARE v_question_count    INT;
    DECLARE v_under_4_options   INT;
    DECLARE v_multi_attempt     TINYINT(1);
    DECLARE v_attempt_count     INT;

    -- Rule 1: enrollment must be completed
    SELECT status INTO v_status
    FROM enrollments WHERE enrollment_id = NEW.enrollment_id;

    IF v_status != 'completed' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Student must complete all 12 lessons before attempting the exam.';
    END IF;

    -- Rule 2: at least 25 questions
    SELECT COUNT(*) INTO v_question_count
    FROM questions WHERE course_id = NEW.course_id;

    IF v_question_count < 25 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Exam cannot start: course must have at least 25 questions.';
    END IF;

    -- Rule 3: every question must have at least 4 options
    SELECT COUNT(*) INTO v_under_4_options
    FROM questions q
    WHERE q.course_id = NEW.course_id
      AND (SELECT COUNT(*) FROM answer_options ao
           WHERE ao.question_id = q.question_id) < 4;

    IF v_under_4_options > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Exam cannot start: all questions must have at least 4 answer options.';
    END IF;

    -- Rule 4: block second attempt if not allowed
    SELECT allow_multiple_attempts INTO v_multi_attempt
    FROM courses WHERE course_id = NEW.course_id;

    IF v_multi_attempt = 0 THEN
        SELECT COUNT(*) INTO v_attempt_count
        FROM exam_attempts
        WHERE enrollment_id = NEW.enrollment_id AND course_id = NEW.course_id;

        IF v_attempt_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Multiple attempts are not allowed for this course.';
        END IF;
    END IF;
END$$

DELIMITER ;

DELIMITER $$

CREATE TRIGGER trg_exam_submit
AFTER UPDATE ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_obtained      DECIMAL(8,2) DEFAULT 0;
    DECLARE v_max_marks     DECIMAL(8,2) DEFAULT 0;
    DECLARE v_pass_pct      DECIMAL(5,2);
    DECLARE v_score_pct     DECIMAL(8,4);
    DECLARE v_passed        TINYINT(1);
    DECLARE v_grade         VARCHAR(10);
    DECLARE v_student_id    INT UNSIGNED;
    DECLARE v_student_name  VARCHAR(255);
    DECLARE v_course_name   VARCHAR(255);

    -- Guard: fires only when exam is just submitted and not yet scored.
    -- Checking OLD.is_passed IS NULL prevents re-entry when the UPDATE
    -- below (that writes the score back) fires this trigger again.
    IF NEW.submitted_at IS NOT NULL
       AND OLD.submitted_at IS NULL
       AND OLD.is_passed IS NULL
    THEN

        -- Sum marks for correct answers
        SELECT COALESCE(SUM(q.marks), 0) INTO v_obtained
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id AND ao.is_correct = 1;

        -- Subtract negative marks for wrong answers (where enabled)
        SELECT v_obtained - COALESCE(SUM(q.negative_marks), 0) INTO v_obtained
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id    = NEW.attempt_id
          AND ao.is_correct    = 0
          AND q.negative_marks IS NOT NULL;

        IF v_obtained < 0 THEN SET v_obtained = 0; END IF;

        -- Max possible marks and passing threshold for this course
        SELECT COALESCE(SUM(marks), 0) INTO v_max_marks
        FROM questions WHERE course_id = NEW.course_id;

        SELECT passing_marks_percent INTO v_pass_pct
        FROM courses WHERE course_id = NEW.course_id;

        -- Pass / fail
        SET v_score_pct = IF(v_max_marks > 0, (v_obtained / v_max_marks) * 100, 0);
        SET v_passed    = IF(v_score_pct >= v_pass_pct, 1, 0);

        -- Grade
        SET v_grade = CASE
            WHEN v_score_pct >= 90              THEN 'A'
            WHEN v_score_pct >= 75              THEN 'B'
            WHEN v_score_pct >= 60              THEN 'C'
            WHEN v_score_pct >= v_pass_pct      THEN 'D'
            ELSE                                     'F'
        END;

        -- Write results back (this second UPDATE re-fires the trigger,
        -- but OLD.is_passed will no longer be NULL so it exits immediately)
        UPDATE exam_attempts
        SET total_marks_obtained = v_obtained,
            is_passed            = v_passed
        WHERE attempt_id = NEW.attempt_id;

        -- Auto-generate certificate if passed
        IF v_passed = 1 THEN

            SELECT e.student_id INTO v_student_id
            FROM enrollments e WHERE e.enrollment_id = NEW.enrollment_id;

            SELECT CONCAT(s.first_name, ' ', s.last_name) INTO v_student_name
            FROM students s WHERE s.student_id = v_student_id;

            SELECT c.title INTO v_course_name
            FROM courses c WHERE c.course_id = NEW.course_id;

            INSERT INTO certificates
                (enrollment_id, attempt_id, unique_code,
                 student_name, course_name, completion_date, score, grade)
            VALUES
                (NEW.enrollment_id, NEW.attempt_id, UUID(),
                 v_student_name, v_course_name, CURDATE(), v_obtained, v_grade);

        END IF;

    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 12 : attempt_answers
-- One row per question per attempt.
-- UNIQUE : prevents a student answering the same question twice.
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


-- =============================================================
-- TABLE 13 : certificates
-- Auto-generated by trg_exam_submit when a student passes.
-- UNIQUE uq_cert_enrollment : one certificate per enrollment.
-- UNIQUE uq_cert_code       : UUID ensures global uniqueness.
-- Snapshots student_name and course_name at issue time so the
-- certificate remains valid even if records are renamed later.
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
    grade           VARCHAR(10)     NOT NULL,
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
-- CONSTRAINT SUMMARY
-- =============================================================
--
-- RULE                                       TYPE      WHERE
-- ──────────────────────────────────────────────────────────────
-- Unique email per tutor / student           UNIQUE    tutors, students
-- FREE price=0 / PAID price>0                CHECK     courses
-- duration_hours > 0                         CHECK     courses
-- passing_marks_percent 0–100                CHECK     courses
-- lesson_number 1–12                         CHECK     lessons
-- No duplicate lesson number per course      UNIQUE    lessons
-- Max 12 lessons per course                  TRIGGER   trg_lessons_max_12
-- TEXT content_text not null                 CHECK     lesson_contents
-- IMAGE/VIDEO content_url not null           CHECK     lesson_contents
-- amount > 0                                 CHECK     payments
-- paid_at set only when completed            CHECK     payments
-- One enrollment per student per course      UNIQUE    enrollments
-- completed_at set only when completed       CHECK     enrollments
-- Max 6 active enrollments per student       TRIGGER   trg_enrollment_before_insert
-- PAID course needs completed payment        TRIGGER   trg_enrollment_before_insert
-- Min 1 TEXT block per lesson on access      TRIGGER   trg_lesson_text_check
-- completed_at set only when is_completed=1  CHECK     progress_logs
-- Auto-complete enrollment at 12/12 lessons  TRIGGER   trg_course_auto_complete
-- marks > 0                                  CHECK     questions
-- negative_marks >= 0 if not null            CHECK     questions
-- is_correct ∈ {0,1}                         CHECK     answer_options
-- Max 6 options per question                 TRIGGER   trg_answer_options_before_insert
-- Exactly 1 correct answer (INSERT)          TRIGGER   trg_answer_options_before_insert
-- Exactly 1 correct answer (UPDATE)          TRIGGER   trg_answer_options_before_update
-- Enrollment completed before exam           TRIGGER   trg_exam_attempt_checks
-- Min 25 questions before exam starts        TRIGGER   trg_exam_attempt_checks
-- All questions have min 4 options           TRIGGER   trg_exam_attempt_checks
-- Block extra attempt if not allowed         TRIGGER   trg_exam_attempt_checks
-- Auto score + negative marking on submit    TRIGGER   trg_exam_submit
-- Auto grade on submit                       TRIGGER   trg_exam_submit
-- Auto certificate generation on pass        TRIGGER   trg_exam_submit
-- One certificate per enrollment             UNIQUE    certificates
-- UUID unique_code globally unique           UNIQUE    certificates
-- score >= 0                                 CHECK     certificates
-- All referential integrity                  FK        all tables
-- =============================================================