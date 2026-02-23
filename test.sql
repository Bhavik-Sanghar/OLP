-- =============================================================
--  OLP DESIGN TEST SUITE
--  Tests every requirement from the DBMS Phase 1 specification.
--  Run against: online_learning_2 (after bulk data load)
--
--  HOW TO READ RESULTS
--  Each test prints a label + a "result" column.
--  PASS  = requirement satisfied by the design
--  FAIL  = design flaw found  ← investigate these
--  Some tests show a COUNT or sample rows instead of PASS/FAIL
--  — those are labelled [INSPECT] and need your eyes.
-- =============================================================

USE online_learning_2;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 1 : STUDENT REGISTRATION & ENROLLMENT
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 1.1 : Students table exists and has data
-- REQ : "system must allow students to register and maintain profiles"
-- -------------------------------------------------------------
SELECT
    '1.1 Students table populated'          AS test,
    IF(COUNT(*) >= 500, 'PASS', 'FAIL')    AS result,
    COUNT(*)                                AS row_count
FROM students;


-- -------------------------------------------------------------
-- TEST 1.2 : Student email uniqueness enforced
-- REQ : unique profiles per student
-- -------------------------------------------------------------
SELECT
    '1.2 No duplicate student emails'   AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')    AS result,
    COUNT(*)                            AS duplicates_found
FROM (
    SELECT email, COUNT(*) AS cnt
    FROM students
    GROUP BY email
    HAVING cnt > 1
) dupes;


-- -------------------------------------------------------------
-- TEST 1.3 : Free courses need no payment before enrollment
-- REQ : "Free courses — no payment workflow required"
-- [INSPECT] Expect 0 rows — free-course enrollments without payment
-- -------------------------------------------------------------
SELECT '1.3 Free course enrollments — no payment needed [INSPECT]' AS test;
SELECT
    e.enrollment_id,
    e.student_id,
    e.course_id,
    c.course_type,
    p.payment_id
FROM enrollments e
JOIN courses c ON c.course_id = e.course_id
LEFT JOIN payments p
    ON  p.student_id      = e.student_id
    AND p.course_id       = e.course_id
    AND p.payment_status  = 'completed'
WHERE c.course_type = 'FREE'
LIMIT 10;


-- -------------------------------------------------------------
-- TEST 1.4 : Paid courses require completed payment
-- REQ : "payment must be completed before enrollment"
-- Should find 0 paid enrollments without a completed payment row
-- -------------------------------------------------------------
SELECT
    '1.4 No paid enrollment without completed payment'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS violations
FROM enrollments e
JOIN courses c ON c.course_id = e.course_id
WHERE c.course_type = 'PAID'
  AND NOT EXISTS (
      SELECT 1 FROM payments p
      WHERE p.student_id     = e.student_id
        AND p.course_id      = e.course_id
        AND p.payment_status = 'completed'
  );


-- -------------------------------------------------------------
-- TEST 1.5 : Enrollment record distinguishes free vs paid
-- REQ : "must clearly distinguish between free and paid subscriptions"
-- [INSPECT] Shows enrollment mix by course type
-- -------------------------------------------------------------
SELECT '1.5 Enrollment split by course type [INSPECT]' AS test;
SELECT
    c.course_type,
    COUNT(*)            AS enrollment_count
FROM enrollments e
JOIN courses c ON c.course_id = e.course_id
GROUP BY c.course_type;


-- -------------------------------------------------------------
-- TEST 1.6 : Hard cap — no student exceeds 6 ACTIVE enrollments
-- REQ : "A student must not have more than 6 active courses"
-- -------------------------------------------------------------
SELECT
    '1.6 No student has >6 active enrollments'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS violating_students
FROM (
    SELECT student_id, COUNT(*) AS active_cnt
    FROM enrollments
    WHERE status = 'active'
    GROUP BY student_id
    HAVING active_cnt > 6
) v;


-- -------------------------------------------------------------
-- TEST 1.7 : Trigger trg_enrollment_before_insert exists
-- REQ : "system must enforce this rule at the database level"
-- -------------------------------------------------------------
SELECT
    '1.7 Enrollment trigger exists'         AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')        AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_enrollment_before_insert';


-- -------------------------------------------------------------
-- TEST 1.8 : Trigger ACTUALLY blocks a 7th active enrollment
-- REQ : enforcement at database level (not just data check)
-- Tries to insert a 7th active enrollment for a student who
-- already has 6. Expects an error (the INSERT will fail).
-- -------------------------------------------------------------
SELECT '1.8 Trigger blocks 7th active enrollment — live test' AS test;

-- Find a student with exactly 6 active enrollments to use as guinea pig
SET @test_student = (
    SELECT student_id FROM enrollments
    WHERE status = 'active'
    GROUP BY student_id
    HAVING COUNT(*) = 6
    LIMIT 1
);

