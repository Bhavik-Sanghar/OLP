-- =============================================================
--  BULK DATA GENERATOR — ONLINE LEARNING PLATFORM
--  MySQL Workbench Compatible (no CTE execution issues)
-- =============================================================

USE online_learning_2;

SET FOREIGN_KEY_CHECKS = 0;
SET UNIQUE_CHECKS      = 0;
SET autocommit         = 0;

DROP TRIGGER IF EXISTS trg_lessons_max_12;
DROP TRIGGER IF EXISTS trg_enrollment_before_insert;
DROP TRIGGER IF EXISTS trg_lesson_text_check;
DROP TRIGGER IF EXISTS trg_course_auto_complete;
DROP TRIGGER IF EXISTS trg_answer_options_before_insert;
DROP TRIGGER IF EXISTS trg_answer_options_before_update;
DROP TRIGGER IF EXISTS trg_exam_attempt_checks;
DROP TRIGGER IF EXISTS trg_exam_submit;


-- =============================================================
-- STEP 1 : TUTORS (50)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_50;
CREATE TEMPORARY TABLE nums_50 AS
WITH RECURSIVE cte AS (
    SELECT 1 AS n UNION ALL SELECT n + 1 FROM cte WHERE n < 50
) SELECT n FROM cte;

INSERT INTO tutors (first_name, last_name, email, password_hash, bio)
SELECT
    CONCAT('Tutor', n),
    CONCAT('LastName', n),
    CONCAT('tutor', n, '@teach.com'),
    MD5(CONCAT('tutorpass', n)),
    CONCAT('Instructor #', n, ' with expertise in their field.')
FROM nums_50;

COMMIT;


-- =============================================================
-- STEP 2 : STUDENTS (500)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_500;
CREATE TEMPORARY TABLE nums_500 AS
WITH RECURSIVE cte AS (
    SELECT 1 AS n UNION ALL SELECT n + 1 FROM cte WHERE n < 500
) SELECT n FROM cte;

INSERT INTO students (first_name, last_name, email, password_hash, date_of_birth)
SELECT
    CONCAT('Student', n),
    CONCAT('Lastname', n),
    CONCAT('student', n, '@mail.com'),
    MD5(CONCAT('stupass', n)),
    DATE_ADD('1990-01-01', INTERVAL FLOOR(RAND(n) * 4380) DAY)
FROM nums_500;

COMMIT;


-- =============================================================
-- STEP 3 : COURSES (500)
-- =============================================================

INSERT INTO courses (tutor_id, title, description, course_type, duration_hours, price, passing_marks_percent, allow_multiple_attempts)
SELECT
    1 + ((n - 1) % 50) AS tutor_id,

    CONCAT('Course ', n, ' : ',
        ELT(1 + (n % 10),
            'Introduction to', 'Mastering', 'Advanced', 'Complete Guide to',
            'Fundamentals of', 'Deep Dive into', 'Practical', 'Essentials of',
            'Professional', 'Expert Level'
        ),
        ' ',
        ELT(1 + (n % 15),
            'SQL', 'Python', 'Data Analysis', 'Web Development', 'JavaScript',
            'Machine Learning', 'Cloud Computing', 'DevOps', 'Cybersecurity',
            'React', 'Node.js', 'Docker', 'Linux', 'Excel', 'Networking'
        )
    ) AS title,

    CONCAT('Comprehensive course #', n, ' covering essential concepts.') AS description,

    CASE WHEN n % 2 = 0 THEN 'PAID' ELSE 'FREE' END AS course_type,

    5 + (n % 36) AS duration_hours,

    CASE WHEN n % 2 = 0 THEN 499 + (n % 5) * 100 ELSE 0.00 END AS price,

    50 + (n % 6) * 5 AS passing_marks_percent,

    CASE WHEN n % 5 = 0 THEN 0 ELSE 1 END AS allow_multiple_attempts

FROM nums_500;

COMMIT;


-- =============================================================
-- STEP 4 : LESSONS (12 per course = 6,000)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_12;
CREATE TEMPORARY TABLE nums_12 (n INT);
INSERT INTO nums_12 VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12);

