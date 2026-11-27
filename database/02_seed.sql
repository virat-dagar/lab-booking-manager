-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 02_seed.sql : realistic sample data (run AFTER 01_schema.sql)
-- Run order: 01_schema.sql -> 02_seed.sql
--
-- Design of the data:
--   * Bookings 101-330 are generated, one per day, so no two generated
--     bookings can ever overlap. This keeps the dataset conflict-free.
--   * LAB-305 (resource 1) has only the explicit bookings 1-4, so the
--     overlap test scenarios are fully under our control.
--   * Bookings 1-4 are hand-written scenarios (see notes below).
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- 1. DEPARTMENT (5)
-- ---------------------------------------------------------------------
INSERT INTO department (dept_id, dept_code, dept_name) VALUES
(1, 'CSE',  'Computer Science and Engineering'),
(2, 'ECE',  'Electronics and Communication Engineering'),
(3, 'MECH', 'Mechanical Engineering'),
(4, 'EEE',  'Electrical and Electronics Engineering'),
(5, 'ADMN', 'Central Administration');

-- ---------------------------------------------------------------------
-- 2. LOCATION (10)
-- ---------------------------------------------------------------------
INSERT INTO location (location_id, building, floor_no, room_code) VALUES
(1,  'Block B', 3, 'B-305'),
(2,  'Block B', 3, 'B-306'),
(3,  'Block B', 2, 'B-201'),
(4,  'Block A', 1, 'A-101'),
(5,  'Block A', 2, 'A-204'),
(6,  'Block C', 1, 'C-110'),
(7,  'Block C', 3, 'C-302'),
(8,  'Block D', 0, 'D-001'),
(9,  'Block D', 1, 'D-115'),
(10, 'Block C', 2, 'C-210');

-- ---------------------------------------------------------------------
-- 3. RESOURCE_TYPE (6)
-- ---------------------------------------------------------------------
INSERT INTO resource_type (type_id, type_name, description, requires_approval, max_booking_hours) VALUES
(1, 'Computer Lab',        'Lab with workstations',            TRUE,  4),
(2, 'Electronics Lab',     'Hardware and circuits lab',        TRUE,  4),
(3, 'Seminar Hall',        'Large hall for talks and events',  TRUE,  3),
(4, 'Smart Classroom',     'Classroom with AV equipment',      FALSE, 2),
(5, 'Portable Equipment',  'Projectors, printers, IoT kits',   FALSE, 24),
(6, 'Research Equipment',  'Instruments for research work',    TRUE,  6);