-- Find a course this student is NOT already enrolled in
SET @test_course = (
    SELECT course_id FROM courses
    WHERE course_id NOT IN (
        SELECT course_id FROM enrollments WHERE student_id = @test_student
    )
    AND course_type = 'FREE'
    LIMIT 1
);

SELECT
    'Attempting 7th active enrollment for student' AS info,
    @test_student                                  AS student_id,
    @test_course                                   AS target_course;

-- This INSERT should be BLOCKED by the trigger.
-- If it succeeds, the trigger is broken → design flaw.
BEGIN;
    INSERT INTO enrollments (student_id, course_id, status)
    VALUES (@test_student, @test_course, 'active');
ROLLBACK;
-- If you see "1 row inserted" above, the trigger failed → FAIL
-- If you see an error about "6 active courses"  → PASS


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 2 : COURSE STRUCTURE & CONTENT MANAGEMENT
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 2.1 : At least 500 courses exist
-- REQ : data volume requirement
-- -------------------------------------------------------------
SELECT
    '2.1 At least 500 courses'          AS test,
    IF(COUNT(*) >= 500, 'PASS', 'FAIL') AS result,
    COUNT(*)                            AS course_count
FROM courses;


-- -------------------------------------------------------------
-- TEST 2.2 : Every course has exactly 12 lessons
-- REQ : "Each course must consist of exactly 12 topics/lessons"
-- -------------------------------------------------------------
SELECT
    '2.2 All courses have exactly 12 lessons'   AS test,
    IF(SUM(bad) = 0, 'PASS', 'FAIL')            AS result,
    SUM(bad)                                    AS courses_with_wrong_lesson_count
FROM (
    SELECT
        course_id,
        IF(COUNT(*) != 12, 1, 0) AS bad
    FROM lessons
    GROUP BY course_id
) x;

-- [INSPECT] Show any offending courses
SELECT '2.2 Detail — courses not having exactly 12 lessons [INSPECT]' AS test;
SELECT course_id, COUNT(*) AS lesson_count
FROM lessons
GROUP BY course_id
HAVING COUNT(*) != 12
LIMIT 20;


-- -------------------------------------------------------------
-- TEST 2.3 : Lesson numbers are 1–12 with no gaps or duplicates
-- REQ : sequential 12-lesson structure per course
-- -------------------------------------------------------------
SELECT
    '2.3 No duplicate lesson numbers per course'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS violations
FROM (
    SELECT course_id, lesson_number, COUNT(*) AS cnt
    FROM lessons
    GROUP BY course_id, lesson_number
    HAVING cnt > 1
) dup;


-- -------------------------------------------------------------
-- TEST 2.4 : Trigger exists to cap lessons at 12
-- REQ : enforce 12-lesson limit at database level
-- -------------------------------------------------------------
SELECT
    '2.4 trg_lessons_max_12 trigger exists'     AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')            AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_lessons_max_12';


-- -------------------------------------------------------------
-- TEST 2.5 : All content types present (TEXT, IMAGE, VIDEO)
-- REQ : "each lesson must support TEXT, Image, Video"
-- [INSPECT] Lists what content types actually exist
-- -------------------------------------------------------------
SELECT '2.5 Content types in use [INSPECT]' AS test;
SELECT content_type, COUNT(*) AS count
FROM lesson_contents
GROUP BY content_type;


-- -------------------------------------------------------------
-- TEST 2.6 : Every lesson has at least one TEXT content block
-- REQ : "At a minimum, text-based content must exist for every lesson"
-- -------------------------------------------------------------
SELECT
    '2.6 Every lesson has at least 1 TEXT block'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS lessons_missing_text
FROM lessons l
WHERE NOT EXISTS (
    SELECT 1 FROM lesson_contents lc
    WHERE lc.lesson_id    = l.lesson_id
      AND lc.content_type = 'TEXT'
);


-- -------------------------------------------------------------
-- TEST 2.7 : Trigger blocks access if lesson has no TEXT
-- REQ : text-content requirement enforced at DB level
-- -------------------------------------------------------------
SELECT
    '2.7 trg_lesson_text_check trigger exists'  AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')            AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_lesson_text_check';


-- -------------------------------------------------------------
-- TEST 2.8 : Course metadata completeness
-- REQ : course_type, tutor, duration, price all present
-- Check: no NULL in required metadata columns
-- -------------------------------------------------------------
SELECT
    '2.8 No NULL in required course metadata'   AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS bad_rows
FROM courses
WHERE tutor_id IS NULL
   OR course_type IS NULL
   OR duration_hours IS NULL
   OR duration_hours <= 0;


-- -------------------------------------------------------------
-- TEST 2.9 : CHECK constraint — FREE price=0 / PAID price>0
-- REQ : price only meaningful for paid courses
-- -------------------------------------------------------------
SELECT
    '2.9 Price constraint (FREE=0, PAID>0)'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS violations