INSERT INTO lessons (course_id, lesson_number, title)
SELECT
    c.course_id,
    n.n AS lesson_number,
    ELT(n.n,
        'Introduction and Overview',
        'Core Concepts and Foundations',
        'Setting Up Your Environment',
        'Basic Techniques',
        'Intermediate Concepts',
        'Working With Real Examples',
        'Deep Dive into Advanced Topics',
        'Performance and Optimization',
        'Common Patterns and Best Practices',
        'Error Handling and Debugging',
        'Project Walkthrough',
        'Summary and Next Steps'
    ) AS title
FROM courses c
CROSS JOIN nums_12 n;

COMMIT;


-- =============================================================
-- STEP 5 : LESSON CONTENTS (1 TEXT per lesson = 6,000)
-- =============================================================

INSERT INTO lesson_contents (lesson_id, content_type, content_text)
SELECT
    l.lesson_id,
    'TEXT',
    CONCAT(
        'This lesson covers: ', l.title, '. ',
        'You will learn key concepts, see practical examples, ',
        'and understand how to apply these skills in real scenarios. ',
        'Course: ', l.course_id, ' | Lesson: ', l.lesson_number
    )
FROM lessons l;

COMMIT;


-- =============================================================
-- STEP 6 : QUESTIONS (25 per course = 12,500)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_25;
CREATE TEMPORARY TABLE nums_25 (n INT);
INSERT INTO nums_25 VALUES 
(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),
(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),
(21),(22),(23),(24),(25);

INSERT INTO questions (course_id, lesson_id, question_text, marks, negative_marks)
SELECT
    c.course_id,

    (
        SELECT l.lesson_id
        FROM lessons l
        WHERE l.course_id     = c.course_id
          AND l.lesson_number = ((n.n - 1) % 12) + 1
        LIMIT 1
    ) AS lesson_id,

    CONCAT('Q', n.n, ' for Course ', c.course_id, ': ',
        ELT(1 + (n.n % 8),
            'What is the correct definition of',
            'Which statement best describes',
            'How would you implement',
            'What is the output of',
            'Which option correctly explains',
            'What happens when you',
            'Which is the best approach for',
            'How does the system handle'
        ),
        ' topic ', n.n, '?'
    ) AS question_text,

    CASE WHEN n.n % 5 = 0 THEN 2.00 ELSE 1.00 END AS marks,

    CASE
        WHEN n.n % 3 = 0 THEN 0.25
        WHEN n.n % 3 = 1 THEN 0.50
        ELSE NULL
    END AS negative_marks

FROM courses c
CROSS JOIN nums_25 n;

COMMIT;


-- =============================================================
-- STEP 7 : ANSWER OPTIONS (4 per question = 50,000)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_4;
CREATE TEMPORARY TABLE nums_4 (n INT);
INSERT INTO nums_4 VALUES (1),(2),(3),(4);

INSERT INTO answer_options (question_id, option_text, is_correct)
SELECT
    q.question_id,
    CONCAT(
        ELT(n.n, 'Option A', 'Option B', 'Option C', 'Option D'),
        ': ',
        CASE
            WHEN n.n = 1 THEN CONCAT('Correct answer for Q', q.question_id)
            ELSE              CONCAT('Incorrect choice ', n.n - 1, ' for Q', q.question_id)
        END
    ) AS option_text,
    CASE WHEN n.n = 1 THEN 1 ELSE 0 END AS is_correct
FROM questions q
CROSS JOIN nums_4 n;

COMMIT;


-- =============================================================
-- STEP 8 : PAYMENTS (for PAID courses only)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS nums_10;
CREATE TEMPORARY TABLE nums_10 (n INT);
INSERT INTO nums_10 VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

INSERT INTO payments (student_id, course_id, amount, payment_status, paid_at)
SELECT
    s.n                             AS student_id,
    ((s.n - 1 + o.n) % 500) + 1     AS course_id,
    c.price                         AS amount,
    'completed'                     AS payment_status,
    NOW()                           AS paid_at
FROM nums_500 s
CROSS JOIN nums_10 o
JOIN courses c ON c.course_id = ((s.n - 1 + o.n) % 500) + 1
WHERE c.course_type = 'PAID';

COMMIT;


-- =============================================================
-- STEP 9 : ENROLLMENTS (10 per student = 5,000)
-- =============================================================