-- ---------------------------------------------------------------------
-- 4. APP_USER (25)
--    1-22  students / faculty (requesters)
--    23-24 coordinators (own labs and equipment)
--    25    admin
-- ---------------------------------------------------------------------
INSERT INTO app_user (user_id, dept_id, full_name, email, phone, role, is_active) VALUES
(1,  1, 'Dr. Anita Sharma',      'anita.sharma@krmu.edu.in',     '9810000001', 'FACULTY',     TRUE),
(2,  2, 'Prof. Rajesh Verma',    'rajesh.verma@krmu.edu.in',     '9810000002', 'FACULTY',     TRUE),
(3,  1, 'Dr. Meena Iyer',        'meena.iyer@krmu.edu.in',       '9810000003', 'FACULTY',     TRUE),
(4,  1, 'Rohan Gupta',           'rohan.gupta@krmu.edu.in',      '9810000004', 'STUDENT',     TRUE),
(5,  1, 'Priya Singh',           'priya.singh@krmu.edu.in',      '9810000005', 'STUDENT',     TRUE),
(6,  2, 'Aman Khan',             'aman.khan@krmu.edu.in',        '9810000006', 'STUDENT',     TRUE),
(7,  3, 'Sneha Patel',           'sneha.patel@krmu.edu.in',      '9810000007', 'STUDENT',     TRUE),
(8,  3, 'Karan Mehta',           'karan.mehta@krmu.edu.in',      '9810000008', 'STUDENT',     TRUE),
(9,  1, 'Neha Joshi',            'neha.joshi@krmu.edu.in',       '9810000009', 'STUDENT',     TRUE),
(10, 4, 'Dr. Suresh Kulkarni',   'suresh.kulkarni@krmu.edu.in',  '9810000010', 'FACULTY',     TRUE),
(11, 2, 'Kavita Menon',          'kavita.menon@krmu.edu.in',     '9810000011', 'STUDENT',     TRUE),
(12, 2, 'Ishita Bose',           'ishita.bose@krmu.edu.in',      '9810000012', 'STUDENT',     TRUE),
(13, 4, 'Vikram Rao',            'vikram.rao@krmu.edu.in',       '9810000013', 'STUDENT',     TRUE),
(14, 3, 'Arjun Nair',            'arjun.nair@krmu.edu.in',       '9810000014', 'STUDENT',     TRUE),
(15, 4, 'Pooja Yadav',           'pooja.yadav@krmu.edu.in',      '9810000015', 'STUDENT',     TRUE),
(16, 2, 'Rahul Desai',           'rahul.desai@krmu.edu.in',      '9810000016', 'STUDENT',     TRUE),
(17, 1, 'Sanya Malhotra',        'sanya.malhotra@krmu.edu.in',   '9810000017', 'STUDENT',     TRUE),
(18, 3, 'Nikhil Joshi',          'nikhil.joshi@krmu.edu.in',     '9810000018', 'STUDENT',     TRUE),
(19, 1, 'Dr. Farah Siddiqui',    'farah.siddiqui@krmu.edu.in',   '9810000019', 'FACULTY',     TRUE),
(20, 4, 'Manoj Tiwari',          'manoj.tiwari@krmu.edu.in',     '9810000020', 'STUDENT',     TRUE),
(21, 2, 'Ritu Agarwal',          'ritu.agarwal@krmu.edu.in',     '9810000021', 'STUDENT',     TRUE),
(22, 3, 'Gaurav Saxena',         'gaurav.saxena@krmu.edu.in',    '9810000022', 'STUDENT',     TRUE),
(23, 1, 'Lalit Chauhan',         'lalit.chauhan@krmu.edu.in',    '9810000023', 'COORDINATOR', TRUE),
(24, 4, 'Sunita Rawat',          'sunita.rawat@krmu.edu.in',     '9810000024', 'COORDINATOR', TRUE),
(25, 5, 'Harish Bhatt',          'harish.bhatt@krmu.edu.in',     '9810000025', 'ADMIN',       TRUE);

