-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 03_constraints.sql : integrity test suite
-- Run order: 01_schema.sql -> 02_seed.sql -> 03_constraints.sql
--
-- Each negative test tries to break one rule. It PASSES when MySQL
-- rejects the statement. The positive test PASSES when a valid
-- statement succeeds. Nothing in this file leaves data behind.
-- =====================================================================

USE smart_campus;

-- Results table (temporary: lives only for this session)
DROP TEMPORARY TABLE IF EXISTS test_results;
CREATE TEMPORARY TABLE test_results (
    test_no      INT AUTO_INCREMENT PRIMARY KEY,
    test_name    VARCHAR(100) NOT NULL,
    expectation  VARCHAR(20)  NOT NULL,
    outcome      VARCHAR(10)  NOT NULL
);

DROP PROCEDURE IF EXISTS sp_run_integrity_tests;

DELIMITER $$

CREATE PROCEDURE sp_run_integrity_tests()
BEGIN
    DECLARE v_err INT DEFAULT 0;
    -- Any SQL error sets the flag and lets the test continue
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION SET v_err = 1;
    -- ENUM truncation (error 1265) is raised as a warning inside stored
    -- procedures, so warnings must also set the flag
    DECLARE CONTINUE HANDLER FOR SQLWARNING SET v_err = 1;

    -- ---------------- KEYS & UNIQUE ----------------

    -- T1: duplicate resource code (UNIQUE)
    SET v_err = 0;
    INSERT INTO resource (resource_code, resource_name, type_id, location_id, coordinator_id, capacity)
    VALUES ('LAB-305', 'Duplicate lab', 1, 1, 23, 10);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Duplicate resource_code is rejected', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T2: same resource twice in one booking (UNIQUE booking_id + resource_id)
    SET v_err = 0;
    INSERT INTO booking_item (booking_id, resource_id) VALUES (1, 1);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Same resource twice in one booking is rejected', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T3: second approval for the same booking (UNIQUE booking_id)
    SET v_err = 0;
    INSERT INTO approval (booking_id, approver_id, decision) VALUES (1, 24, 'APPROVED');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Second approval for one booking is rejected', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------------- FOREIGN KEYS ----------------

    -- T4: booking for a user who does not exist
    SET v_err = 0;
    INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
    VALUES (999, 'Ghost user', '2026-12-10 10:00:00', '2026-12-10 12:00:00', 5, 'PENDING');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Booking with unknown user is rejected (FK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T5: delete a department that still has users (RESTRICT)
    SET v_err = 0;
    DELETE FROM department WHERE dept_id = 1;
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Deleting a department with users is rejected (FK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T6: approval that points to a booking that does not exist
    SET v_err = 0;
    INSERT INTO approval (booking_id, approver_id, decision) VALUES (9999, 24, 'APPROVED');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Approval for unknown booking is rejected (FK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------------- CHECK CONSTRAINTS ----------------

    -- T7: booking that ends before it starts
    SET v_err = 0;
    INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
    VALUES (4, 'Reversed times', '2026-12-10 12:00:00', '2026-12-10 10:00:00', 5, 'PENDING');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('End time before start time is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T8: booking with zero expected users
    SET v_err = 0;
    INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
    VALUES (4, 'No people', '2026-12-10 10:00:00', '2026-12-10 12:00:00', 0, 'PENDING');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Zero expected users is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T9: negative resource capacity
    SET v_err = 0;
    INSERT INTO resource (resource_code, resource_name, type_id, location_id, coordinator_id, capacity)
    VALUES ('TEST-NEG', 'Negative capacity', 1, 1, 23, -1);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Negative capacity is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T10: maintenance that ends before it starts
    SET v_err = 0;
    INSERT INTO maintenance (resource_id, reported_by, issue_description, start_time, end_time)
    VALUES (1, 23, 'Reversed window', '2026-12-10 17:00:00', '2026-12-10 09:00:00');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Maintenance end before start is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T11: negative maintenance cost
    SET v_err = 0;
    INSERT INTO maintenance (resource_id, reported_by, issue_description, start_time, end_time, cost)
    VALUES (1, 23, 'Negative cost', '2026-12-10 09:00:00', '2026-12-10 17:00:00', -50.00);
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Negative maintenance cost is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T12: check-out before check-in (booking_item 2 has no usage log yet)
    SET v_err = 0;
    INSERT INTO usage_log (booking_item_id, checkin_time, checkout_time)
    VALUES (2, '2026-11-30 15:00:00', '2026-11-30 14:00:00');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Checkout before checkin is rejected (CHECK)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------------- ENUM / DOMAIN RULES ----------------

    -- T13: invalid booking status
    SET v_err = 0;
    INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
    VALUES (4, 'Bad status', '2026-12-10 10:00:00', '2026-12-10 12:00:00', 5, 'BOGUS');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Invalid booking status is rejected (ENUM)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T14: invalid user role
    SET v_err = 0;
    INSERT INTO app_user (dept_id, full_name, email, role)
    VALUES (1, 'Test Role', 'test.role@krmu.edu.in', 'JANITOR');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Invalid user role is rejected (ENUM)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- T15: duplicate user email (UNIQUE)
    SET v_err = 0;
    INSERT INTO app_user (dept_id, full_name, email, role)
    VALUES (1, 'Copy of Anita', 'anita.sharma@krmu.edu.in', 'FACULTY');
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Duplicate user email is rejected (UNIQUE)', 'ERROR', IF(v_err = 1, 'PASS', 'FAIL'));

    -- ---------------- POSITIVE TEST ----------------

    -- P1: a valid row is accepted, then removed so the seed data stays unchanged
    SET v_err = 0;
    INSERT INTO department (dept_code, dept_name) VALUES ('TST', 'Test Department');
    DELETE FROM department WHERE dept_code = 'TST';
    INSERT INTO test_results (test_name, expectation, outcome)
    VALUES ('Valid insert and delete succeed', 'SUCCESS', IF(v_err = 0, 'PASS', 'FAIL'));
END$$

DELIMITER ;

-- Run the suite and show the results
CALL sp_run_integrity_tests();

SELECT test_no, test_name, expectation, outcome FROM test_results ORDER BY test_no;

SELECT
    COUNT(*)                                  AS total_tests,
    SUM(outcome = 'PASS')                     AS passed,
    SUM(outcome = 'FAIL')                     AS failed
FROM test_results;