INSERT INTO enrollments (student_id, course_id, status, enrolled_at, completed_at)
SELECT
    s.n                             AS student_id,
    ((s.n - 1 + o.n) % 500) + 1     AS course_id,

    CASE WHEN o.n < 5 THEN 'completed' ELSE 'active' END AS status,

    DATE_SUB(NOW(), INTERVAL (90 - o.n * 8) DAY) AS enrolled_at,

    CASE
        WHEN o.n < 5 THEN DATE_SUB(NOW(), INTERVAL (30 - o.n * 5) DAY)
        ELSE NULL
    END AS completed_at

FROM nums_500 s
CROSS JOIN nums_10 o
JOIN courses c ON c.course_id = ((s.n - 1 + o.n) % 500) + 1;

COMMIT;


-- =============================================================
-- STEP 10 : PROGRESS LOGS
-- =============================================================

-- 10a : Completed enrollments (all 12 lessons done)
INSERT INTO progress_logs (enrollment_id, lesson_id, accessed_at, is_completed, completed_at)
SELECT
    e.enrollment_id,
    l.lesson_id,
    DATE_SUB(e.completed_at, INTERVAL (12 - l.lesson_number) DAY) AS accessed_at,
    1 AS is_completed,
    DATE_SUB(e.completed_at, INTERVAL (12 - l.lesson_number) DAY) AS completed_at
FROM enrollments e
JOIN lessons l ON l.course_id = e.course_id
WHERE e.status = 'completed';

COMMIT;

-- 10b : Active enrollments (partial progress)
INSERT INTO progress_logs (enrollment_id, lesson_id, accessed_at, is_completed, completed_at)
SELECT
    e.enrollment_id,
    l.lesson_id,
    DATE_SUB(NOW(), INTERVAL (12 - l.lesson_number) DAY) AS accessed_at,

    CASE WHEN l.lesson_number <= ((e.enrollment_id % 11) + 1) THEN 1 ELSE 0 END AS is_completed,

    CASE
        WHEN l.lesson_number <= ((e.enrollment_id % 11) + 1)
        THEN DATE_SUB(NOW(), INTERVAL (12 - l.lesson_number) DAY)
        ELSE NULL
    END AS completed_at

FROM enrollments e
JOIN lessons l ON l.course_id = e.course_id
WHERE e.status = 'active';

COMMIT;


-- =============================================================
-- STEP 11 : EXAM ATTEMPTS (one per completed enrollment)
-- =============================================================

INSERT INTO exam_attempts (enrollment_id, course_id, started_at, submitted_at, total_marks_obtained, is_passed)
SELECT
    e.enrollment_id,
    e.course_id,
    DATE_SUB(e.completed_at, INTERVAL 1 HOUR)       AS started_at,
    e.completed_at                                   AS submitted_at,
    ROUND(15 + ((e.enrollment_id * 7) % 13), 2)     AS total_marks_obtained,
    CASE WHEN (e.enrollment_id % 10) < 8 THEN 1 ELSE 0 END AS is_passed
FROM enrollments e
WHERE e.status = 'completed';

COMMIT;


-- =============================================================
-- STEP 12 : CERTIFICATES (for passed exams)
-- =============================================================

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
SELECT
    ea.enrollment_id,
    ea.attempt_id,
    UUID()                                              AS unique_code,
    CONCAT(s.first_name, ' ', s.last_name)             AS student_name,
    c.title                                             AS course_name,
    DATE(ea.submitted_at)                               AS completion_date,
    ea.total_marks_obtained                             AS score,

    CASE
        WHEN (ea.total_marks_obtained / 27) * 100 >= 90 THEN 'A'
        WHEN (ea.total_marks_obtained / 27) * 100 >= 75 THEN 'B'
        WHEN (ea.total_marks_obtained / 27) * 100 >= 60 THEN 'C'
        WHEN (ea.total_marks_obtained / 27) * 100 >= 50 THEN 'D'
        ELSE 'F'
    END AS grade

FROM exam_attempts ea
JOIN enrollments e ON e.enrollment_id = ea.enrollment_id
JOIN students    s ON s.student_id    = e.student_id
JOIN courses     c ON c.course_id     = ea.course_id
WHERE ea.is_passed = 1;

COMMIT;


-- Restore settings
SET FOREIGN_KEY_CHECKS = 1;
SET UNIQUE_CHECKS      = 1;
SET autocommit         = 1;


-- =============================================================
-- RECREATE TRIGGERS
-- =============================================================

DELIMITER $$

