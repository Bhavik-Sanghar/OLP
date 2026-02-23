-- =============================================================
--  STEP 12.5 : ATTEMPT ANSWERS + SCORE RECALCULATION
--  Run this AFTER bulk_load_data.sql
--
--  WHY this was missing:
--  The original bulk loader hard-coded total_marks_obtained
--  directly into exam_attempts and skipped attempt_answers.
--  The trg_exam_submit trigger reads attempt_answers to compute
--  scores — so with 0 rows there, the trigger always produces
--  score = 0 when tested live.
--
--  WHAT this script does:
--  1. Inserts 62,500 attempt_answers rows (2,500 attempts × 25 Qs)
--  2. Recalculates total_marks_obtained from the actual answers
--  3. Recalculates is_passed against each course's threshold
--  4. Fixes certificates — removes any that now fail, adds any
--     that now pass but didn't have one before
--
--  ANSWER SELECTION LOGIC:
--  Passing attempts  (original is_passed=1) → 80% correct answers
--  Failing attempts  (original is_passed=0) → 20% correct answers
--  Formula: (attempt_id * 7 + question_id) % 5
--    Result != 0 → correct  (4 out of 5 = 80%)
--    Result == 0 → wrong    (1 out of 5 = 20%)
--  For failing students the logic is flipped.
--  Deterministic — same run always produces the same data.
-- =============================================================

USE online_learning_2;

SET FOREIGN_KEY_CHECKS = 0;
SET UNIQUE_CHECKS      = 0;
SET autocommit         = 0;

-- Drop triggers that would fire during score recalculation
DROP TRIGGER IF EXISTS trg_exam_submit;


-- =============================================================
-- PART 1 : PRECOMPUTE CORRECT AND WRONG OPTIONS PER QUESTION
-- For each question:
--   correct_opt = the option where is_correct = 1
--   wrong_opt   = the lowest option_id where is_correct = 0
--                 (used as fallback; varied by attempt below)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS tmp_correct_opts;
CREATE TEMPORARY TABLE tmp_correct_opts AS
SELECT question_id, option_id AS correct_option_id
FROM answer_options
WHERE is_correct = 1;

DROP TEMPORARY TABLE IF EXISTS tmp_wrong_opts;
CREATE TEMPORARY TABLE tmp_wrong_opts AS
SELECT question_id, MIN(option_id) AS wrong_option_id
FROM answer_options
WHERE is_correct = 0
GROUP BY question_id;

-- For variety, also grab a 2nd wrong option (offset by 1)
DROP TEMPORARY TABLE IF EXISTS tmp_wrong_opts2;
CREATE TEMPORARY TABLE tmp_wrong_opts2 AS
SELECT q.question_id, MIN(ao.option_id) AS wrong_option_id2
FROM answer_options ao
JOIN (
    SELECT ao2.question_id, MIN(ao2.option_id) AS min_wrong
    FROM answer_options ao2
    WHERE ao2.is_correct = 0
    GROUP BY ao2.question_id
) q ON q.question_id = ao.question_id
    AND ao.option_id > q.min_wrong
    AND ao.is_correct = 0
GROUP BY q.question_id;


-- =============================================================
-- PART 2 : INSERT attempt_answers
--
-- For each (exam_attempt, question in that course):
--   Pick correct or wrong option based on the formula.
--   Vary the wrong option between two choices for realism.
-- =============================================================

INSERT INTO attempt_answers (attempt_id, question_id, selected_option_id)
SELECT
    ea.attempt_id,
    q.question_id,

    CASE
        -- Passing student (original is_passed=1) → correct when formula != 0
        WHEN ea.is_passed = 1
             AND (ea.attempt_id * 7 + q.question_id) % 5 != 0
        THEN co.correct_option_id

        -- Failing student (original is_passed=0) → correct only when formula == 0
        WHEN ea.is_passed = 0
             AND (ea.attempt_id * 7 + q.question_id) % 5 = 0
        THEN co.correct_option_id

        -- Wrong answer — alternate between two wrong options for variety
        WHEN (ea.attempt_id + q.question_id) % 2 = 0
        THEN wo1.wrong_option_id

        ELSE COALESCE(wo2.wrong_option_id2, wo1.wrong_option_id)
    END AS selected_option_id