-- ---------------------------------------------------------------------
-- 5. RESOURCE (15)   resource 1 = LAB-305 (the capstone's key example)
-- ---------------------------------------------------------------------
INSERT INTO resource (resource_id, resource_code, resource_name, type_id, location_id, coordinator_id, capacity, is_active) VALUES
(1,  'LAB-305',     'Computer Lab 305',        1, 1,  23, 60,  TRUE),
(2,  'LAB-306',     'Computer Lab 306',        1, 2,  23, 60,  TRUE),
(3,  'ELEC-101',    'Electronics Lab 101',     2, 4,  24, 30,  TRUE),
(4,  'SEM-A',       'Seminar Hall A',          3, 8,  25, 150, TRUE),
(5,  'SEM-B',       'Seminar Hall B',          3, 9,  25, 120, TRUE),
(6,  'SC-201',      'Smart Classroom 201',     4, 3,  23, 60,  TRUE),
(7,  'PROJ-01',     'Epson Projector 01',      5, 6,  25, 1,   TRUE),
(8,  'PROJ-02',     'Epson Projector 02',      5, 6,  25, 1,   TRUE),
(9,  '3DP-01',      'Creality 3D Printer 01',  5, 7,  24, 1,   TRUE),
(10, '3DP-02',      'Creality 3D Printer 02',  5, 7,  24, 1,   TRUE),
(11, 'OSC-01',      'Digital Oscilloscope 01', 5, 5,  24, 1,   TRUE),
(12, 'IOT-01',      'Arduino IoT Kit 01',      5, 10, 24, 1,   TRUE),
(13, 'RPI-01',      'Raspberry Pi IoT Kit 01', 5, 10, 24, 1,   TRUE),
(14, 'UVVIS-01',    'UV-Vis Spectrometer 01',  6, 5,  24, 1,   TRUE),
(15, 'RES-102',     'Research Lab 102',        6, 7,  24, 15,  TRUE);

-- ---------------------------------------------------------------------
-- 6. BOOKING : hand-written scenarios (ids 1-4)
--    1  LAB-305 10:00-12:00 on 23 Nov, APPROVED   <- the existing booking
--       Test: 11:00-13:00 must be REJECTED, 12:00-14:00 must be ACCEPTED
--    2  LAB-305 14:00-16:00 on 30 Nov, PENDING
--    3  LAB-305 09:00-11:00 on 3 Dec,  REJECTED
--    4  LAB-305 13:00-15:00 on 14 Oct, COMPLETED (past usage)
-- ---------------------------------------------------------------------
INSERT INTO booking (booking_id, user_id, purpose, start_time, end_time, expected_users, status, created_at) VALUES
(1, 1, 'DBMS practical - Batch A',          '2026-11-23 10:00:00', '2026-11-23 12:00:00', 60, 'APPROVED',  '2026-11-16 10:00:00'),
(2, 9, 'Mini-project demo preparation',     '2026-11-30 14:00:00', '2026-11-30 16:00:00', 20, 'PENDING',   '2026-11-24 09:30:00'),
(3, 6, 'Hackathon practice',                '2026-12-03 09:00:00', '2026-12-03 11:00:00', 40, 'REJECTED',  '2026-11-20 14:15:00'),
(4, 4, 'Web development practice',          '2026-10-14 13:00:00', '2026-10-14 15:00:00', 45, 'COMPLETED', '2026-10-07 11:00:00');

INSERT INTO booking_item (booking_id, resource_id) VALUES
(1, 1),
(2, 1),
(3, 1),
(4, 1);

-- ---------------------------------------------------------------------
-- 7. BOOKING : generated (ids 101-330, one per day, 1 Sep 2026 onward)
--    n = 0..229.  Dates 1 Sep 2026 to 17 Apr 2027.
--    Status: n < 85 is before 25 Nov 2026 (past), otherwise upcoming.
-- ---------------------------------------------------------------------
INSERT INTO booking (booking_id, user_id, purpose, start_time, end_time, expected_users, status, created_at)
WITH RECURSIVE seq (n) AS (
    SELECT 0
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 229
)
SELECT
    101 + n,
    1 + (n MOD 22),
    ELT(n MOD 6 + 1,
        'Lab practical session',
        'Workshop',
        'Project demo',
        'Seminar',
        'Research experiment',
        'Guest lecture'),
    TIMESTAMP('2026-09-01') + INTERVAL n DAY + INTERVAL (9 + (n MOD 3) * 2) HOUR,
    TIMESTAMP('2026-09-01') + INTERVAL n DAY + INTERVAL (11 + (n MOD 3) * 2) HOUR,
    5 + (n MOD 40),
    CASE
        WHEN n < 85 AND n MOD 10 = 0 THEN 'CANCELLED'
        WHEN n < 85 AND n MOD 10 = 1 THEN 'REJECTED'
        WHEN n < 85                  THEN 'COMPLETED'
        WHEN n MOD 10 = 0            THEN 'CANCELLED'
        WHEN n MOD 10 = 1            THEN 'PENDING'
        ELSE 'APPROVED'
    END,
    TIMESTAMP('2026-09-01') + INTERVAL n DAY - INTERVAL 5 DAY
FROM seq;

-- One resource per generated booking (resources 2-15, never LAB-305)
INSERT INTO booking_item (booking_id, resource_id)
WITH RECURSIVE seq (n) AS (
    SELECT 0 UNION ALL SELECT n + 1 FROM seq WHERE n < 229
)
SELECT 101 + n, 2 + (n MOD 14) FROM seq;

-- Second resource for every 5th generated booking (a different resource)
INSERT INTO booking_item (booking_id, resource_id)
WITH RECURSIVE seq (n) AS (
    SELECT 0 UNION ALL SELECT n + 1 FROM seq WHERE n < 229
)
SELECT 101 + n, 2 + ((n + 3) MOD 14) FROM seq WHERE n MOD 5 = 0;

-- ---------------------------------------------------------------------
-- 8. APPROVAL : one decision for every booking that passed the approval step
-- ---------------------------------------------------------------------
INSERT INTO approval (booking_id, approver_id, decision, remarks, decided_at)
SELECT
    b.booking_id,
    IF(b.booking_id MOD 2 = 0, 23, 24),
    CASE WHEN b.status = 'REJECTED' THEN 'REJECTED' ELSE 'APPROVED' END,
    CASE WHEN b.status = 'REJECTED' THEN 'Clashes with a departmental exam schedule' ELSE NULL END,
    b.created_at + INTERVAL 1 DAY
FROM booking b
WHERE b.status IN ('APPROVED', 'COMPLETED', 'REJECTED', 'CANCELLED');

-- ---------------------------------------------------------------------
-- 9. CANCELLATION : every cancelled booking
-- ---------------------------------------------------------------------
INSERT INTO cancellation (booking_id, cancelled_by, reason, cancelled_at)
SELECT
    b.booking_id,
    b.user_id,
    'Schedule change',
    b.created_at + INTERVAL 2 DAY
FROM booking b
WHERE b.status = 'CANCELLED';

-- ---------------------------------------------------------------------
-- 10. MAINTENANCE : downtime windows
--     All windows sit outside the generated booking period (1 Sep 2026 to
--     17 Apr 2027), so they do not conflict with existing bookings.
-- ---------------------------------------------------------------------
INSERT INTO maintenance (resource_id, reported_by, issue_description, start_time, end_time, status, cost) VALUES
(1,  23, 'AC servicing',                    '2026-08-20 09:00:00', '2026-08-20 17:00:00', 'COMPLETED',  4500.00),
(9,  24, 'Nozzle replacement',              '2026-08-10 10:00:00', '2026-08-11 16:00:00', 'COMPLETED',   800.00),
(3,  24, 'Oscilloscope probe calibration',  '2027-04-25 09:00:00', '2027-04-26 17:00:00', 'SCHEDULED',  1200.00),
(15, 24, 'Ventilation repair',              '2027-05-02 09:00:00', '2027-05-03 17:00:00', 'SCHEDULED',  2500.00);

-- ---------------------------------------------------------------------
-- 11. USAGE_LOG : one check-in / check-out per item of every completed booking
-- ---------------------------------------------------------------------
INSERT INTO usage_log (booking_item_id, checkin_time, checkout_time, condition_notes)
SELECT
    bi.booking_item_id,
    b.start_time + INTERVAL 5 MINUTE,
    b.end_time   - INTERVAL 5 MINUTE,
    'Equipment in good condition'
FROM booking_item bi
JOIN booking b ON b.booking_id = bi.booking_id
WHERE b.status = 'COMPLETED';

-- booking_audit is left empty on purpose: triggers in 06_triggers.sql
-- will populate it from the next change onward.

-- =====================================================================
-- VERIFICATION
-- =====================================================================

-- Row counts per table (bookings total should be 234; overall 200+)
SELECT 'department'    AS table_name, COUNT(*) AS row_count FROM department
UNION ALL SELECT 'app_user',      COUNT(*) FROM app_user
UNION ALL SELECT 'location',      COUNT(*) FROM location
UNION ALL SELECT 'resource_type', COUNT(*) FROM resource_type
UNION ALL SELECT 'resource',      COUNT(*) FROM resource
UNION ALL SELECT 'booking',       COUNT(*) FROM booking
UNION ALL SELECT 'booking_item',  COUNT(*) FROM booking_item
UNION ALL SELECT 'approval',      COUNT(*) FROM approval
UNION ALL SELECT 'cancellation',  COUNT(*) FROM cancellation
UNION ALL SELECT 'maintenance',   COUNT(*) FROM maintenance
UNION ALL SELECT 'usage_log',     COUNT(*) FROM usage_log;

-- Booking status distribution
SELECT status, COUNT(*) AS total FROM booking GROUP BY status ORDER BY total DESC;

-- Overlap check: expect 0 rows (no double bookings among active bookings)
SELECT b1.booking_id AS booking_a, b2.booking_id AS booking_b, bi1.resource_id
FROM booking b1
JOIN booking_item bi1 ON bi1.booking_id = b1.booking_id
JOIN booking_item bi2 ON bi2.resource_id = bi1.resource_id
JOIN booking b2       ON b2.booking_id = bi2.booking_id
WHERE b1.booking_id < b2.booking_id
  AND b1.status IN ('PENDING', 'APPROVED')
  AND b2.status IN ('PENDING', 'APPROVED')
  AND b1.start_time < b2.end_time
  AND b1.end_time   > b2.start_time;

-- Maintenance conflict check: expect 0 rows
SELECT b.booking_id, m.maintenance_id
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN maintenance m   ON m.resource_id = bi.resource_id
WHERE b.status IN ('PENDING', 'APPROVED')
  AND b.start_time < m.end_time
  AND b.end_time   > m.start_time;

-- LAB-305 timeline (should show bookings 1-4 and nothing else)
SELECT b.booking_id, b.start_time, b.end_time, b.status
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE bi.resource_id = 1
ORDER BY b.start_time;