FROM courses
WHERE (course_type = 'FREE' AND price != 0)
   OR (course_type = 'PAID' AND price <= 0);


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 3 : COURSE PROGRESS TRACKING
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 3.1 : Progress logs record lesson access timestamps
-- REQ : "Progress logs must record lesson access timestamps"
-- -------------------------------------------------------------
SELECT
    '3.1 All progress logs have accessed_at'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS missing_timestamp
FROM progress_logs
WHERE accessed_at IS NULL;


-- -------------------------------------------------------------
-- TEST 3.2 : Progress logs record completion status
-- REQ : "Completion status per lesson"
-- [INSPECT] Shows the completion split
-- -------------------------------------------------------------
SELECT '3.2 Completion status distribution [INSPECT]' AS test;
SELECT
    is_completed,
    COUNT(*) AS log_count
FROM progress_logs
GROUP BY is_completed;


-- -------------------------------------------------------------
-- TEST 3.3 : completed_at is consistent with is_completed
-- REQ : no orphaned timestamp values
-- -------------------------------------------------------------
SELECT
    '3.3 completed_at only set when is_completed=1'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS inconsistencies
FROM progress_logs
WHERE (is_completed = 1 AND completed_at IS NULL)
   OR (is_completed = 0 AND completed_at IS NOT NULL);


-- -------------------------------------------------------------
-- TEST 3.4 : Auto-complete enrollment after all 12 lessons done
-- REQ : "automatically marked as Completed when all 12 lessons done"
-- Check: for each completed enrollment, all 12 logs are marked done
-- -------------------------------------------------------------
SELECT
    '3.4 Completed enrollments have all 12 lessons done'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                       AS result,
    COUNT(*)                                                AS violations
FROM enrollments e
WHERE e.status = 'completed'
  AND (
      SELECT COUNT(*)
      FROM progress_logs pl
      JOIN lessons l ON l.lesson_id = pl.lesson_id
      WHERE pl.enrollment_id = e.enrollment_id
        AND pl.is_completed  = 1
        AND l.course_id      = e.course_id
  ) < 12;


-- -------------------------------------------------------------
-- TEST 3.5 : Auto-complete trigger exists
-- REQ : system-level enforcement
-- -------------------------------------------------------------
SELECT
    '3.5 trg_course_auto_complete trigger exists'   AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')               AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_course_auto_complete';


-- -------------------------------------------------------------
-- TEST 3.6 : Historical progress retained for completed courses
-- REQ : "Historical progress logs must be retained even if completed"
-- Check: completed enrollments still have progress log rows
-- -------------------------------------------------------------
SELECT
    '3.6 Completed enrollments retain progress history'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                       AS result,
    COUNT(*)                                                AS completed_enrollments_no_logs
FROM enrollments e
WHERE e.status = 'completed'
  AND NOT EXISTS (
      SELECT 1 FROM progress_logs pl
      WHERE pl.enrollment_id = e.enrollment_id
  );


-- -------------------------------------------------------------
-- TEST 3.7 : No duplicate progress log per (enrollment, lesson)
-- REQ : one log entry per lesson per enrollment
-- -------------------------------------------------------------
SELECT
    '3.7 No duplicate progress logs'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')    AS result,
    COUNT(*)                            AS duplicates
FROM (
    SELECT enrollment_id, lesson_id, COUNT(*) AS cnt
    FROM progress_logs
    GROUP BY enrollment_id, lesson_id
    HAVING cnt > 1
) d;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 4 : POST-COURSE ASSESSMENT
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 4.1 : Exam only possible after course is completed
-- REQ : "After completing a course, student must be redirected to exam"
-- Check: no exam attempt exists where enrollment status != completed
-- -------------------------------------------------------------
SELECT
    '4.1 No exam attempt before course completion'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS violations
FROM exam_attempts ea
JOIN enrollments e ON e.enrollment_id = ea.enrollment_id
WHERE e.status != 'completed';


-- -------------------------------------------------------------
-- TEST 4.2 : Trigger enforces exam eligibility
-- REQ : DB-level enforcement
-- -------------------------------------------------------------
SELECT
    '4.2 trg_exam_attempt_checks trigger exists'    AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')               AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_exam_attempt_checks';


-- -------------------------------------------------------------
-- TEST 4.3 : No certificate issued without an exam attempt
-- REQ : "student must not receive certificate without attempting exam"
-- -------------------------------------------------------------
SELECT
    '4.3 All certificates linked to an exam attempt'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS orphaned_certificates
FROM certificates c
WHERE NOT EXISTS (
    SELECT 1 FROM exam_attempts ea
    WHERE ea.attempt_id = c.attempt_id
);


-- -------------------------------------------------------------
-- TEST 4.4 : No certificate issued for a failed attempt
-- REQ : certificate only when student passes the exam
-- -------------------------------------------------------------
SELECT
    '4.4 Certificates only for passed attempts'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS failed_attempt_certificates
