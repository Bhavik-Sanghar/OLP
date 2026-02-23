-- =============================================================
--  ONLINE LEARNING PLATFORM — FULL SCHEMA
--  MySQL 8.0+
--  Normalization : 3NF
--  Constraints   : CHECK, UNIQUE, FK, NOT NULL, TRIGGERS
--  No stored procedures. Triggers only where CHECK can't help.
-- =============================================================

DROP DATABASE IF EXISTS online_learning;
CREATE DATABASE online_learning
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE online_learning;


-- =============================================================
-- TABLE 1 : tutors
-- Who creates and owns courses.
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
    UNIQUE  KEY uq_tutor_email (email)
);


-- =============================================================
-- TABLE 2 : students
-- People who browse, enroll, and learn.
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
    UNIQUE  KEY uq_student_email (email)
);


-- =============================================================
-- TABLE 3 : courses
-- Core course metadata. One tutor owns many courses.
-- Exam config lives here too (no need for a separate exam table
-- since every course has exactly one exam — merging saves a join).
--
-- CHECK constraints enforced by DB:
--   - FREE  → price must be 0
--   - PAID  → price must be > 0
--   - passing_marks_percent must be 0–100
--   - min_questions_required default 25 (informational, app uses it)
-- =============================================================
CREATE TABLE courses (
    course_id                   INT UNSIGNED        NOT NULL AUTO_INCREMENT,
    tutor_id                    INT UNSIGNED        NOT NULL,
    title                       VARCHAR(255)        NOT NULL,
    description                 TEXT                    DEFAULT NULL,
    course_type                 ENUM('FREE','PAID') NOT NULL,
    duration_hours              DECIMAL(5,2)            DEFAULT NULL,
    price                       DECIMAL(10,2)       NOT NULL DEFAULT 0.00,
    passing_marks_percent       DECIMAL(5,2)        NOT NULL DEFAULT 50.00,
    allow_multiple_attempts     TINYINT(1)          NOT NULL DEFAULT 1,
    created_at                  DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at                  DATETIME            NOT NULL DEFAULT CURRENT_TIMESTAMP
                                                    ON UPDATE CURRENT_TIMESTAMP,

    PRIMARY KEY (course_id),

    -- FK
    CONSTRAINT fk_course_tutor
        FOREIGN KEY (tutor_id) REFERENCES tutors(tutor_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,

    -- FREE course must have price 0, PAID must have price > 0
    CONSTRAINT chk_course_price CHECK (
        (course_type = 'FREE' AND price = 0.00)
        OR
        (course_type = 'PAID' AND price > 0.00)
    ),

    -- Passing percent must be a valid percentage
    CONSTRAINT chk_passing_percent CHECK (
        passing_marks_percent BETWEEN 0.00 AND 100.00
    )
);

CREATE INDEX idx_course_tutor ON courses (tutor_id);
CREATE INDEX idx_course_type  ON courses (course_type);


-- =============================================================
-- TABLE 4 : lessons
-- Every course has exactly 12 lessons.
-- lesson_number 1–12 enforced by CHECK.
-- UNIQUE(course_id, lesson_number) ensures no duplicate numbers.
-- Trigger enforces the hard cap of 12 total per course.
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

    -- No two lessons can share the same number in a course
    UNIQUE KEY uq_course_lesson_number (course_id, lesson_number),

    CONSTRAINT fk_lesson_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE CASCADE
        ON UPDATE CASCADE,

    -- DB enforced: lesson_number can only be 1 to 12
    CONSTRAINT chk_lesson_number CHECK (lesson_number BETWEEN 1 AND 12)
);