FROM exam_attempts ea

-- All questions for this attempt's course
JOIN questions q
    ON q.course_id = ea.course_id

-- Correct option for this question
JOIN tmp_correct_opts co
    ON co.question_id = q.question_id

-- Wrong option 1
JOIN tmp_wrong_opts wo1
    ON wo1.question_id = q.question_id

-- Wrong option 2 (may not exist if only 3 wrong options — COALESCE handles it)
LEFT JOIN tmp_wrong_opts2 wo2
    ON wo2.question_id = q.question_id;

COMMIT;

SELECT CONCAT('attempt_answers rows inserted: ', ROW_COUNT()) AS status;


-- =============================================================
-- PART 3 : RECALCULATE SCORES FROM ACTUAL ANSWERS
--
-- Now that attempt_answers exists, compute the real score:
--   score = SUM(marks for correct answers)
--         - SUM(negative_marks for wrong answers, where enabled)
--   Floor at 0 (no negative total)
-- =============================================================

DROP TEMPORARY TABLE IF EXISTS tmp_recalc;
CREATE TEMPORARY TABLE tmp_recalc AS
SELECT
    ea.attempt_id,
    ea.course_id,

    -- Marks earned from correct answers
    COALESCE((
        SELECT SUM(q.marks)
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id = ea.attempt_id
          AND ao.is_correct = 1
    ), 0)
    -
    -- Penalty for wrong answers (only where negative_marks is enabled)
    COALESCE((
        SELECT SUM(q.negative_marks)
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id    = ea.attempt_id
          AND ao.is_correct    = 0
          AND q.negative_marks IS NOT NULL
    ), 0)                                       AS raw_score,

    -- Max possible marks for this course
    (SELECT SUM(marks) FROM questions WHERE course_id = ea.course_id) AS max_marks,

    -- Passing threshold
    (SELECT passing_marks_percent FROM courses WHERE course_id = ea.course_id) AS pass_pct

FROM exam_attempts ea;

-- Floor negative totals at 0
UPDATE tmp_recalc
SET raw_score = 0
WHERE raw_score < 0;

COMMIT;


-- =============================================================
-- PART 4 : WRITE SCORES BACK INTO exam_attempts
-- =============================================================

UPDATE exam_attempts ea
JOIN tmp_recalc r ON r.attempt_id = ea.attempt_id
SET
    ea.total_marks_obtained = ROUND(r.raw_score, 2),
    ea.is_passed            = IF(
                                  r.max_marks > 0
                                  AND (r.raw_score / r.max_marks * 100) >= r.pass_pct,
                                  1, 0
                              );

COMMIT;

SELECT CONCAT('exam_attempts scores updated: ', ROW_COUNT()) AS status;


-- =============================================================
-- PART 5 : FIX CERTIFICATES
--
-- After recalculating, some students may have flipped:
--   was passing → now failing : delete their certificate
--   was failing → now passing : insert a certificate
-- =============================================================

-- 5a : Remove certificates where the attempt now fails
DELETE c
FROM certificates c
JOIN exam_attempts ea ON ea.attempt_id = c.attempt_id
WHERE ea.is_passed = 0;

SELECT CONCAT('Stale certificates removed: ', ROW_COUNT()) AS status;

-- 5b : Add certificates for attempts that now pass but have no certificate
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
    UUID()                                          AS unique_code,
    CONCAT(s.first_name, ' ', s.last_name)         AS student_name,
    c.title                                         AS course_name,
    DATE(ea.submitted_at)                           AS completion_date,
    ea.total_marks_obtained                         AS score,

    CASE
        WHEN (ea.total_marks_obtained / r.max_marks * 100) >= 90 THEN 'A'
        WHEN (ea.total_marks_obtained / r.max_marks * 100) >= 75 THEN 'B'
        WHEN (ea.total_marks_obtained / r.max_marks * 100) >= 60 THEN 'C'
        WHEN (ea.total_marks_obtained / r.max_marks * 100) >= 50 THEN 'D'
        ELSE 'F'
    END                                             AS grade