FROM certificates c
JOIN exam_attempts ea ON ea.attempt_id = c.attempt_id
WHERE ea.is_passed = 0;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 5 : ONLINE TEST CONFIGURATION
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 5.1 : Every course has at least 25 questions
-- REQ : "Each exam must contain at least 25 MCQ questions"
-- -------------------------------------------------------------
SELECT
    '5.1 All courses have >= 25 questions'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS courses_under_25
FROM courses c
WHERE (
    SELECT COUNT(*) FROM questions q
    WHERE q.course_id = c.course_id
) < 25;


-- -------------------------------------------------------------
-- TEST 5.2 : Every question has 4–6 answer options
-- REQ : "4 to 6 answer options per question"
-- -------------------------------------------------------------
SELECT
    '5.2 All questions have 4–6 answer options'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS violations
FROM (
    SELECT question_id, COUNT(*) AS opt_count
    FROM answer_options
    GROUP BY question_id
    HAVING opt_count < 4 OR opt_count > 6
) bad;

-- [INSPECT] Distribution of option counts
SELECT '5.2 Option count distribution [INSPECT]' AS test;
SELECT opt_count, COUNT(*) AS questions
FROM (
    SELECT question_id, COUNT(*) AS opt_count
    FROM answer_options
    GROUP BY question_id
) x
GROUP BY opt_count
ORDER BY opt_count;


-- -------------------------------------------------------------
-- TEST 5.3 : Every question has exactly one correct answer
-- REQ : "Exactly one correct answer"
-- -------------------------------------------------------------
SELECT
    '5.3 All questions have exactly 1 correct answer'   AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS violations
FROM (
    SELECT question_id, SUM(is_correct) AS correct_count
    FROM answer_options
    GROUP BY question_id
    HAVING correct_count != 1
) bad;


-- -------------------------------------------------------------
-- TEST 5.4 : Questions are mapped to lessons/topics
-- REQ : "Questions must be logically mapped to course content/topics"
-- Check: no question with a NULL lesson_id
-- -------------------------------------------------------------
SELECT
    '5.4 All questions mapped to a lesson'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS unmapped_questions
FROM questions
WHERE lesson_id IS NULL;


-- -------------------------------------------------------------
-- TEST 5.5 : Custom marks per question supported
-- REQ : "Assign custom marks per question"
-- [INSPECT] Shows mark variety
-- -------------------------------------------------------------
SELECT '5.5 Marks variety per question [INSPECT]' AS test;
SELECT marks, COUNT(*) AS question_count
FROM questions
GROUP BY marks
ORDER BY marks;


-- -------------------------------------------------------------
-- TEST 5.6 : Negative marking configurable per question
-- REQ : "Enable or disable negative marking per question"
-- [INSPECT] Shows how many questions have negative marking
-- -------------------------------------------------------------
SELECT '5.6 Negative marking distribution [INSPECT]' AS test;
SELECT
    CASE
        WHEN negative_marks IS NULL THEN 'Disabled (NULL)'
        ELSE CONCAT('Enabled: -', negative_marks)
    END                         AS negative_marking,
    COUNT(*)                    AS question_count
FROM questions
GROUP BY negative_marks
ORDER BY negative_marks;


-- -------------------------------------------------------------
-- TEST 5.7 : Triggers enforce option-count rules
-- REQ : DB-level rule enforcement
-- -------------------------------------------------------------
SELECT
    '5.7 Answer option triggers exist'                          AS test,
    IF(SUM(found) = 2, 'PASS', 'FAIL — one or both missing')   AS result
FROM (
    SELECT 1 AS found FROM information_schema.TRIGGERS
    WHERE TRIGGER_SCHEMA = 'online_learning_2'
      AND TRIGGER_NAME   = 'trg_answer_options_before_insert'
    UNION ALL
    SELECT 1 FROM information_schema.TRIGGERS
    WHERE TRIGGER_SCHEMA = 'online_learning_2'
      AND TRIGGER_NAME   = 'trg_answer_options_before_update'
) t;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 6 : EVALUATION & RESULTS
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 6.1 : All submitted attempts have a score
-- REQ : "System must automatically calculate total marks"
-- -------------------------------------------------------------
SELECT
    '6.1 All submitted attempts have a score'   AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS missing_scores
FROM exam_attempts
WHERE submitted_at            IS NOT NULL
  AND total_marks_obtained    IS NULL;


-- -------------------------------------------------------------
-- TEST 6.2 : All submitted attempts have a pass/fail verdict
-- REQ : "Evaluate pass/fail status"
-- -------------------------------------------------------------
SELECT
    '6.2 All submitted attempts have is_passed set'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS missing_verdict
FROM exam_attempts
WHERE submitted_at IS NOT NULL
  AND is_passed    IS NULL;


-- -------------------------------------------------------------
-- TEST 6.3 : Score never goes negative (negative-mark floor is 0)
-- REQ : standard negative-marking practice
-- -------------------------------------------------------------
SELECT
    '6.3 No negative total scores'      AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')    AS result,
    COUNT(*)                            AS negative_scores
