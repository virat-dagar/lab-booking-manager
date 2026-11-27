-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 09_transactions_demo.sql : COMMIT, ROLLBACK, SAVEPOINT and concurrency
-- Run order: 01 -> ... -> 08 -> 09
--
-- Parts 1 and 2 run in one session.
-- Part 3 needs TWO Workbench connections (tabs). Run the steps in the
-- order shown, switching tabs where marked.
-- =====================================================================

USE smart_campus;

-- =====================================================================
-- PART 1: ROLLBACK undoes everything, including audit rows
-- =====================================================================
START TRANSACTION;

INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
VALUES (4, 'Rollback demo', '2026-11-27 10:00:00', '2026-11-27 11:00:00', 10, 'PENDING');

-- Visible inside the transaction
SELECT booking_id, purpose, status FROM booking WHERE purpose = 'Rollback demo';

ROLLBACK;

-- Expected: 0. The booking and its audit row were both undone.
SELECT COUNT(*) AS rollback_demo_rows FROM booking WHERE purpose = 'Rollback demo';

-- =====================================================================
-- PART 2: SAVEPOINT removes one step and keeps the rest
--   Only plain INSERTs are used here. Procedures call COMMIT internally,
--   which would end this transaction early.
-- =====================================================================
START TRANSACTION;

INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
VALUES (4, 'Savepoint demo - main booking', '2026-11-27 13:00:00', '2026-11-27 14:00:00', 10, 'PENDING');

SAVEPOINT after_main_booking;

INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
VALUES (4, 'Savepoint demo - accidental duplicate', '2026-11-27 15:00:00', '2026-11-27 16:00:00', 10, 'PENDING');

ROLLBACK TO SAVEPOINT after_main_booking;   -- removes only the duplicate

COMMIT;

-- Expected: only "Savepoint demo - main booking"
SELECT booking_id, purpose FROM booking WHERE purpose LIKE 'Savepoint demo%';

-- =====================================================================
-- PART 3: Two sessions competing for LAB-305 (resource 1)
--
-- Setup: Session 1 and Session 2 are two Workbench connections.
--   * Session 1 holds the lock on LAB-305 and books 14:00-16:00.
--   * Session 2 asks for 15:00-17:00 on the same day.
--   * Session 2 must WAIT for Session 1, then be REJECTED once Session 1
--     commits, because the two slots overlap.
--
-- Existing data on 23 Nov 2026: booking 1 is 10:00-12:00 (APPROVED).
-- =====================================================================

-- ---------------- SESSION 2: run first (set the wait limit) ----------
-- SET SESSION innodb_lock_wait_timeout = 60;   -- allow Session 2 to wait

-- ---------------- SESSION 1: step 1 -- take the lock ----------------
-- START TRANSACTION;
-- SELECT resource_id, resource_code FROM resource WHERE resource_id = 1 FOR UPDATE;
--   Shows LAB-305. Session 1 now holds the row lock.

-- ---------------- SESSION 1: step 2 -- hold a booking ---------------
-- INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
-- VALUES (4, 'Concurrency demo - Session 1', '2026-11-23 14:00:00', '2026-11-23 16:00:00', 20, 'PENDING');
-- SET @s1_id = LAST_INSERT_ID();
-- INSERT INTO booking_item (booking_id, resource_id) VALUES (@s1_id, 1);
--   Not committed yet. Other sessions cannot see this booking.

-- ---------------- SESSION 2: step 3 -- request the same resource ----
-- CALL sp_request_booking(5, 1, 'Concurrency demo - Session 2',
--                         '2026-11-23 15:00:00', '2026-11-23 17:00:00', 20, @s2_id);
--   THIS STATEMENT BLOCKS. It is waiting on the row lock held by Session 1.
--   Do not switch tabs to run anything else until step 4 is done.

-- ---------------- SESSION 1: step 4 -- release the lock -------------
-- COMMIT;
--   Session 2 resumes immediately.

-- ---------------- SESSION 2: result ---------------------------------
--   Expected: ERROR 45000 "Requested slot overlaps an existing booking".
--   Session 2 was blocked until Session 1 committed, then saw the new
--   booking and rejected its own request. No double booking happened.

-- ---------------- VARIANT: Session 1 rolls back instead -------------
--   Replace Session 1 step 4 with:   ROLLBACK;
--   Session 2 then gets the lock, finds no conflict, and succeeds.
--   Check with:   SELECT @s2_id;   and   SELECT booking_id, purpose, status
--                 FROM booking WHERE purpose = 'Concurrency demo - Session 2';

-- ---------------- VARIANT: lock wait timeout ------------------------
--   In Session 2, use the default timeout:  SET SESSION innodb_lock_wait_timeout = 5;
--   If Session 1 does not COMMIT or ROLLBACK within 5 seconds, Session 2
--   fails with MySQL error 1205 "Lock wait timeout exceeded". Session 2's
--   procedure rolls back, so nothing is saved.

-- =====================================================================
-- CLEANUP: remove all demo bookings so the seed data stays as it was.
-- Run this in Session 1 after the demo, or before running 10_test_queries.sql.
-- =====================================================================
DELETE FROM booking_audit
WHERE booking_id IN (
    SELECT booking_id FROM booking
    WHERE purpose LIKE 'Concurrency demo%'
       OR purpose LIKE 'Savepoint demo%'
       OR purpose LIKE 'Rollback demo%'
);

DELETE FROM booking
WHERE purpose LIKE 'Concurrency demo%'
   OR purpose LIKE 'Savepoint demo%'
   OR purpose LIKE 'Rollback demo%';

-- Expected: 234 bookings, the same as after the seed
SELECT COUNT(*) AS bookings_after_cleanup FROM booking;
