-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 10_test_queries.sql : end-to-end tests, security and injection checks
-- Run order: 01 -> ... -> 09 (run the 09 cleanup first)
-- =====================================================================

USE smart_campus;

-- =====================================================================
-- PART A: Booking workflow tests (through the stored procedures)
--   Each test PASSES when its expected outcome happens.
--   Test bookings are removed at the end, so the seed data is unchanged.
-- =====================================================================

DROP TEMPORARY TABLE IF EXISTS test_results;
CREATE TEMPORARY TABLE test_results (
    test_no      INT AUTO_INCREMENT PRIMARY KEY,
    test_name    VARCHAR(100) NOT NULL,
    expectation  VARCHAR(20)  NOT NULL,
    outcome      VARCHAR(10)  NOT NULL
);

DROP PROCEDURE IF EXISTS sp_run_booking_tests;

DELIMITER $$

CREATE PROCEDURE sp_run_booking_tests()
BEGIN
    DECLARE v_err     INT DEFAULT 0;
    DECLARE v_new_id  INT DEFAULT NULL;
    DECLARE v_audit   INT DEFAULT 0;
    DECLARE v_links   INT DEFAULT 0;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION SET v_err = 1;
    DECLARE CONTINUE HANDLER FOR SQLWARNING SET v_err = 1;

    -- ---------- LAB-305 overlap rule (the brief's example) ----------

    -- T1: 11:00-13:00 overlaps booking 1 (10:00-12:00) -> must be REJECTED
    SET v_err = 0;
    CALL sp_request_booking(4, 1, 'Test overlap 11-13',
                            '2026-11-23 11:00:00', '2026-11-23 13:00:00', 20, @t_tmp);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('11:00-13:00 overlapping 10:00-12:00 is rejected', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- T2: 12:00-14:00 is back-to-back with booking 1 -> must be ACCEPTED
    SET v_err = 0;
    CALL sp_request_booking(4, 1, 'Test back-to-back 12-14',
                            '2026-11-23 12:00:00', '2026-11-23 14:00:00', 20, v_new_id);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('12:00-14:00 back-to-back with 10:00-12:00 is accepted', 'SUCCESS',
            IF(v_err = 0 AND v_new_id IS NOT NULL, 'PASS', 'FAIL'));

    -- ---------- Other business rules ----------

    -- T3: RES-102 (resource 15) has a SCHEDULED maintenance window on
    -- 2 May 2027 (trigger 06 blocks bookings during SCHEDULED work)
    SET v_err = 0;
    CALL sp_request_booking(4, 15, 'Test during maintenance',
                            '2027-05-02 10:00:00', '2027-05-02 12:00:00', 5, @t_tmp);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Booking during maintenance is rejected', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- T4: 5 hours on LAB-305 exceeds its 4-hour maximum
    SET v_err = 0;
    CALL sp_request_booking(4, 1, 'Test too long',
                            '2026-12-10 09:00:00', '2026-12-10 14:00:00', 10, @t_tmp);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Booking longer than the type maximum is rejected', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- T5: 61 people in a 60-seat lab
    SET v_err = 0;
    CALL sp_request_booking(4, 1, 'Test over capacity',
                            '2026-12-10 10:00:00', '2026-12-10 11:00:00', 61, @t_tmp);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Expected users above capacity is rejected', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------- Approval workflow (on the booking from T2) ----------

    -- T6: a student cannot approve their own booking
    SET v_err = 0;
    CALL sp_decide_booking(v_new_id, 4, 'APPROVED', 'Self-approval attempt');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Student cannot approve a booking', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- T7: coordinator approves the pending booking
    SET v_err = 0;
    CALL sp_decide_booking(v_new_id, 23, 'APPROVED', 'Approved for DBMS session');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Coordinator approves a pending booking', 'SUCCESS',
            IF(v_err = 0, 'PASS', 'FAIL'));

    -- T8: an approved booking cannot be decided again
    SET v_err = 0;
    CALL sp_decide_booking(v_new_id, 23, 'REJECTED', 'Second decision attempt');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('A decided booking cannot be decided again', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------- Cancellation rules ----------

    -- T9: an unrelated student cannot cancel someone else's booking
    SET v_err = 0;
    CALL sp_cancel_booking(v_new_id, 7, 'Cancel attempt by another student');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Another student cannot cancel the booking', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- T10: the owner cancels an approved booking
    SET v_err = 0;
    CALL sp_cancel_booking(v_new_id, 4, 'Schedule change');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Owner cancels an approved booking', 'SUCCESS',
            IF(v_err = 0, 'PASS', 'FAIL'));

    -- T11: a cancelled booking cannot be cancelled again
    SET v_err = 0;
    CALL sp_cancel_booking(v_new_id, 4, 'Second cancel attempt');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('A cancelled booking cannot be cancelled again', 'ERROR',
            IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------- Audit and link-table checks ----------

    -- T12: audit trail has exactly 3 entries: created, approved, cancelled
    SELECT COUNT(*) INTO v_audit FROM booking_audit WHERE booking_id = v_new_id;
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Audit trail records create, approve and cancel (3 rows)', 'AUDIT=3',
            IF(v_audit = 3, 'PASS', 'FAIL'));

    -- T13: one approval row and one cancellation row exist for the booking
    SELECT (SELECT COUNT(*) FROM approval     WHERE booking_id = v_new_id)
         + (SELECT COUNT(*) FROM cancellation WHERE booking_id = v_new_id)
      INTO v_links;
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('One approval and one cancellation row exist', 'LINKS=2',
            IF(v_links = 2, 'PASS', 'FAIL'));

    -- ---------- Cleanup: remove the test booking and its linked rows ----------
    DELETE FROM booking_audit WHERE booking_id = v_new_id;
    DELETE FROM cancellation  WHERE booking_id = v_new_id;
    DELETE FROM approval      WHERE booking_id = v_new_id;
    DELETE FROM booking       WHERE booking_id = v_new_id;   -- booking_item cascades
END$$

DELIMITER ;

CALL sp_run_booking_tests();

SELECT test_no, test_name, expectation, outcome FROM test_results ORDER BY test_no;

SELECT
    COUNT(*)                AS total_tests,
    SUM(outcome = 'PASS')   AS passed,
    SUM(outcome = 'FAIL')   AS failed
FROM test_results;

-- =====================================================================
-- PART B: Role-based access control (run as root)
--   Students get EXECUTE on the booking procedures only. Direct table
--   writes are not granted, so all changes go through the rules above.
-- =====================================================================

CREATE USER IF NOT EXISTS 'campus_student'@'localhost'     IDENTIFIED BY 'Student#2026';
CREATE USER IF NOT EXISTS 'campus_coordinator'@'localhost' IDENTIFIED BY 'Coord#2026';

-- Students: read-only reference data and their own booking view,
-- plus EXECUTE on the request and cancel procedures.
GRANT SELECT ON smart_campus.resource_type         TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.resource              TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.location              TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.department            TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.v_current_availability TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.v_booking_details     TO 'campus_student'@'localhost';
GRANT EXECUTE ON PROCEDURE smart_campus.sp_request_booking TO 'campus_student'@'localhost';
GRANT EXECUTE ON PROCEDURE smart_campus.sp_cancel_booking  TO 'campus_student'@'localhost';

-- Coordinators: everything students have, plus the approval queue and decisions.
GRANT SELECT ON smart_campus.* TO 'campus_coordinator'@'localhost';
GRANT EXECUTE ON PROCEDURE smart_campus.sp_request_booking TO 'campus_coordinator'@'localhost';
GRANT EXECUTE ON PROCEDURE smart_campus.sp_decide_booking  TO 'campus_coordinator'@'localhost';
GRANT EXECUTE ON PROCEDURE smart_campus.sp_cancel_booking  TO 'campus_coordinator'@'localhost';

FLUSH PRIVILEGES;

SHOW GRANTS FOR 'campus_student'@'localhost';

-- ---------------------------------------------------------------------
-- MANUAL SECURITY TESTS
--   Open a NEW Workbench connection logged in as campus_student
--   (user: campus_student, password: Student#2026). Then run:
--
--   USE smart_campus;
--
--   -- S1: direct insert into approval -> ERROR 1142 (command denied)
--   INSERT INTO approval (booking_id, approver_id, decision)
--   VALUES (2, 9, 'APPROVED');
--
--   -- S2: direct insert into booking -> ERROR 1142 (command denied)
--   INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
--   VALUES (4, 'Direct insert', '2026-12-10 10:00:00', '2026-12-10 11:00:00', 5, 'PENDING');
--
--   -- S3: request through the procedure -> SUCCESS (this is the allowed path)
--   CALL sp_request_booking(4, 1, 'Student request via procedure',
--                           '2026-12-10 10:00:00', '2026-12-10 11:00:00', 5, @s_id);
--   SELECT @s_id;
--
--   -- Then switch back to root and delete the demo booking:
--   DELETE FROM booking WHERE purpose = 'Student request via procedure';
-- ---------------------------------------------------------------------

-- =====================================================================
-- PART C: SQL injection prevention (prepared statement)
-- =====================================================================

-- Malicious input: tries to make the WHERE clause always true
SET @code = "LAB-305' OR '1'='1";

PREPARE stmt_lookup FROM
    'SELECT resource_id, resource_code, resource_name FROM resource WHERE resource_code = ?';
EXECUTE stmt_lookup USING @code;     -- Expected: 0 rows. The input is treated as text.

-- Normal input for comparison
SET @code = 'LAB-305';
EXECUTE stmt_lookup USING @code;     -- Expected: 1 row (LAB-305)

DEALLOCATE PREPARE stmt_lookup;