FROM exam_attempts
WHERE total_marks_obtained < 0;


-- -------------------------------------------------------------
-- TEST 6.4 : Passing threshold is configurable per course
-- REQ : "Minimum passing criteria must be configurable per course"
-- [INSPECT] Shows variety of thresholds
-- -------------------------------------------------------------
SELECT '6.4 Passing threshold variety [INSPECT]' AS test;
SELECT passing_marks_percent, COUNT(*) AS course_count
FROM courses
GROUP BY passing_marks_percent
ORDER BY passing_marks_percent;


-- -------------------------------------------------------------
-- TEST 6.5 : Multiple attempts logged when allowed
-- REQ : "Multiple test attempts must be logged with full history"
-- [INSPECT] Shows how many enrollments have >1 attempt
-- -------------------------------------------------------------
SELECT '6.5 Multiple attempt distribution [INSPECT]' AS test;
SELECT attempt_count, COUNT(*) AS enrollments
FROM (
    SELECT enrollment_id, COUNT(*) AS attempt_count
    FROM exam_attempts
    GROUP BY enrollment_id
) x
GROUP BY attempt_count
ORDER BY attempt_count;


-- -------------------------------------------------------------
-- TEST 6.6 : allow_multiple_attempts=0 blocks a second attempt
-- REQ : "Multiple attempts (if allowed)"
-- Check: no enrollment has 2+ attempts for a course that blocks repeats
-- -------------------------------------------------------------
SELECT
    '6.6 Single-attempt courses not sat twice'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS violations
FROM (
    SELECT ea.enrollment_id, COUNT(*) AS cnt
    FROM exam_attempts ea
    JOIN courses c ON c.course_id = ea.course_id
    WHERE c.allow_multiple_attempts = 0
    GROUP BY ea.enrollment_id
    HAVING cnt > 1
) v;


-- -------------------------------------------------------------
-- TEST 6.7 : trg_exam_submit trigger exists (auto-scorer)
-- REQ : automated scoring at DB level
-- -------------------------------------------------------------
SELECT
    '6.7 trg_exam_submit trigger exists'    AS test,
    IF(COUNT(*) = 1, 'PASS', 'FAIL')        AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
  AND TRIGGER_NAME   = 'trg_exam_submit';


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 7 : CERTIFICATE GENERATION
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 7.1 : Certificates exist for passing students
-- REQ : "certificate generated only when course completed and exam passed"
-- -------------------------------------------------------------
SELECT
    '7.1 Passed attempts have a certificate'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')            AS result,
    COUNT(*)                                    AS passed_without_cert
FROM exam_attempts ea
WHERE ea.is_passed = 1
  AND NOT EXISTS (
      SELECT 1 FROM certificates c
      WHERE c.attempt_id = ea.attempt_id
  );


-- -------------------------------------------------------------
-- TEST 7.2 : One certificate maximum per enrollment
-- REQ : "A single course completion certificate"
-- -------------------------------------------------------------
SELECT
    '7.2 At most one certificate per enrollment'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS violations
FROM (
    SELECT enrollment_id, COUNT(*) AS cnt
    FROM certificates
    GROUP BY enrollment_id
    HAVING cnt > 1
) v;


-- -------------------------------------------------------------
-- TEST 7.3 : Certificate unique_code is globally unique
-- REQ : "Each certificate must have a unique identifier"
-- -------------------------------------------------------------
SELECT
    '7.3 All certificate codes are unique'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS duplicate_codes
FROM (
    SELECT unique_code, COUNT(*) AS cnt
    FROM certificates
    GROUP BY unique_code
    HAVING cnt > 1
) d;


-- -------------------------------------------------------------
-- TEST 7.4 : Certificate fields populated (student, course, date, score, grade)
-- REQ : "dynamically populate student name, course name, date, score/grade"
-- -------------------------------------------------------------
SELECT
    '7.4 No NULL in required certificate fields'    AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS incomplete_certificates
FROM certificates
WHERE student_name      IS NULL
   OR course_name       IS NULL
   OR completion_date   IS NULL
   OR score             IS NULL
   OR grade             IS NULL;


-- -------------------------------------------------------------
-- TEST 7.5 : Certificate grade values are valid (A/B/C/D/F)
-- REQ : grade assigned by scoring logic
-- [INSPECT] Shows grade distribution
-- -------------------------------------------------------------
SELECT '7.5 Certificate grade distribution [INSPECT]' AS test;
SELECT grade, COUNT(*) AS count
FROM certificates
GROUP BY grade
ORDER BY grade;

-- Also check for any unexpected grades
SELECT
    '7.5b No invalid grade values'      AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')    AS result,
    COUNT(*)                            AS bad_grades
FROM certificates
WHERE grade NOT IN ('A','B','C','D','F');


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 8 : DATA VOLUME REQUIREMENTS
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 8.1 : 500+ courses
-- REQ : "At least 500 courses"
-- -------------------------------------------------------------
SELECT
    '8.1 >= 500 courses'                        AS test,
    IF(COUNT(*) >= 500, 'PASS', 'FAIL')         AS result,
    COUNT(*)                                    AS total_courses