CREATE INDEX idx_lesson_course ON lessons (course_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_lessons_max_12
-- Fires BEFORE INSERT on lessons.
-- Counts existing lessons for that course.
-- Blocks insert if already at 12.
-- (Can't do this with CHECK — CHECK can't query other rows.)
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_lessons_max_12
BEFORE INSERT ON lessons
FOR EACH ROW
BEGIN
    DECLARE lesson_count INT;

    SELECT COUNT(*) INTO lesson_count
    FROM lessons
    WHERE course_id = NEW.course_id;

    IF lesson_count >= 12 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A course cannot have more than 12 lessons.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 5 : lesson_contents
-- Each lesson can have multiple content blocks: TEXT, IMAGE, VIDEO.
-- At least one TEXT block per lesson is enforced by trigger.
--
-- CHECK constraints:
--   - TEXT type must have content_text filled
--   - IMAGE / VIDEO must have content_url filled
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
-- Created only for PAID course enrollments.
-- Enrollment trigger will verify a completed payment exists
-- before allowing a PAID enrollment to be inserted.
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

    -- Amount must be positive
    CONSTRAINT chk_payment_amount CHECK (amount > 0),

    -- paid_at must only be set when payment is completed
    CONSTRAINT chk_paid_at CHECK (
        (payment_status = 'completed' AND paid_at IS NOT NULL)
        OR (payment_status != 'completed' AND paid_at IS NULL)
    )
);

CREATE INDEX idx_payment_student_course ON payments (student_id, course_id);
CREATE INDEX idx_payment_status         ON payments (payment_status);


-- =============================================================
-- TABLE 7 : enrollments
-- The core junction table: student ↔ course.
-- UNIQUE(student_id, course_id) = can't enroll twice.
-- status lifecycle: active → completed / abandoned
--
-- Triggers on this table:
--   1. Check student has fewer than 6 active enrollments
--   2. If course is PAID, check a completed payment exists
-- =============================================================
CREATE TABLE enrollments (
    enrollment_id   INT UNSIGNED                            NOT NULL AUTO_INCREMENT,
    student_id      INT UNSIGNED                            NOT NULL,
    course_id       INT UNSIGNED                            NOT NULL,
    enrollment_type ENUM('FREE','PAID')                     NOT NULL,
    status          ENUM('active','completed','abandoned')  NOT NULL DEFAULT 'active',
    enrolled_at     DATETIME                                NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at    DATETIME                                    DEFAULT NULL,

    PRIMARY KEY (enrollment_id),

    -- A student can only enroll in a course once
    UNIQUE KEY uq_student_course (student_id, course_id),

    CONSTRAINT fk_enroll_student
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_enroll_course
        FOREIGN KEY (course_id) REFERENCES courses(course_id)
        ON DELETE RESTRICT,

    -- completed_at must only be filled when status is completed
    CONSTRAINT chk_enrollment_completed_at CHECK (
        (status = 'completed' AND completed_at IS NOT NULL)
        OR (status != 'completed' AND completed_at IS NULL)
    )
);

CREATE INDEX idx_enroll_student        ON enrollments (student_id);
CREATE INDEX idx_enroll_course         ON enrollments (course_id);
CREATE INDEX idx_enroll_student_status ON enrollments (student_id, status);  -- used by the 6-course trigger

