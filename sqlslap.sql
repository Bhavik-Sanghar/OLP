SELECT s.student_id, CONCAT(s.first_name,' ',s.last_name) AS name, e.course_id, c.title, e.status, e.enrolled_at FROM students s JOIN enrollments e ON e.student_id=s.student_id JOIN courses c ON c.course_id=e.course_id WHERE s.student_id=1+FLOOR(RAND()*500);

SELECT c.course_id, c.title, c.course_type, c.duration_hours, c.price, CONCAT(t.first_name,' ',t.last_name) AS tutor FROM courses c JOIN tutors t ON t.tutor_id=c.tutor_id WHERE c.course_type=IF(RAND()>0.5,'FREE','PAID') ORDER BY c.course_id LIMIT 0,20;

SELECT student_id, COUNT(*) AS active_count, IF(COUNT(*)<6,'CAN ENROLL','BLOCKED') AS eligibility FROM enrollments WHERE student_id=1+FLOOR(RAND()*500) AND status='active';

SELECT l.lesson_number, l.title, pl.is_completed, pl.accessed_at, pl.completed_at FROM enrollments e JOIN lessons l ON l.course_id=e.course_id LEFT JOIN progress_logs pl ON pl.enrollment_id=e.enrollment_id AND pl.lesson_id=l.lesson_id WHERE e.enrollment_id=1+FLOOR(RAND()*5000) ORDER BY l.lesson_number;

SELECT ea.attempt_id, ea.total_marks_obtained AS recorded, SUM(CASE WHEN ao.is_correct=1 THEN q.marks ELSE 0 END) - SUM(CASE WHEN ao.is_correct=0 AND q.negative_marks IS NOT NULL THEN q.negative_marks ELSE 0 END) AS recalculated, SUM(CASE WHEN ao.is_correct=1 THEN 1 ELSE 0 END) AS correct, SUM(CASE WHEN ao.is_correct=0 THEN 1 ELSE 0 END) AS wrong FROM exam_attempts ea JOIN attempt_answers aa ON aa.attempt_id=ea.attempt_id JOIN answer_options ao ON ao.option_id=aa.selected_option_id JOIN questions q ON q.question_id=aa.question_id WHERE ea.attempt_id=1+FLOOR(RAND()*2500) GROUP BY ea.attempt_id, ea.total_marks_obtained;

SELECT unique_code, student_name, course_name, completion_date, score, grade, issued_at FROM certificates WHERE certificate_id=1+FLOOR(RAND()*1251);

SELECT c.course_id, c.title, COUNT(DISTINCT e.enrollment_id) AS enrollments, SUM(CASE WHEN e.status='active' THEN 1 ELSE 0 END) AS active, SUM(CASE WHEN e.status='completed' THEN 1 ELSE 0 END) AS completed, ROUND(AVG(ea.total_marks_obtained),2) AS avg_score, COUNT(cert.certificate_id) AS certs FROM courses c LEFT JOIN enrollments e ON e.course_id=c.course_id LEFT JOIN exam_attempts ea ON ea.course_id=c.course_id LEFT JOIN certificates cert ON cert.enrollment_id=e.enrollment_id WHERE c.tutor_id=1+FLOOR(RAND()*50) GROUP BY c.course_id, c.title ORDER BY enrollments DESC;