FROM courses;


-- -------------------------------------------------------------
-- TEST 8.2 : 500+ students
-- REQ : "At least 500 registered students"
-- -------------------------------------------------------------
SELECT
    '8.2 >= 500 students'                       AS test,
    IF(COUNT(*) >= 500, 'PASS', 'FAIL')         AS result,
    COUNT(*)                                    AS total_students
FROM students;


-- -------------------------------------------------------------
-- TEST 8.3 : Each student enrolled in 5–20 courses
-- REQ : "subscribed to 5 to 20 courses"
-- -------------------------------------------------------------
SELECT
    '8.3 All students enrolled in 5–20 courses'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS students_outside_range
FROM (
    SELECT student_id, COUNT(*) AS enrolled
    FROM enrollments
    GROUP BY student_id
    HAVING enrolled < 5 OR enrolled > 20
) v;


-- [INSPECT] Shows the actual enrollment spread
SELECT '8.3 Enrollment count per student distribution [INSPECT]' AS test;
SELECT enrolled, COUNT(*) AS students
FROM (
    SELECT student_id, COUNT(*) AS enrolled
    FROM enrollments
    GROUP BY student_id
) x
GROUP BY enrolled
ORDER BY enrolled;


-- -------------------------------------------------------------
-- TEST 8.4 : Progress logs exist for all subscribed courses
-- REQ : "Progress and reading logs must exist for all subscribed courses"
-- Check: every enrollment has at least 1 progress log
-- -------------------------------------------------------------
SELECT
    '8.4 Every enrollment has at least 1 progress log'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')                   AS result,
    COUNT(*)                                            AS enrollments_without_logs
FROM enrollments e
WHERE NOT EXISTS (
    SELECT 1 FROM progress_logs pl
    WHERE pl.enrollment_id = e.enrollment_id
);


-- -------------------------------------------------------------
-- TEST 8.5 : Each course has >= 25 MCQ questions
-- REQ : "Each course must have an exam with a minimum of 25 MCQ questions"
-- (same as 5.1 — repeated here for volume-section traceability)
-- -------------------------------------------------------------
SELECT
    '8.5 All courses have >= 25 questions'  AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS courses_below_25
FROM courses c
WHERE (SELECT COUNT(*) FROM questions q WHERE q.course_id = c.course_id) < 25;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 9 : SYSTEM & DATABASE CONSTRAINTS
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- TEST 9.1 : All 13 tables exist
-- REQ : complete schema design
-- -------------------------------------------------------------
SELECT '9.1 All expected tables exist [INSPECT]' AS test;
SELECT
    table_name,
    IF(table_name IN (
        'tutors','students','courses','lessons','lesson_contents',
        'payments','enrollments','progress_logs','questions',
        'answer_options','exam_attempts','attempt_answers','certificates'
    ), 'EXPECTED', 'EXTRA') AS status
FROM information_schema.TABLES
WHERE table_schema = 'online_learning_2'
ORDER BY table_name;


-- -------------------------------------------------------------
-- TEST 9.2 : Foreign key coverage — referential integrity
-- REQ : "Referential integrity using foreign keys"
-- [INSPECT] Lists all FK constraints in the schema
-- -------------------------------------------------------------
SELECT '9.2 Foreign key constraints [INSPECT]' AS test;
SELECT
    CONSTRAINT_NAME,
    TABLE_NAME,
    REFERENCED_TABLE_NAME
FROM information_schema.REFERENTIAL_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'online_learning_2'
ORDER BY TABLE_NAME;


-- -------------------------------------------------------------
-- TEST 9.3 : Index coverage — check key queries have indexes
-- REQ : "Efficient indexing for high-volume reads and writes"
-- [INSPECT] Shows all non-PK indexes
-- -------------------------------------------------------------
SELECT '9.3 Non-primary indexes in schema [INSPECT]' AS test;
SELECT
    TABLE_NAME,
    INDEX_NAME,
    COLUMN_NAME,
    NON_UNIQUE
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = 'online_learning_2'
  AND INDEX_NAME  != 'PRIMARY'
ORDER BY TABLE_NAME, INDEX_NAME;


-- -------------------------------------------------------------
-- TEST 9.4 : All 8 triggers present
-- REQ : "Auditability and enforcement at database level"
-- -------------------------------------------------------------
SELECT '9.4 All triggers present' AS test;
SELECT
    TRIGGER_NAME,
    EVENT_MANIPULATION,
    EVENT_OBJECT_TABLE,
    ACTION_TIMING,
    IF(TRIGGER_NAME IN (
        'trg_lessons_max_12',
        'trg_enrollment_before_insert',
        'trg_lesson_text_check',
        'trg_course_auto_complete',
        'trg_answer_options_before_insert',
        'trg_answer_options_before_update',
        'trg_exam_attempt_checks',
        'trg_exam_submit'
    ), 'EXPECTED', 'EXTRA') AS status
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2'
ORDER BY TRIGGER_NAME;

