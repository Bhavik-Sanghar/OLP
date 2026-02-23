-- Active: 1770624771749@@127.0.0.1@3306@online_learning
-- =============================================================
--  MANUAL TEST DATA — ONLINE LEARNING PLATFORM
--  Run this AFTER online_learning_schema_v2.sql
--  
--  What we're testing:
--  ✓ Normal happy path end to end
--  ✓ Trigger: max 6 active enrollments
--  ✓ Trigger: PAID course needs payment
--  ✓ Trigger: max 12 lessons per course
--  ✓ Trigger: min 1 TEXT content per lesson on access
--  ✓ Trigger: max 6 options per question
--  ✓ Trigger: only 1 correct answer per question
--  ✓ Trigger: min 25 questions + min 4 options before exam
--  ✓ Trigger: auto score + auto certificate on submit
--  ✓ CHECK:   FREE course price must be 0
--  ✓ CHECK:   PAID course price must be > 0
-- =============================================================

USE online_learning;


-- =============================================================
-- STEP 1 : TUTORS
-- Adding 2 tutors
-- =============================================================
INSERT INTO tutors (first_name, last_name, email, password_hash, bio) VALUES
('Rahul',   'Sharma',  'rahul@teach.com',  'hash_rahul',  'Senior backend developer with 10 years experience.'),
('Priya',   'Mehta',   'priya@teach.com',  'hash_priya',  'Data science and ML instructor.');


-- =============================================================
-- STEP 2 : STUDENTS
-- Adding 3 students — we will use student 1 for full flow test
-- =============================================================
INSERT INTO students (first_name, last_name, email, password_hash) VALUES
('Arjun',   'Verma',   'arjun@mail.com',   'hash_arjun'),
('Sneha',   'Patel',   'sneha@mail.com',   'hash_sneha'),
('Rohan',   'Das',     'rohan@mail.com',   'hash_rohan');


-- =============================================================
-- STEP 3 : COURSES
-- course_id 1 = FREE course   (price must be 0)
-- course_id 2 = PAID course   (price must be > 0)
-- course_id 3 = another FREE  (used for trigger tests later)
-- =============================================================
INSERT INTO courses (tutor_id, title, description, course_type, duration_hours, price, passing_marks_percent, allow_multiple_attempts) VALUES
(1, 'MySQL Basics',          'Learn SQL from scratch.',          'FREE', 10.00,  0.00,  50.00, 1),
(1, 'Advanced MySQL',        'Indexing, triggers, performance.', 'PAID', 20.00, 999.00, 60.00, 1),
(2, 'Python for Beginners',  'Python basics and data types.',    'FREE', 8.00,   0.00,  50.00, 0);

select * from courses;
-- course 3 has allow_multiple_attempts = 0 so we can test that block later

-- ── Let's try to break CHECK constraint ──────────────────────

-- ✗ This should FAIL: FREE course with price > 0
-- INSERT INTO courses (tutor_id, title, course_type, price)
-- VALUES (1, 'Bad Course', 'FREE', 500.00);

-- ✗ This should FAIL: PAID course with price = 0
-- INSERT INTO courses (tutor_id, title, course_type, price)
-- VALUES (1, 'Another Bad Course', 'PAID', 0.00);


