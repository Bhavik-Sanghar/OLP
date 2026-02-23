-- =============================================================
--  FIX : grade field missing in certificate auto-insert
--  Error  : Field 'grade' doesn't have a default value
--  Reason : MySQL strict mode requires all non-default columns
--           to be explicitly provided in INSERT statements,
--           even inside triggers.
--  Fix    : Calculate grade from score percentage and pass it
--           explicitly in the INSERT.
-- =============================================================

USE online_learning;

DROP TRIGGER IF EXISTS trg_exam_submit;

DELIMITER $$

CREATE TRIGGER trg_exam_submit
BEFORE UPDATE ON exam_attempts
FOR EACH ROW
BEGIN
    DECLARE v_total_obtained    DECIMAL(8,2) DEFAULT 0;
    DECLARE v_negative_total    DECIMAL(8,2) DEFAULT 0;
    DECLARE v_max_marks         DECIMAL(8,2) DEFAULT 0;
    DECLARE v_passing_percent   DECIMAL(5,2);
    DECLARE v_passed            TINYINT(1);
    DECLARE v_score_percent     DECIMAL(8,2);
    DECLARE v_grade             VARCHAR(10);
    DECLARE v_student_name      VARCHAR(255);
    DECLARE v_course_name       VARCHAR(255);
    DECLARE v_student_id        INT UNSIGNED;

    IF NEW.submitted_at IS NOT NULL AND OLD.submitted_at IS NULL THEN

        -- Add marks for correct answers
        SELECT COALESCE(SUM(q.marks), 0)
        INTO v_total_obtained
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id = NEW.attempt_id
          AND ao.is_correct = 1;

        -- Subtract negative marks for wrong answers where applicable
        SELECT COALESCE(SUM(q.negative_marks), 0)
        INTO v_negative_total
        FROM attempt_answers aa
        JOIN answer_options  ao ON ao.option_id  = aa.selected_option_id
        JOIN questions       q  ON q.question_id = aa.question_id
        WHERE aa.attempt_id    = NEW.attempt_id
          AND ao.is_correct    = 0
          AND q.negative_marks IS NOT NULL;

        SET v_total_obtained = v_total_obtained - v_negative_total;

        -- Floor at 0
        IF v_total_obtained < 0 THEN
            SET v_total_obtained = 0;
        END IF;

        -- Get max possible marks
        SELECT COALESCE(SUM(marks), 0)
        INTO v_max_marks
        FROM questions
        WHERE course_id = NEW.course_id;

        -- Get passing threshold
        SELECT passing_marks_percent
        INTO v_passing_percent
        FROM courses
        WHERE course_id = NEW.course_id;

        -- Determine pass / fail
        IF v_max_marks > 0
           AND (v_total_obtained / v_max_marks) * 100 >= v_passing_percent
        THEN
            SET v_passed = 1;
        ELSE
            SET v_passed = 0;
        END IF;

        -- Write score and result directly onto the row being updated
        SET NEW.total_marks_obtained = v_total_obtained;
        SET NEW.is_passed            = v_passed;

        -- Auto-generate certificate if passed
        IF v_passed = 1 THEN

            -- Calculate score percentage for grading
            SET v_score_percent = (v_total_obtained / v_max_marks) * 100;

            -- Calculate grade based on score percentage  (THE FIX)
            IF v_score_percent >= 90 THEN
                SET v_grade = 'A';
            ELSEIF v_score_percent >= 75 THEN
                SET v_grade = 'B';
            ELSEIF v_score_percent >= 60 THEN
                SET v_grade = 'C';
            ELSEIF v_score_percent >= 50 THEN
                SET v_grade = 'D';
            ELSE
                SET v_grade = 'F';
            END IF;

            -- Get student info
            SELECT e.student_id
            INTO v_student_id
            FROM enrollments e
            WHERE e.enrollment_id = NEW.enrollment_id;

            SELECT CONCAT(s.first_name, ' ', s.last_name)
            INTO v_student_name
            FROM students s
            WHERE s.student_id = v_student_id;

            SELECT c.title
            INTO v_course_name
            FROM courses c
            WHERE c.course_id = NEW.course_id;

            -- Insert certificate with grade explicitly provided
            INSERT INTO certificates (
                enrollment_id,
                attempt_id,
                unique_code,
                student_name,
                course_name,
                completion_date,
                score,
                grade              -- explicitly provided now
            )
            VALUES (
                NEW.enrollment_id,
                NEW.attempt_id,
                UUID(),
                v_student_name,
                v_course_name,
                CURDATE(),
                v_total_obtained,
                v_grade            -- calculated above
            );

        END IF;

    END IF;
END$$

DELIMITER ;


-- Re-run the submission
UPDATE exam_attempts
SET submitted_at = NOW()
WHERE attempt_id = 1;

-- Verify score + pass/fail
SELECT attempt_id, total_marks_obtained, is_passed, submitted_at
FROM exam_attempts
WHERE attempt_id = 1;

-- Verify certificate with grade
SELECT certificate_id, student_name, course_name,
       completion_date, score, grade, unique_code
FROM certificates;