FROM exam_attempts ea
JOIN enrollments  e  ON e.enrollment_id  = ea.enrollment_id
JOIN students     s  ON s.student_id     = e.student_id
JOIN courses      c  ON c.course_id      = ea.course_id
JOIN tmp_recalc   r  ON r.attempt_id     = ea.attempt_id
WHERE ea.is_passed = 1
  AND NOT EXISTS (
      SELECT 1 FROM certificates cert
      WHERE cert.attempt_id = ea.attempt_id
  );

COMMIT;

SELECT CONCAT('New certificates issued: ', ROW_COUNT()) AS status;


-- =============================================================
-- RESTORE SETTINGS & TRIGGERS
-- =============================================================

SET FOREIGN_KEY_CHECKS = 1;
SET UNIQUE_CHECKS      = 1;
SET autocommit         = 1;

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

    IF NEW.submitted_at IS NOT NULL
       AND OLD.submitted_at IS NULL
       AND OLD.is_passed IS NULL
    THEN
        SELECT COALESCE(SUM(q.marks), 0) INTO v_obtained
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id AND ao.is_correct = 1;

        SELECT v_obtained - COALESCE(SUM(q.negative_marks), 0) INTO v_obtained
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id    = NEW.attempt_id
          AND ao.is_correct    = 0
          AND q.negative_marks IS NOT NULL;

        IF v_obtained < 0 THEN SET v_obtained = 0; END IF;

        SELECT COALESCE(SUM(marks), 0) INTO v_max_marks
        FROM questions WHERE course_id = NEW.course_id;

        SELECT passing_marks_percent INTO v_pass_pct
        FROM courses WHERE course_id = NEW.course_id;

        SET v_score_pct = IF(v_max_marks > 0, (v_obtained / v_max_marks) * 100, 0);
        SET v_passed    = IF(v_score_pct >= v_pass_pct, 1, 0);

        SET v_grade = CASE
            WHEN v_score_pct >= 90         THEN 'A'
            WHEN v_score_pct >= 75         THEN 'B'
            WHEN v_score_pct >= 60         THEN 'C'
            WHEN v_score_pct >= v_pass_pct THEN 'D'
            ELSE                                'F'
        END;

        UPDATE exam_attempts
        SET total_marks_obtained = v_obtained,
            is_passed            = v_passed
        WHERE attempt_id = NEW.attempt_id;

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
-- FINAL VERIFICATION
-- =============================================================

SELECT '--- Final row counts ---' AS '';

SELECT 'attempt_answers' AS table_name, COUNT(*) AS row_count FROM attempt_answers
UNION ALL SELECT 'exam_attempts',   COUNT(*) FROM exam_attempts
UNION ALL SELECT 'certificates',    COUNT(*) FROM certificates;

SELECT '--- Score sanity check ---' AS '';

SELECT
    is_passed,
    COUNT(*)                            AS attempts,
    ROUND(AVG(total_marks_obtained), 2) AS avg_score,
    MIN(total_marks_obtained)           AS min_score,
    MAX(total_marks_obtained)           AS max_score
FROM exam_attempts
GROUP BY is_passed;

SELECT '--- Grade distribution ---' AS '';

SELECT grade, COUNT(*) AS certificates
FROM certificates
GROUP BY grade
ORDER BY grade;

SELECT '--- Spot check: 1 attempt answers ---' AS '';

SELECT
    aa.attempt_id,
    q.question_id,
    q.marks,
    q.negative_marks,
    ao.is_correct,
    ao.option_text
FROM attempt_answers aa
JOIN questions      q  ON q.question_id  = aa.question_id
JOIN answer_options ao ON ao.option_id   = aa.selected_option_id
WHERE aa.attempt_id = (SELECT MIN(attempt_id) FROM exam_attempts)
ORDER BY q.question_id
LIMIT 25;