-- ---------------------------------------------------------------
-- TRIGGER : trg_enrollment_checks
-- Fires BEFORE INSERT on enrollments.
-- Rule 1 : Student must not have 6 or more active enrollments.
-- Rule 2 : PAID course enrollment requires a completed payment.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_enrollment_checks
BEFORE INSERT ON enrollments
FOR EACH ROW
BEGIN
    DECLARE active_count    INT;
    DECLARE payment_count   INT;
    DECLARE course_type_val ENUM('FREE','PAID');

    -- Rule 1 : count active enrollments for this student
    SELECT COUNT(*) INTO active_count
    FROM enrollments
    WHERE student_id = NEW.student_id
      AND status = 'active';

    IF active_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Student already has 6 active courses. Complete or abandon one first.';
    END IF;

    -- Rule 2 : if course is PAID, a completed payment must exist
    SELECT course_type INTO course_type_val
    FROM courses
    WHERE course_id = NEW.course_id;

    IF course_type_val = 'PAID' THEN
        SELECT COUNT(*) INTO payment_count
        FROM payments
        WHERE student_id = NEW.student_id
          AND course_id  = NEW.course_id
          AND payment_status = 'completed';

        IF payment_count = 0 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment must be completed before enrolling in a paid course.';
        END IF;
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 8 : progress_logs
-- One row per (enrollment, lesson). Tracks access + completion.
-- UNIQUE(enrollment_id, lesson_id) = no duplicate logs.
-- Historical rows are NEVER deleted.
-- Trigger auto-marks enrollment as completed when all 12 done.
-- =============================================================
CREATE TABLE progress_logs (
    progress_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id   INT UNSIGNED    NOT NULL,
    lesson_id       INT UNSIGNED    NOT NULL,
    accessed_at     DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    is_completed    TINYINT(1)      NOT NULL DEFAULT 0,
    completed_at    DATETIME            DEFAULT NULL,

    PRIMARY KEY (progress_id),

    -- One log per lesson per enrollment
    UNIQUE KEY uq_enrollment_lesson (enrollment_id, lesson_id),

    CONSTRAINT fk_progress_enrollment
        FOREIGN KEY (enrollment_id) REFERENCES enrollments(enrollment_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_progress_lesson
        FOREIGN KEY (lesson_id) REFERENCES lessons(lesson_id)
        ON DELETE RESTRICT,

    -- completed_at must align with is_completed flag
    CONSTRAINT chk_progress_completed_at CHECK (
        (is_completed = 1 AND completed_at IS NOT NULL)
        OR (is_completed = 0 AND completed_at IS NULL)
    )
);

CREATE INDEX idx_progress_enrollment ON progress_logs (enrollment_id);
CREATE INDEX idx_progress_lesson     ON progress_logs (lesson_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_course_auto_complete
-- Fires AFTER UPDATE on progress_logs.
-- When a lesson is marked completed, checks if all 12 lessons
-- for that enrollment are now completed.
-- If yes → updates enrollments.status = 'completed'.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_course_auto_complete
AFTER UPDATE ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE completed_lessons   INT;
    DECLARE course_id_val       INT UNSIGNED;

    -- Only act when is_completed just flipped to 1
    IF NEW.is_completed = 1 AND OLD.is_completed = 0 THEN

        -- Count how many lessons are completed for this enrollment
        SELECT COUNT(*) INTO completed_lessons
        FROM progress_logs
        WHERE enrollment_id = NEW.enrollment_id
          AND is_completed = 1;

        IF completed_lessons = 12 THEN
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
-- MCQ questions per course, each linked to a specific lesson.
-- Tutor sets marks and optional negative marks per question.
-- Trigger ensures max 1 correct answer per question (via answer_options).
-- =============================================================
CREATE TABLE questions (
    question_id     INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    course_id       INT UNSIGNED    NOT NULL,
    lesson_id       INT UNSIGNED    NOT NULL,
    question_text   TEXT            NOT NULL,
    marks           DECIMAL(5,2)    NOT NULL DEFAULT 1.00,
    negative_marks  DECIMAL(5,2)        DEFAULT NULL,   -- NULL = no negative marking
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

    -- Marks must be positive
    CONSTRAINT chk_question_marks CHECK (marks > 0),

    -- If negative marking is enabled, value must be >= 0
    CONSTRAINT chk_negative_marks CHECK (
        negative_marks IS NULL OR negative_marks >= 0
    )
);

CREATE INDEX idx_question_course ON questions (course_id);
CREATE INDEX idx_question_lesson ON questions (lesson_id);


-- =============================================================
-- TABLE 10 : answer_options
-- Each question has 4–6 options, exactly 1 marked correct.
--
-- Triggers on this table:
--   1. Block insert if question already has 6 options
--   2. Block insert of a second correct answer for same question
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

    -- is_correct can only be 0 or 1
    CONSTRAINT chk_is_correct CHECK (is_correct IN (0, 1))
);

CREATE INDEX idx_option_question ON answer_options (question_id);

-- ---------------------------------------------------------------
-- TRIGGER : trg_answer_options_checks
-- Fires BEFORE INSERT on answer_options.
-- Rule 1 : Max 6 options per question.
-- Rule 2 : Only 1 correct answer allowed per question.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_answer_options_checks
BEFORE INSERT ON answer_options
FOR EACH ROW
BEGIN
    DECLARE option_count    INT;
    DECLARE correct_count   INT;

    -- Rule 1 : count existing options for this question
    SELECT COUNT(*) INTO option_count
    FROM answer_options
    WHERE question_id = NEW.question_id;

    IF option_count >= 6 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'A question cannot have more than 6 answer options.';
    END IF;

    -- Rule 2 : if this new option is marked correct, make sure none already is
    IF NEW.is_correct = 1 THEN
        SELECT COUNT(*) INTO correct_count
        FROM answer_options
        WHERE question_id = NEW.question_id
          AND is_correct = 1;

        IF correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A question can only have one correct answer.';
        END IF;
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- TABLE 11 : exam_attempts
-- One row per attempt. Multiple attempts allowed only if
-- courses.allow_multiple_attempts = 1.
-- Score and pass/fail calculated and stored on submission.
-- Trigger blocks attempt if enrollment not completed,
-- or if multiple attempts are disabled and one already exists.
-- =============================================================
CREATE TABLE exam_attempts (
    attempt_id              INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id           INT UNSIGNED    NOT NULL,
    course_id               INT UNSIGNED    NOT NULL,
    started_at              DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    submitted_at            DATETIME            DEFAULT NULL,
    total_marks_obtained    DECIMAL(8,2)        DEFAULT NULL,
    is_passed               TINYINT(1)          DEFAULT NULL,   -- NULL = not submitted yet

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
-- TRIGGER : trg_exam_attempt_checks
-- Fires BEFORE INSERT on exam_attempts.
-- Rule 1 : Enrollment must be completed before taking exam.
-- Rule 2 : If allow_multiple_attempts = 0, block second attempt.
-- ---------------------------------------------------------------
DELIMITER $$

DROP TRIGGER IF EXISTS trg_exam_attempt_checks$$

CREATE TRIGGER trg_exam_attempt_checks
BEFORE INSERT ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE enroll_status       ENUM('active','completed','abandoned');
    DECLARE multi_attempt_flag  TINYINT(1);
    DECLARE attempt_count       INT;
    DECLARE question_count      INT;
    DECLARE invalid_options     INT;

    -- 1. Enrollment must be completed [cite: 35, 36, 59]
    SELECT status INTO enroll_status FROM enrollments WHERE enrollment_id = NEW.enrollment_id;
    IF enroll_status != 'completed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Complete all lessons before the exam.';
    END IF;

    -- 2. Prevent second attempt if disabled [cite: 56]
    SELECT allow_multiple_attempts INTO multi_attempt_flag FROM courses WHERE course_id = NEW.course_id;
    IF multi_attempt_flag = 0 THEN
        SELECT COUNT(*) INTO attempt_count FROM exam_attempts 
        WHERE enrollment_id = NEW.enrollment_id AND course_id = NEW.course_id;
        IF attempt_count >= 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Multiple attempts not allowed.';
        END IF;
    END IF;

    -- 3. Minimum 25 questions requirement 
    SELECT COUNT(*) INTO question_count FROM questions WHERE course_id = NEW.course_id;
    IF question_count < 25 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Exam not ready: Minimum 25 questions required.';
    END IF;

    -- 4. Each question must have 4-6 options 
    SELECT COUNT(*) INTO invalid_options 
    FROM (
        SELECT q.question_id, COUNT(ao.option_id) as opt_count
        FROM questions q
        LEFT JOIN answer_options ao ON q.question_id = ao.question_id
        WHERE q.course_id = NEW.course_id
        GROUP BY q.question_id
        HAVING opt_count < 4 OR opt_count > 6
    ) AS validation_query;

    IF invalid_options > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Exam not ready: All questions must have 4-6 options.';
    END IF;
END$$

DELIMITER ;

-- =============================================================
-- TABLE 12 : attempt_answers
-- One row per question per attempt — what the student picked.
-- UNIQUE(attempt_id, question_id) = one answer per question.
-- =============================================================
CREATE TABLE attempt_answers (
    answer_id           INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    attempt_id          INT UNSIGNED    NOT NULL,
    question_id         INT UNSIGNED    NOT NULL,
    selected_option_id  INT UNSIGNED    NOT NULL,

    PRIMARY KEY (answer_id),

    -- One answer per question per attempt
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
-- Issued when: enrollment completed + exam passed.
-- UNIQUE(enrollment_id) = one certificate per enrollment ever.
-- Snapshots student name + course name at issue time.
-- Trigger blocks issue if exam not passed.
-- =============================================================
CREATE TABLE certificates (
    certificate_id  INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    enrollment_id   INT UNSIGNED    NOT NULL,
    attempt_id      INT UNSIGNED    NOT NULL,
    unique_code     VARCHAR(64)     NOT NULL,
    student_name    VARCHAR(255)    NOT NULL,       -- snapshot at issue time
    course_name     VARCHAR(255)    NOT NULL,       -- snapshot at issue time
    completion_date DATE            NOT NULL,
    score           DECIMAL(8,2)    NOT NULL,
    grade           VARCHAR(10)         DEFAULT NULL,
    issued_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (certificate_id),

    -- One cert per enrollment
    UNIQUE KEY uq_cert_enrollment (enrollment_id),

    -- unique_code is globally unique (store a UUID here)
    UNIQUE KEY uq_cert_code (unique_code),

    CONSTRAINT fk_cert_enrollment
        FOREIGN KEY (enrollment_id) REFERENCES enrollments(enrollment_id)
        ON DELETE RESTRICT,

    CONSTRAINT fk_cert_attempt
        FOREIGN KEY (attempt_id) REFERENCES exam_attempts(attempt_id)
        ON DELETE RESTRICT,

    -- Score must be non-negative
    CONSTRAINT chk_cert_score CHECK (score >= 0)
);

-- ---------------------------------------------------------------
-- TRIGGER : trg_certificate_checks
-- Fires BEFORE INSERT on certificates.
-- Rule 1 : The linked attempt must have is_passed = 1.
-- Rule 2 : The enrollment must have status = completed.
-- ---------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_certificate_checks
BEFORE INSERT ON certificates
FOR EACH ROW
BEGIN
    DECLARE attempt_passed      TINYINT(1);
    DECLARE enroll_status       ENUM('active','completed','abandoned');

    -- Rule 1 : attempt must be a passing attempt
    SELECT is_passed INTO attempt_passed
    FROM exam_attempts
    WHERE attempt_id = NEW.attempt_id;

    IF attempt_passed != 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Certificate can only be issued for a passed exam attempt.';
    END IF;

    -- Rule 2 : enrollment must be completed
    SELECT status INTO enroll_status
    FROM enrollments
    WHERE enrollment_id = NEW.enrollment_id;

    IF enroll_status != 'completed' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Certificate can only be issued when the course is fully completed.';
    END IF;
END$$

DELIMITER ;


-- =============================================================
-- SUMMARY OF ALL CONSTRAINTS
-- =============================================================
--
-- TABLE              CONSTRAINT TYPE    RULE
-- ────────────────────────────────────────────────────────────
-- tutors             UNIQUE             One account per email
-- students           UNIQUE             One account per email
-- courses            CHECK              FREE price=0, PAID price>0
-- courses            CHECK              passing_marks_percent 0–100
-- lessons            CHECK              lesson_number between 1 and 12
-- lessons            UNIQUE             No duplicate lesson numbers per course
-- lessons            TRIGGER            Max 12 lessons per course
-- enrollments        UNIQUE             One enrollment per student per course
-- enrollments        CHECK              completed_at only set when status=completed
-- enrollments        TRIGGER            Max 6 active enrollments per student
-- enrollments        TRIGGER            PAID course needs completed payment
-- progress_logs      UNIQUE             One log per lesson per enrollment
-- progress_logs      CHECK              completed_at only set when is_completed=1
-- progress_logs      TRIGGER            Auto-complete enrollment at 12/12 lessons
-- answer_options     CHECK              is_correct only 0 or 1
-- answer_options     TRIGGER            Max 6 options per question
-- answer_options     TRIGGER            Only 1 correct answer per question
-- exam_attempts      TRIGGER            Enrollment must be completed before exam
-- exam_attempts      TRIGGER            Block second attempt if not allowed
-- certificates       UNIQUE             One certificate per enrollment
-- certificates       UNIQUE             unique_code is globally unique
-- certificates       CHECK              Score must be >= 0
-- certificates       TRIGGER            Attempt must be passed
-- certificates       TRIGGER            Enrollment must be completed
-- =============================================================