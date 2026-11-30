-- =====================================================
-- VUA-SEN307 Database Systems | Week 9 Practical
-- Lab 7: Views, Stored Procedures and Triggers
-- =====================================================

USE sen307_11239;


-- =====================================================
-- PART 1: VIEW
-- =====================================================
CREATE OR REPLACE VIEW student_course_summary AS
SELECT s.student_id, s.full_name,
       COUNT(e.course_id) AS total_courses
FROM Student s
LEFT JOIN Enrolment e ON s.student_id = e.student_id
GROUP BY s.student_id, s.full_name;

-- Use it like a table:
SELECT * FROM student_course_summary ORDER BY total_courses DESC;

-- Your turn: students with 3 or more courses
SELECT * FROM student_course_summary
WHERE total_courses >= 3;

-- Why a view is better than copying the same JOIN into every query:
-- A view keeps the JOIN logic in one place. If the query needs to change,
-- I update it once instead of in every query. It also keeps queries short
-- and readable, and avoids mistakes from copying and pasting the JOIN.


-- =====================================================
-- PART 2: STORED PROCEDURE
-- =====================================================
DROP PROCEDURE IF EXISTS enroll_student;
DELIMITER //
CREATE PROCEDURE enroll_student(IN p_student_id INT, IN p_course_id INT)
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM Enrolment
        WHERE student_id = p_student_id AND course_id = p_course_id
    ) THEN
        INSERT INTO Enrolment (student_id, course_id)
        VALUES (p_student_id, p_course_id);
        SELECT 'Enrolment successful' AS message;
    ELSE
        SELECT 'Student is already registered for this course' AS message;
    END IF;
END //
DELIMITER ;

-- Test: student 1 is not yet enrolled in course 5
CALL enroll_student(1, 5);   -- expected: Enrolment successful
CALL enroll_student(1, 5);   -- expected: already registered


-- =====================================================
-- PART 3: TRIGGER (maximum capacity of 40 students)
-- =====================================================
-- Note: my Enrolment table has no academic_session column,
-- so the capacity limit is counted per course.
DROP TRIGGER IF EXISTS trg_enrolment_capacity;
DELIMITER //
CREATE TRIGGER trg_enrolment_capacity
BEFORE INSERT ON Enrolment
FOR EACH ROW
BEGIN
    DECLARE current_count INT;

    SELECT COUNT(*) INTO current_count
    FROM Enrolment
    WHERE course_id = NEW.course_id;

    IF current_count >= 40 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Enrolment rejected: course has reached its maximum capacity of 40 students';
    END IF;
END //
DELIMITER ;


-- =====================================================
-- PART 4: TESTING THE TRIGGER
-- =====================================================
-- Which course to fill up (change this one number if course 3 does not exist)
SET @test_course = 3;

-- 1. Create 41 temporary test students (ids 9001 to 9041)
SET SESSION cte_max_recursion_depth = 1000;
INSERT INTO Student (student_id, full_name)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 41)
SELECT 9000 + n, CONCAT('Capacity Test ', n) FROM seq;

-- 2. Fill the course up to exactly 40 students
SET @needed = 40 - (SELECT COUNT(*) FROM Enrolment WHERE course_id = @test_course);
PREPARE fill FROM
'INSERT INTO Enrolment (student_id, course_id)
 SELECT student_id, ? FROM Student
 WHERE full_name LIKE ''Capacity Test %'' ORDER BY student_id LIMIT ?';
EXECUTE fill USING @test_course, @needed;
DEALLOCATE PREPARE fill;

SELECT COUNT(*) AS students_in_test_course FROM Enrolment WHERE course_id = @test_course;

-- 3. The 41st enrolment must be rejected by the trigger
--    Expected: Error 1644: Enrolment rejected: course has reached its maximum capacity of 40 students


-- 4. Remove the temporary test data
SET SQL_SAFE_UPDATES = 0;

DELETE FROM Enrolment
WHERE student_id IN (SELECT student_id FROM Student WHERE full_name LIKE 'Capacity Test %');

DELETE FROM Student WHERE full_name LIKE 'Capacity Test %';

SET SQL_SAFE_UPDATES = 1;

-- Confirm cleanup (should return no rows)
SELECT * FROM Student WHERE full_name LIKE 'Capacity Test %';