-- =============================================================
-- STEP 4 : LESSONS
-- Each course needs exactly 12 lessons.
-- We'll do course 1 (MySQL Basics) fully — 12 lessons.
-- Course 2 and 3 get only a few for now (we'll add rest later).
-- =============================================================

-- Course 1 : MySQL Basics — all 12 lessons
INSERT INTO lessons (course_id, lesson_number, title) VALUES
(1,  1,  'Introduction to Databases'),
(1,  2,  'Installing MySQL'),
(1,  3,  'CREATE and DROP'),
(1,  4,  'INSERT and SELECT'),
(1,  5,  'WHERE Clause'),
(1,  6,  'UPDATE and DELETE'),
(1,  7,  'JOINs'),
(1,  8,  'Aggregate Functions'),
(1,  9,  'GROUP BY and HAVING'),
(1, 10,  'Indexes and Performance'),
(1, 11,  'Views'),
(1, 12,  'Transactions');

-- ── Let's try to break the max 12 trigger ────────────────────
-- ✗ This should FAIL: course 1 already has 12 lessons
-- INSERT INTO lessons (course_id, lesson_number, title)
-- VALUES (1, 13, 'Should Not Exist');

-- Course 2 : just 3 lessons for now
INSERT INTO lessons (course_id, lesson_number, title) VALUES
(2,  1,  'Query Optimization'),
(2,  2,  'Indexing Deep Dive'),
(2,  3,  'Trigger Internals');

-- Course 3 : just 2 lessons for now
INSERT INTO lessons (course_id, lesson_number, title) VALUES
(3,  1,  'Python Setup'),
(3,  2,  'Variables and Types');

select * from lessons;

-- =============================================================
-- STEP 5 : LESSON CONTENTS
-- At least 1 TEXT block per lesson required.
-- Adding content for all 12 lessons of course 1.
-- Lesson 1 gets TEXT + IMAGE to show multi-format works.
-- Lesson 2 gets TEXT + VIDEO.
-- Rest get TEXT only (minimum requirement).
-- Course 2 and 3 lessons get TEXT only.
-- =============================================================

-- Course 1 lessons
INSERT INTO lesson_contents (lesson_id, content_type, content_text, content_url) VALUES
-- Lesson 1 (lesson_id = 1) : TEXT + IMAGE
(1, 'TEXT',  'A database is an organized collection of structured data...', NULL),
(1, 'IMAGE', NULL, 'https://cdn.example.com/img/db-overview.png'),

-- Lesson 2 (lesson_id = 2) : TEXT + VIDEO
(2, 'TEXT',  'In this lesson we will install MySQL 8 on your machine...', NULL),
(2, 'VIDEO', NULL, 'https://cdn.example.com/vid/install-mysql.mp4'),

-- Lessons 3 to 12 : TEXT only
(3,  'TEXT', 'CREATE TABLE syntax and examples...', NULL),
(4,  'TEXT', 'INSERT INTO and SELECT * explained...', NULL),
(5,  'TEXT', 'The WHERE clause filters rows based on conditions...', NULL),
(6,  'TEXT', 'UPDATE changes existing data, DELETE removes rows...', NULL),
(7,  'TEXT', 'JOINs combine rows from two or more tables...', NULL),
(8,  'TEXT', 'COUNT, SUM, AVG, MIN, MAX are aggregate functions...', NULL),
(9,  'TEXT', 'GROUP BY groups rows, HAVING filters groups...', NULL),
(10, 'TEXT', 'Indexes speed up SELECT queries dramatically...', NULL),
(11, 'TEXT', 'A VIEW is a saved query treated like a virtual table...', NULL),
(12, 'TEXT', 'Transactions ensure atomicity with COMMIT and ROLLBACK...', NULL);

-- Course 2 lessons (lesson_ids 13, 14, 15)
INSERT INTO lesson_contents (lesson_id, content_type, content_text) VALUES
(13, 'TEXT', 'Query optimization starts with EXPLAIN...'),
(14, 'TEXT', 'Indexes can be single-column or composite...'),
(15, 'TEXT', 'Triggers fire automatically on DML events...');

-- Course 3 lessons (lesson_ids 16, 17)
INSERT INTO lesson_contents (lesson_id, content_type, content_text) VALUES
(16, 'TEXT', 'Install Python 3 from python.org...'),
(17, 'TEXT', 'Variables store data. Python is dynamically typed...');

select * from lesson_contents;

-- ── Let's try to break CHECK constraints on lesson_contents ──

-- ✗ Should FAIL: TEXT type with no content_text
-- INSERT INTO lesson_contents (lesson_id, content_type, content_text)
-- VALUES (1, 'TEXT', NULL);

-- ✗ Should FAIL: IMAGE type with no content_url
-- INSERT INTO lesson_contents (lesson_id, content_type, content_url)
-- VALUES (1, 'IMAGE', NULL);


-- =============================================================
-- STEP 6 : QUESTIONS
-- Course 1 needs minimum 25 questions before exam can start.
-- Each question is mapped to a specific lesson.
-- We add exactly 25 for course 1 to hit the minimum.
-- We add only 5 for course 2 to test the "under 25" block later.
-- =============================================================

-- Course 1 questions (25 questions across lessons)
INSERT INTO questions (course_id, lesson_id, question_text, marks, negative_marks) VALUES
-- Lesson 1 questions
(1, 1, 'What is a database?',                                   1.00, NULL),
(1, 1, 'Which of these is a RDBMS?',                            1.00, 0.25),
-- Lesson 2
(1, 2, 'Which port does MySQL use by default?',                 1.00, 0.25),
(1, 2, 'Which command starts MySQL service?',                   1.00, NULL),
-- Lesson 3
(1, 3, 'What does DROP TABLE do?',                              1.00, 0.25),
(1, 3, 'Which keyword creates a new table?',                    1.00, NULL),
-- Lesson 4
(1, 4, 'Which clause retrieves all columns?',                   1.00, 0.25),
(1, 4, 'INSERT INTO requires which keyword for values?',        1.00, NULL),
-- Lesson 5
(1, 5, 'WHERE clause is used to do what?',                      1.00, 0.25),
(1, 5, 'Which operator checks for NULL values?',                1.00, NULL),
-- Lesson 6
(1, 6, 'UPDATE without WHERE will affect how many rows?',       2.00, 0.50),
(1, 6, 'DELETE removes which rows?',                            1.00, NULL),
-- Lesson 7
(1, 7, 'INNER JOIN returns what?',                              2.00, 0.50),
(1, 7, 'LEFT JOIN includes rows from which table?',             1.00, 0.25),
-- Lesson 8
(1, 8, 'What does COUNT(*) do?',                                1.00, NULL),
(1, 8, 'AVG function ignores which values?',                    1.00, 0.25),
-- Lesson 9
(1, 9, 'GROUP BY groups rows by what?',                         1.00, NULL),
(1, 9, 'HAVING filters at which level?',                        1.00, 0.25),
-- Lesson 10
(1, 10, 'What is a primary index?',                             2.00, 0.50),
(1, 10, 'EXPLAIN keyword does what?',                           1.00, NULL),
-- Lesson 11
(1, 11, 'A VIEW stores actual data?',                           1.00, 0.25),
(1, 11, 'Which command creates a view?',                        1.00, NULL),
-- Lesson 12
(1, 12, 'COMMIT makes changes what?',                           1.00, 0.25),
(1, 12, 'ROLLBACK undoes changes since last what?',             1.00, NULL),
(1, 12, 'Which property ensures all or nothing execution?',     2.00, 0.50);

-- Course 2 : only 5 questions (intentionally under 25 to test block)
INSERT INTO questions (course_id, lesson_id, question_text, marks, negative_marks) VALUES
(2, 13, 'What does EXPLAIN show?',              1.00, NULL),
(2, 13, 'Which index type is default in MySQL?',1.00, 0.25),
(2, 14, 'Composite index covers how many cols?',1.00, NULL),
(2, 14, 'Full table scan means what?',          1.00, 0.25),
(2, 15, 'Triggers run on which events?',        1.00, NULL);

select * from questions;

-- =============================================================
-- STEP 7 : ANSWER OPTIONS
-- Every question needs 4–6 options, exactly 1 correct.
-- We'll do all 25 questions of course 1.
-- Each gets exactly 4 options here for brevity.
-- =============================================================

-- question_id 1 : What is a database?
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(1, 'An organized collection of structured data', 1),
(1, 'A type of programming language',            0),
(1, 'A hardware component',                      0),
(1, 'A network protocol',                        0);

-- question_id 2 : Which of these is a RDBMS?
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(2, 'MySQL',    1),
(2, 'Python',   0),
(2, 'Linux',    0),
(2, 'Apache',   0);

-- question_id 3 : Default MySQL port
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(3, '3306', 1),
(3, '8080', 0),
(3, '5432', 0),
(3, '27017',0);

-- question_id 4 : MySQL service start command
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(4, 'sudo systemctl start mysql', 1),
(4, 'mysql --start',              0),
(4, 'start mysql service',        0),
(4, 'init mysql',                 0);

-- question_id 5 : What does DROP TABLE do
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(5, 'Deletes the table and all its data permanently', 1),
(5, 'Removes only the data but keeps structure',      0),
(5, 'Renames the table',                              0),
(5, 'Disables the table temporarily',                 0);

-- question_id 6 : keyword creates a new table
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(6, 'CREATE TABLE', 1),
(6, 'MAKE TABLE',   0),
(6, 'NEW TABLE',    0),
(6, 'BUILD TABLE',  0);

-- question_id 7 : retrieves all columns
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(7, 'SELECT *',     1),
(7, 'SELECT ALL',   0),
(7, 'GET *',        0),
(7, 'FETCH *',      0);

-- question_id 8 : INSERT INTO keyword
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(8, 'VALUES', 1),
(8, 'SET',    0),
(8, 'DATA',   0),
(8, 'INTO',   0);

-- question_id 9 : WHERE clause usage
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(9, 'Filter rows based on a condition', 1),
(9, 'Sort the result set',             0),
(9, 'Group rows together',             0),
(9, 'Join two tables',                 0);

-- question_id 10 : check for NULL
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(10, 'IS NULL',   1),
(10, '= NULL',    0),
(10, '== NULL',   0),
(10, 'NULL = ?',  0);

-- question_id 11 : UPDATE without WHERE
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(11, 'All rows in the table',   1),
(11, 'No rows',                 0),
(11, 'Only the first row',      0),
(11, 'Only the last row',       0);

-- question_id 12 : DELETE removes
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(12, 'Rows matching the WHERE condition', 1),
(12, 'The entire table',                  0),
(12, 'Only duplicate rows',               0),
(12, 'Only NULL rows',                    0);

-- question_id 13 : INNER JOIN
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(13, 'Matching rows from both tables',    1),
(13, 'All rows from left table',          0),
(13, 'All rows from right table',         0),
(13, 'All rows from both tables',         0);

-- question_id 14 : LEFT JOIN
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(14, 'Left table (all rows)',  1),
(14, 'Right table only',       0),
(14, 'Both tables equally',    0),
(14, 'Neither table',          0);

-- question_id 15 : COUNT(*)
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(15, 'Counts all rows including NULLs', 1),
(15, 'Counts only non-NULL values',     0),
(15, 'Sums numeric values',             0),
(15, 'Returns max value',               0);

-- question_id 16 : AVG ignores
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(16, 'NULL values',    1),
(16, 'Zero values',    0),
(16, 'Negative values',0),
(16, 'Nothing',        0);

-- question_id 17 : GROUP BY groups by
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(17, 'Column values',   1),
(17, 'Row count',       0),
(17, 'Table name',      0),
(17, 'Index type',      0);

-- question_id 18 : HAVING filters at
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(18, 'Group level',    1),
(18, 'Row level',      0),
(18, 'Column level',   0),
(18, 'Table level',    0);

-- question_id 19 : primary index
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(19, 'Index on the primary key column',     1),
(19, 'Index on a foreign key column',       0),
(19, 'Index created by the user manually',  0),
(19, 'An index on all columns',             0);

-- question_id 20 : EXPLAIN keyword
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(20, 'Shows the query execution plan',  1),
(20, 'Runs the query in debug mode',    0),
(20, 'Returns column definitions',      0),
(20, 'Displays table indexes only',     0);

-- question_id 21 : VIEW stores data?
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(21, 'No, it stores a query definition only',   1),
(21, 'Yes, always',                             0),
(21, 'Yes, but only temporarily',               0),
(21, 'Depends on the storage engine',           0);

-- question_id 22 : creates a view
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(22, 'CREATE VIEW',  1),
(22, 'MAKE VIEW',    0),
(22, 'ADD VIEW',     0),
(22, 'NEW VIEW',     0);

-- question_id 23 : COMMIT makes changes
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(23, 'Permanent',    1),
(23, 'Temporary',    0),
(23, 'Invisible',    0),
(23, 'Reversible',   0);

-- question_id 24 : ROLLBACK undoes since last
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(24, 'COMMIT or SAVEPOINT',    1),
(24, 'INSERT',                 0),
(24, 'SELECT',                 0),
(24, 'BEGIN',                  0);

-- question_id 25 : atomicity
INSERT INTO answer_options (question_id, option_text, is_correct) VALUES
(25, 'Atomicity',       1),
(25, 'Consistency',     0),
(25, 'Isolation',       0),
(25, 'Durability',      0);

select * from answer_options;
-- ── Test trigger: try adding 7th option to question 1 ────────
-- ✗ Should FAIL: max 6 options per question
-- FAIL-----------------------------------------------------------------------------------------------------------
-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (1, 'A seventh option', 0);

-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (1, 'A six option', 0);

-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (1, 'A five option', 0);


-- ── Test trigger: try adding second correct answer ────────────
-- ✗ Should FAIL: only 1 correct answer allowed
-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (2, 'Another correct answer', 1);


-- =============================================================
-- STEP 8 : PAYMENTS  (only for PAID enrollments)
-- Arjun (student 1) wants to enroll in course 2 (PAID).
-- Payment must be completed FIRST.
-- Sneha won't pay — so her paid enrollment will fail.
-- =============================================================
INSERT INTO payments (student_id, course_id, amount, payment_status, paid_at) VALUES
(1, 2, 999.00, 'completed', NOW());  -- Arjun paid for Advanced MySQL


-- =============================================================
-- STEP 9 : ENROLLMENTS
-- Arjun  → course 1 (FREE), course 2 (PAID, has payment)
-- Sneha  → course 1 (FREE)
-- Rohan  → course 1 (FREE)
-- =============================================================
INSERT INTO enrollments (student_id, course_id, enrollment_type) VALUES
(1, 1, 'FREE'),   -- Arjun in MySQL Basics
(1, 2, 'PAID'),   -- Arjun in Advanced MySQL (payment exists)
(2, 1, 'FREE'),   -- Sneha in MySQL Basics
(3, 1, 'FREE');   -- Rohan in MySQL Basics

-- ── Test trigger: PAID enrollment without payment ─────────────
-- ✗ Should FAIL: Sneha has no payment for course 2
-- INSERT INTO enrollments (student_id, course_id, enrollment_type)
-- VALUES (2, 2, 'PAID');

-- ── Test trigger: max 6 active enrollments ────────────────────
-- To test this properly we need to enroll Arjun in 4 more courses.
-- Let's create 4 dummy FREE courses and enroll him.
-- Once he has 6 active, the 7th should fail.

INSERT INTO courses (tutor_id, title, course_type, duration_hours,price, passing_marks_percent) VALUES
(2, 'Test Course 4', 'FREE', 15, 0.00, 50.00),
(2, 'Test Course 5', 'FREE', 11, 0.00, 50.00),
(2, 'Test Course 6', 'FREE', 10, 0.00, 50.00),
(2, 'Test Course 7', 'FREE', 12, 0.00, 50.00);

select * from courses;

INSERT INTO enrollments (student_id, course_id, enrollment_type) VALUES
(1, 4, 'FREE'),  -- Arjun active count = 3
(1, 5, 'FREE'),  -- Arjun active count = 4
(1, 6, 'FREE'),  -- Arjun active count = 5
(1, 7, 'FREE');  -- Arjun active count = 6

select * from enrollments;

-- ✗ Should FAIL: Arjun now has 6 active enrollments
-- INSERT INTO enrollments (student_id, course_id, enrollment_type)
-- VALUES (1, 3, 'FREE');


-- =============================================================
-- STEP 10 : PROGRESS LOGS
-- Arjun goes through all 12 lessons of course 1.
-- enrollment_id for Arjun + course 1 = 1
-- We first INSERT the log (accessed), then UPDATE to complete.
-- The auto-complete trigger fires on the 12th UPDATE.
-- =============================================================

-- Arjun accesses all 12 lessons
INSERT INTO progress_logs (enrollment_id, lesson_id, accessed_at) VALUES
(1,  1,  NOW()),
(1,  2,  NOW()),
(1,  3,  NOW()),
(1,  4,  NOW()),
(1,  5,  NOW()),
(1,  6,  NOW()),
(1,  7,  NOW()),
(1,  8,  NOW()),
(1,  9,  NOW()),
(1, 10,  NOW()),
(1, 11,  NOW()),
(1, 12,  NOW());

SELECT * from progress_logs;

-- ── Test trigger: access lesson with no TEXT content ──────────
-- To test this, we'd need a lesson that has no TEXT block.
-- For example if lesson 3 of course 2 had only VIDEO:
-- ✗ Should FAIL if lesson had no TEXT content block.
-- We won't add such broken data but this is where it would fire.

-- Now Arjun completes lessons one by one
-- Watch: after the 12th UPDATE the enrollment auto-completes
UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 1;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 2;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 3;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 4;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 5;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 6;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 7;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 8;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 9;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 10;

UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 11;

-- ── After this 12th UPDATE, trg_course_auto_complete fires ────
-- enrollment_id 1 status should become 'completed' automatically
UPDATE progress_logs SET is_completed = 1, completed_at = NOW()
WHERE enrollment_id = 1 AND lesson_id = 12;

-- Verify: enrollment should now show status = 'completed'
SELECT enrollment_id, status, completed_at
FROM enrollments
WHERE enrollment_id = 1;




-- =============================================================
-- STEP 11 : EXAM ATTEMPTS
-- Only after enrollment is completed can Arjun start the exam.
-- enrollment_id = 1, course_id = 1
-- =============================================================

-- ── Test trigger: attempt exam on course 2 which has only 5 questions
-- ✗ Should FAIL: course 2 has fewer than 25 questions
-- INSERT INTO exam_attempts (enrollment_id, course_id)
-- VALUES (2, 2);

-- Happy path: Arjun starts exam for course 1 (has 25 questions)
INSERT INTO exam_attempts (enrollment_id, course_id)
VALUES (1, 1);
-- attempt_id = 1


-- =============================================================
-- STEP 12 : ATTEMPT ANSWERS
-- Arjun answers all 25 questions.
-- We'll make him answer most correctly but get a few wrong
-- so we can see negative marking working.
-- Format: (attempt_id, question_id, selected_option_id)
-- Correct option IDs from our answer_options inserts above.
-- =============================================================

-- To make it easy: correct options for Q1–Q25 are at positions:
-- Q1 correct = option 1, Q2 = 5, Q3 = 9, Q4 = 13, Q5 = 17
-- Q6 = 21, Q7 = 25, Q8 = 29, Q9 = 33, Q10 = 37
-- Q11 = 41, Q12 = 45, Q13 = 49, Q14 = 53, Q15 = 57
-- Q16 = 61, Q17 = 65, Q18 = 69, Q19 = 73, Q20 = 77
-- Q21 = 81, Q22 = 85, Q23 = 89, Q24 = 93, Q25 = 97

-- Arjun answers:
-- Q1–Q20 : CORRECT
-- Q21–Q23 : WRONG (will trigger negative marking where set)
-- Q24–Q25 : CORRECT

INSERT INTO attempt_answers (attempt_id, question_id, selected_option_id) VALUES
(1,  1,  1),   -- correct
(1,  2,  5),   -- correct
(1,  3,  9),   -- correct
(1,  4,  13),  -- correct
(1,  5,  17),  -- correct
(1,  6,  21),  -- correct
(1,  7,  25),  -- correct
(1,  8,  29),  -- correct
(1,  9,  33),  -- correct
(1, 10,  37),  -- correct
(1, 11,  41),  -- correct
(1, 12,  45),  -- correct
(1, 13,  49),  -- correct
(1, 14,  53),  -- correct
(1, 15,  57),  -- correct
(1, 16,  61),  -- correct
(1, 17,  65),  -- correct
(1, 18,  69),  -- correct
(1, 19,  73),  -- correct
(1, 20,  77),  -- correct
(1, 21,  83),  -- WRONG — Q21 has negative_marks=0.25
(1, 22,  87),  -- WRONG — Q22 has negative_marks=NULL (no penalty)
(1, 23,  91),  -- WRONG — Q23 has negative_marks=0.25
(1, 24,  93),  -- correct
(1, 25,  97);  -- correct


-- =============================================================
-- STEP 13 : SUBMIT EXAM
-- UPDATE submitted_at → this fires trg_exam_submit
-- The trigger will:
--   1. Calculate total score (20 correct × 1 + 2 × 2 for Q19,Q20)
--      minus negative marks for Q21 and Q23
--   2. Set is_passed based on passing_marks_percent
--   3. If passed → auto INSERT into certificates
-- =============================================================

UPDATE exam_attempts
SET submitted_at = NOW()
WHERE attempt_id = 1;


-- =============================================================
-- VERIFICATION QUERIES
-- Run these after to confirm everything worked correctly
-- =============================================================

-- 1. Check enrollment auto-completed
SELECT student_id, course_id, status, completed_at
FROM enrollments
WHERE enrollment_id = 1;

-- 2. Check exam result and score
SELECT attempt_id, total_marks_obtained, is_passed, submitted_at
FROM exam_attempts
WHERE attempt_id = 1;

-- 3. Check certificate was auto-generated
SELECT certificate_id, student_name, course_name,
       completion_date, score, unique_code
FROM certificates
WHERE enrollment_id = 1;

-- 4. Check all progress logs for Arjun course 1
SELECT pl.lesson_id, l.title, pl.is_completed, pl.completed_at
FROM progress_logs pl
JOIN lessons l ON l.lesson_id = pl.lesson_id
WHERE pl.enrollment_id = 1;

-- 5. Check Arjun's active enrollment count
SELECT COUNT(*) AS active_enrollments
FROM enrollments
WHERE student_id = 1 AND status = 'active';


-- =============================================================
-- CONSTRAINT BREAK TESTS — UNCOMMENT ONE AT A TIME TO TEST
-- =============================================================

-- ✗ Duplicate enrollment
-- INSERT INTO enrollments (student_id, course_id, enrollment_type)
-- VALUES (1, 1, 'FREE');

-- ✗ 13th lesson on course 1
-- INSERT INTO lessons (course_id, lesson_number, title)
-- VALUES (1, 13, 'Extra Lesson');

-- ✗ Second correct answer on question 1
-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (1, 'Another correct', 1);

-- ✗ 7th option on question 1
-- INSERT INTO answer_options (question_id, option_text, is_correct)
-- VALUES (1, 'Option 7', 0);

-- ✗ Exam attempt with under 25 questions (course 2)
-- INSERT INTO exam_attempts (enrollment_id, course_id)
-- VALUES (2, 2);

-- ✗ Certificate without passing (manually, trigger should block)
-- INSERT INTO certificates (enrollment_id, attempt_id, unique_code, student_name, course_name, completion_date, score)
-- VALUES (1, 1, 'fake-code', 'Test', 'Test', CURDATE(), 0);
-- ^ this won't work because cert already exists for enrollment 1 anyway