SELECT
    '9.4 Count: expect 8 triggers'                  AS test,
    IF(COUNT(*) = 8, 'PASS', CONCAT('FAIL — found ', COUNT(*))) AS result
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2';


-- -------------------------------------------------------------
-- TEST 9.5 : CHECK constraints defined on key tables
-- REQ : data integrity at column level
-- [INSPECT] Lists all CHECK constraints
-- -------------------------------------------------------------
SELECT '9.5 CHECK constraints [INSPECT]' AS test;
SELECT
    CONSTRAINT_NAME,
    TABLE_NAME,
    CHECK_CLAUSE
FROM information_schema.CHECK_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'online_learning_2'
ORDER BY TABLE_NAME, CONSTRAINT_NAME;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 10 : LIVE WORKFLOW WALKTHROUGH
--  Simulates a full student journey end-to-end and verifies
--  each state transition is correctly enforced.
-- ██████████████████████████████████████████████████████████
-- =============================================================

SELECT '============================================================' AS '';
SELECT ' SECTION 10: LIVE WORKFLOW WALKTHROUGH' AS '';
SELECT '============================================================' AS '';

-- Step A — Pick a completed enrollment to inspect
SET @sample_enrollment = (
    SELECT enrollment_id FROM enrollments
    WHERE status = 'completed'
    LIMIT 1
);
SET @sample_student  = (SELECT student_id  FROM enrollments WHERE enrollment_id = @sample_enrollment);
SET @sample_course   = (SELECT course_id   FROM enrollments WHERE enrollment_id = @sample_enrollment);

SELECT
    'Workflow trace: enrollment'    AS info,
    @sample_enrollment              AS enrollment_id,
    @sample_student                 AS student_id,
    @sample_course                  AS course_id;

-- Step B — Check progress for this enrollment
SELECT '10.B — Lesson progress for sample enrollment [INSPECT]' AS step;
SELECT
    l.lesson_number,
    l.title,
    pl.is_completed,
    pl.accessed_at,
    pl.completed_at
FROM progress_logs pl
JOIN lessons l ON l.lesson_id = pl.lesson_id
WHERE pl.enrollment_id = @sample_enrollment
ORDER BY l.lesson_number;

-- Step C — Check exam attempt
SELECT '10.C — Exam attempt for sample enrollment [INSPECT]' AS step;
SELECT
    ea.attempt_id,
    ea.started_at,
    ea.submitted_at,
    ea.total_marks_obtained,
    ea.is_passed
FROM exam_attempts ea
WHERE ea.enrollment_id = @sample_enrollment;

-- Step D — Check certificate (if passed)
SELECT '10.D — Certificate for sample enrollment [INSPECT]' AS step;
SELECT
    c.certificate_id,
    c.unique_code,
    c.student_name,
    c.course_name,
    c.completion_date,
    c.score,
    c.grade
FROM certificates c
WHERE c.enrollment_id = @sample_enrollment;

-- Step E — Verify end-state consistency
SELECT
    '10.E Enrollment status is completed'   AS test,
    IF(status = 'completed', 'PASS', 'FAIL') AS result
FROM enrollments WHERE enrollment_id = @sample_enrollment;


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  SECTION 11 : POTENTIAL DESIGN FLAWS TO INVESTIGATE
--  These are things the spec requires but may be missing or
--  underspecified in the current schema.
-- ██████████████████████████████████████████████████████████
-- =============================================================

-- -------------------------------------------------------------
-- FLAW CHECK 11.1 : attempt_answers populated for all attempts?
-- The scoring trigger reads attempt_answers — if it is empty,
-- all scores will be 0 even if students "answered" questions.
-- -------------------------------------------------------------
SELECT
    '11.1 attempt_answers has data'         AS test,
    IF(COUNT(*) > 0, 'PASS', 'WARNING — no attempt answers exist, scores will always be 0') AS result,
    COUNT(*)                                AS total_answers
FROM attempt_answers;

-- [INSPECT] Compare attempt count vs answer count
SELECT '11.1 Attempts vs answers [INSPECT]' AS test;
SELECT
    (SELECT COUNT(*) FROM exam_attempts WHERE submitted_at IS NOT NULL) AS submitted_attempts,
    (SELECT COUNT(*) FROM attempt_answers)                               AS answer_rows;


-- -------------------------------------------------------------
-- FLAW CHECK 11.2 : Score accuracy spot-check
-- Pick one passed attempt and manually verify the score.
-- Expected: SUM(correct marks) - SUM(negative marks for wrong)
-- -------------------------------------------------------------
SELECT '11.2 Score spot-check for one attempt [INSPECT]' AS test;