CREATE TRIGGER trg_lessons_max_12
BEFORE INSERT ON lessons
FOR EACH ROW
BEGIN
    DECLARE v_count INT;
    SELECT COUNT(*) INTO v_count FROM lessons WHERE course_id = NEW.course_id;
    IF v_count >= 12 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A course cannot have more than 12 lessons.';
    END IF;
END$$

CREATE TRIGGER trg_enrollment_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
BEGIN
    DECLARE v_active_count INT;
    DECLARE v_course_type ENUM('FREE','PAID');
    DECLARE v_payment_count INT;
    
    SELECT COUNT(*) INTO v_active_count FROM enrollments WHERE student_id = NEW.student_id AND status = 'active';
    IF v_active_count >= 6 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Student already has 6 active courses.';
    END IF;
    
    SELECT course_type INTO v_course_type FROM courses WHERE course_id = NEW.course_id;
    IF v_course_type = 'PAID' THEN
        SELECT COUNT(*) INTO v_payment_count FROM payments 
        WHERE student_id = NEW.student_id AND course_id = NEW.course_id AND payment_status = 'completed';
        IF v_payment_count = 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Payment required for paid course.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_lesson_text_check
BEFORE INSERT ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_text_count INT;
    SELECT COUNT(*) INTO v_text_count FROM lesson_contents WHERE lesson_id = NEW.lesson_id AND content_type = 'TEXT';
    IF v_text_count = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lesson needs at least one TEXT content.';
    END IF;
END$$

CREATE TRIGGER trg_course_auto_complete
AFTER UPDATE ON progress_logs
FOR EACH ROW
BEGIN
    DECLARE v_done INT;
    DECLARE v_course INT UNSIGNED;
    IF NEW.is_completed = 1 AND OLD.is_completed = 0 THEN
        SELECT course_id INTO v_course FROM enrollments WHERE enrollment_id = NEW.enrollment_id;
        SELECT COUNT(*) INTO v_done FROM progress_logs pl JOIN lessons l ON l.lesson_id = pl.lesson_id
        WHERE pl.enrollment_id = NEW.enrollment_id AND pl.is_completed = 1 AND l.course_id = v_course;
        IF v_done = 12 THEN
            UPDATE enrollments SET status = 'completed', completed_at = NOW() WHERE enrollment_id = NEW.enrollment_id;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_answer_options_before_insert
BEFORE INSERT ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_opt_count INT;
    DECLARE v_correct_count INT;
    SELECT COUNT(*) INTO v_opt_count FROM answer_options WHERE question_id = NEW.question_id;
    IF v_opt_count >= 6 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Max 6 options per question.';
    END IF;
    IF NEW.is_correct = 1 THEN
        SELECT COUNT(*) INTO v_correct_count FROM answer_options WHERE question_id = NEW.question_id AND is_correct = 1;
        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only 1 correct answer allowed.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_answer_options_before_update
BEFORE UPDATE ON answer_options
FOR EACH ROW
BEGIN
    DECLARE v_correct_count INT;
    IF NEW.is_correct = 1 AND OLD.is_correct = 0 THEN
        SELECT COUNT(*) INTO v_correct_count FROM answer_options 
        WHERE question_id = NEW.question_id AND is_correct = 1 AND option_id != OLD.option_id;
        IF v_correct_count >= 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only 1 correct answer allowed.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_exam_attempt_checks
BEFORE INSERT ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_status ENUM('active','completed','abandoned');
    DECLARE v_question_count INT;
    DECLARE v_under_4 INT;
    DECLARE v_multi_attempt TINYINT(1);
    DECLARE v_attempt_count INT;
    
    SELECT status INTO v_status FROM enrollments WHERE enrollment_id = NEW.enrollment_id;
    IF v_status != 'completed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Complete all lessons first.';
    END IF;
    
    SELECT COUNT(*) INTO v_question_count FROM questions WHERE course_id = NEW.course_id;
    IF v_question_count < 25 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Course needs 25+ questions.';
    END IF;
    
    SELECT COUNT(*) INTO v_under_4 FROM questions q WHERE q.course_id = NEW.course_id
    AND (SELECT COUNT(*) FROM answer_options ao WHERE ao.question_id = q.question_id) < 4;
    IF v_under_4 > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'All questions need 4+ options.';
    END IF;
    
    SELECT allow_multiple_attempts INTO v_multi_attempt FROM courses WHERE course_id = NEW.course_id;
    IF v_multi_attempt = 0 THEN
        SELECT COUNT(*) INTO v_attempt_count FROM exam_attempts 
        WHERE enrollment_id = NEW.enrollment_id AND course_id = NEW.course_id;
        IF v_attempt_count >= 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Multiple attempts not allowed.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_exam_submit
