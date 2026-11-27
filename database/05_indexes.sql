-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 05_indexes.sql : performance indexes with query-plan evidence
-- Run order: 01 -> 02 -> 03 -> 04 -> 05
--
-- MySQL already creates an index on every foreign key column, so the
-- indexes below are composite indexes built for the actual query
-- patterns of the application.
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- Index 1: booking availability / overlap check
--   Query: active bookings whose time range overlaps a requested slot.
--   Columns: status (equality), start_time and end_time (range).
-- ---------------------------------------------------------------------
CREATE INDEX idx_booking_status_time ON booking (status, start_time, end_time);

-- ---------------------------------------------------------------------
-- Index 2: resource schedule lookup
--   Query: all bookings for one resource (join booking_item to booking).
--   Columns: resource_id first, so the lookup starts from the resource.
-- ---------------------------------------------------------------------
CREATE INDEX idx_item_resource_booking ON booking_item (resource_id, booking_id);

-- ---------------------------------------------------------------------
-- Index 3: user booking history
--   Query: "my bookings" sorted by date.
-- ---------------------------------------------------------------------
CREATE INDEX idx_booking_user_time ON booking (user_id, start_time);

-- ---------------------------------------------------------------------
-- Index 4: maintenance conflict check
--   Query: open maintenance windows for a resource that overlap a slot.
-- ---------------------------------------------------------------------
CREATE INDEX idx_maint_resource_status_time ON maintenance (resource_id, status, start_time, end_time);

-- ---------------------------------------------------------------------
-- Query-plan evidence
-- EXPLAIN ANALYZE shows the actual access path and row counts.
-- Expected: "Index range scan" or "Index lookup" on the new indexes,
-- not "Table scan".
-- ---------------------------------------------------------------------

-- Q1: overlap check for LAB-305 on 23 Nov 2026, 11:00-13:00
EXPLAIN ANALYZE
SELECT b.booking_id, b.start_time, b.end_time, b.status
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE bi.resource_id = 1
  AND b.status IN ('PENDING', 'APPROVED')
  AND b.start_time < '2026-11-23 13:00:00'
  AND b.end_time   > '2026-11-23 11:00:00';

-- Q2: pending approval queue (coordinator's view)
EXPLAIN ANALYZE
SELECT booking_id, start_time, end_time
FROM booking
WHERE status = 'PENDING'
ORDER BY start_time;

-- Q3: one user's booking history
EXPLAIN ANALYZE
SELECT booking_id, start_time, status
FROM booking
WHERE user_id = 4
ORDER BY start_time;

-- Q4: maintenance windows overlapping a slot on LAB-305
EXPLAIN ANALYZE
SELECT maintenance_id, start_time, end_time
FROM maintenance
WHERE resource_id = 1
  AND status <> 'COMPLETED'
  AND start_time < '2026-12-03 11:00:00'
  AND end_time   > '2026-12-03 09:00:00';

-- Index inventory: confirm all four indexes exist
SELECT table_name, index_name, GROUP_CONCAT(column_name ORDER BY seq_in_index) AS columns
FROM information_schema.statistics
WHERE table_schema = 'smart_campus'
  AND index_name IN ('idx_booking_status_time', 'idx_item_resource_booking',
                     'idx_booking_user_time', 'idx_maint_resource_status_time')
GROUP BY table_name, index_name;