SET @spot_attempt = (
    SELECT attempt_id FROM exam_attempts
    WHERE is_passed = 1 AND submitted_at IS NOT NULL
    LIMIT 1
);

SELECT
    'Recorded score'                AS label,
    total_marks_obtained            AS value
FROM exam_attempts WHERE attempt_id = @spot_attempt

UNION ALL

SELECT
    'Manual recalc (correct marks)',
    COALESCE(SUM(q.marks), 0)
FROM attempt_answers aa
JOIN answer_options ao ON ao.option_id  = aa.selected_option_id
JOIN questions      q  ON q.question_id = aa.question_id
WHERE aa.attempt_id = @spot_attempt AND ao.is_correct = 1;

-- (If both rows match the scoring logic is working. If attempt_answers is empty,
--  both will be NULL/0 — see Flaw 11.1.)


-- -------------------------------------------------------------
-- FLAW CHECK 11.3 : Tutor table populated
-- REQ mentions tutors as course owners — easy to miss in data load
-- -------------------------------------------------------------
SELECT
    '11.3 Tutors table populated'           AS test,
    IF(COUNT(*) > 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS tutor_count
FROM tutors;


-- -------------------------------------------------------------
-- FLAW CHECK 11.4 : Every course has a valid tutor
-- REQ : "Course metadata must include Tutor/Instructor"
-- -------------------------------------------------------------
SELECT
    '11.4 All courses have a valid tutor'   AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')        AS result,
    COUNT(*)                                AS orphaned_courses
FROM courses c
WHERE NOT EXISTS (
    SELECT 1 FROM tutors t WHERE t.tutor_id = c.tutor_id
);


-- -------------------------------------------------------------
-- FLAW CHECK 11.5 : Abandoned enrollments still have progress logs
-- REQ : "Historical logs retained even if course is completed or abandoned"
-- -------------------------------------------------------------
SELECT
    '11.5 Abandoned enrollments retain logs'    AS test,
    CASE
        WHEN (SELECT COUNT(*) FROM enrollments WHERE status = 'abandoned') = 0
        THEN 'INFO — no abandoned enrollments in dataset'
        WHEN COUNT(*) = 0 THEN 'PASS'
        ELSE 'FAIL'
    END                                         AS result,
    COUNT(*)                                    AS abandoned_no_logs
FROM enrollments e
WHERE e.status = 'abandoned'
  AND NOT EXISTS (
      SELECT 1 FROM progress_logs pl WHERE pl.enrollment_id = e.enrollment_id
  );


-- -------------------------------------------------------------
-- FLAW CHECK 11.6 : payment_status check constraint works
-- REQ : paid_at must be NULL unless status = completed
-- -------------------------------------------------------------
SELECT
    '11.6 No payments with wrong paid_at state'     AS test,
    IF(COUNT(*) = 0, 'PASS', 'FAIL')               AS result,
    COUNT(*)                                        AS violations
FROM payments
WHERE (payment_status = 'completed' AND paid_at IS NULL)
   OR (payment_status != 'completed' AND paid_at IS NOT NULL);


-- =============================================================
-- ██████████████████████████████████████████████████████████
--  FINAL SUMMARY — QUICK SCORE CARD
-- ██████████████████████████████████████████████████████████
-- =============================================================

SELECT '============================================================' AS '';
SELECT ' FINAL SUMMARY — paste these numbers into your report' AS '';
SELECT '============================================================' AS '';

SELECT
    'Total courses'             AS metric, COUNT(*) AS value FROM courses
UNION ALL SELECT 'Total lessons',           COUNT(*) FROM lessons
UNION ALL SELECT 'Total lesson_contents',   COUNT(*) FROM lesson_contents
UNION ALL SELECT 'Total students',          COUNT(*) FROM students
UNION ALL SELECT 'Total tutors',            COUNT(*) FROM tutors
UNION ALL SELECT 'Total questions',         COUNT(*) FROM questions
UNION ALL SELECT 'Total answer_options',    COUNT(*) FROM answer_options
UNION ALL SELECT 'Total payments',          COUNT(*) FROM payments
UNION ALL SELECT 'Total enrollments',       COUNT(*) FROM enrollments
UNION ALL SELECT 'Total progress_logs',     COUNT(*) FROM progress_logs
UNION ALL SELECT 'Total exam_attempts',     COUNT(*) FROM exam_attempts
UNION ALL SELECT 'Total attempt_answers',   COUNT(*) FROM attempt_answers
UNION ALL SELECT 'Total certificates',      COUNT(*) FROM certificates;

SELECT '--- Triggers installed ---'     AS metric, COUNT(*) AS value
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = 'online_learning_2';

SELECT '--- FK constraints ---'         AS metric, COUNT(*) AS value
FROM information_schema.REFERENTIAL_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'online_learning_2';

SELECT '--- CHECK constraints ---'      AS metric, COUNT(*) AS value
FROM information_schema.CHECK_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'online_learning_2';

-- =============================================================
--  END OF TEST SUITE
-- =============================================================