AFTER UPDATE ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_obtained DECIMAL(8,2) DEFAULT 0;
    DECLARE v_max DECIMAL(8,2) DEFAULT 0;
    DECLARE v_pass_pct DECIMAL(5,2);
    DECLARE v_score_pct DECIMAL(8,4);
    DECLARE v_passed TINYINT(1);
    DECLARE v_grade VARCHAR(10);
    DECLARE v_student_id INT UNSIGNED;
    DECLARE v_student_name VARCHAR(255);
    DECLARE v_course_name VARCHAR(255);
    
    IF NEW.submitted_at IS NOT NULL AND OLD.submitted_at IS NULL AND OLD.is_passed IS NULL THEN
        SELECT COALESCE(SUM(q.marks), 0) INTO v_obtained FROM attempt_answers aa
        JOIN answer_options ao ON ao.option_id = aa.selected_option_id
        JOIN questions q ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id AND ao.is_correct = 1;
        
        SELECT v_obtained - COALESCE(SUM(q.negative_marks), 0) INTO v_obtained FROM attempt_answers aa
        JOIN answer_options ao ON ao.option_id = aa.selected_option_id
        JOIN questions q ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id AND ao.is_correct = 0 AND q.negative_marks IS NOT NULL;
        
        IF v_obtained < 0 THEN SET v_obtained = 0; END IF;
        
        SELECT COALESCE(SUM(marks), 0) INTO v_max FROM questions WHERE course_id = NEW.course_id;
        SELECT passing_marks_percent INTO v_pass_pct FROM courses WHERE course_id = NEW.course_id;
        
        SET v_score_pct = IF(v_max > 0, (v_obtained / v_max) * 100, 0);
        SET v_passed = IF(v_score_pct >= v_pass_pct, 1, 0);
        SET v_grade = CASE WHEN v_score_pct >= 90 THEN 'A' WHEN v_score_pct >= 75 THEN 'B' 
                           WHEN v_score_pct >= 60 THEN 'C' WHEN v_score_pct >= v_pass_pct THEN 'D' ELSE 'F' END;
        
        UPDATE exam_attempts SET total_marks_obtained = v_obtained, is_passed = v_passed WHERE attempt_id = NEW.attempt_id;
        
        IF v_passed = 1 THEN
            SELECT e.student_id INTO v_student_id FROM enrollments e WHERE e.enrollment_id = NEW.enrollment_id;
            SELECT CONCAT(s.first_name, ' ', s.last_name) INTO v_student_name FROM students s WHERE s.student_id = v_student_id;
            SELECT c.title INTO v_course_name FROM courses c WHERE c.course_id = NEW.course_id;
            
            INSERT INTO certificates (enrollment_id, attempt_id, unique_code, student_name, course_name, completion_date, score, grade)
            VALUES (NEW.enrollment_id, NEW.attempt_id, UUID(), v_student_name, v_course_name, CURDATE(), v_obtained, v_grade);
        END IF;
    END IF;
END$$

DELIMITER ;

-- =============================================================
-- Row counts for all main tables
-- =============================================================

SELECT 'tutors' AS table_name, COUNT(*) AS row_count FROM tutors
UNION ALL
SELECT 'students', COUNT(*) FROM students
UNION ALL
SELECT 'courses', COUNT(*) FROM courses
UNION ALL
SELECT 'lessons', COUNT(*) FROM lessons
UNION ALL
SELECT 'lesson_contents', COUNT(*) FROM lesson_contents
UNION ALL
SELECT 'questions', COUNT(*) FROM questions
UNION ALL
SELECT 'answer_options', COUNT(*) FROM answer_options
UNION ALL
SELECT 'payments', COUNT(*) FROM payments
UNION ALL
SELECT 'enrollments', COUNT(*) FROM enrollments
UNION ALL
SELECT 'progress_logs', COUNT(*) FROM progress_logs
UNION ALL
SELECT 'exam_attempts', COUNT(*) FROM exam_attempts
UNION ALL
SELECT 'certificates', COUNT(*) FROM certificates;

-- Status message
SELECT 'Data generation completed successfully!' AS status;
