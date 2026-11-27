-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 04_views.sql : reporting and dashboard views
-- Run order: 01_schema.sql -> 02_seed.sql -> 04_views.sql
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- 1. v_booking_details : one row per booking with requester, department
--    and the list of requested resource codes
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_booking_details;
CREATE VIEW v_booking_details AS
SELECT
    b.booking_id,
    u.full_name       AS requester,
    u.email           AS requester_email,
    d.dept_name       AS department,
    b.purpose,
    b.start_time,
    b.end_time,
    b.expected_users,
    b.status,
    GROUP_CONCAT(r.resource_code ORDER BY r.resource_code SEPARATOR ', ') AS resources
FROM booking b
JOIN app_user u      ON u.user_id = b.user_id
JOIN department d    ON d.dept_id = u.dept_id
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN resource r      ON r.resource_id = bi.resource_id
GROUP BY b.booking_id, u.full_name, u.email, d.dept_name,
         b.purpose, b.start_time, b.end_time, b.expected_users, b.status;

-- ---------------------------------------------------------------------
-- 2. v_pending_approvals : the coordinator's to-do list
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_pending_approvals;
CREATE VIEW v_pending_approvals AS
SELECT
    b.booking_id,
    u.full_name       AS requester,
    d.dept_name       AS department,
    r.resource_code,
    b.start_time,
    b.end_time,
    b.purpose
FROM booking b
JOIN app_user u      ON u.user_id = b.user_id
JOIN department d    ON d.dept_id = u.dept_id
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN resource r      ON r.resource_id = bi.resource_id
JOIN resource_type t ON t.type_id = r.type_id
WHERE b.status = 'PENDING'
  AND t.requires_approval = TRUE;

-- ---------------------------------------------------------------------
-- 3. v_resource_utilization : booked hours per resource
--    (APPROVED and COMPLETED bookings only)
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_resource_utilization;
CREATE VIEW v_resource_utilization AS
SELECT
    r.resource_id,
    r.resource_code,
    r.resource_name,
    t.type_name,
    COUNT(bi.booking_item_id) AS total_bookings,
    COALESCE(ROUND(SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)) / 60, 1), 0)
        AS booked_hours
FROM resource r
JOIN resource_type t ON t.type_id = r.type_id
LEFT JOIN booking_item bi ON bi.resource_id = r.resource_id
LEFT JOIN booking b ON b.booking_id = bi.booking_id
                   AND b.status IN ('APPROVED', 'COMPLETED')
GROUP BY r.resource_id, r.resource_code, r.resource_name, t.type_name;

-- ---------------------------------------------------------------------
-- 4. v_current_availability : resources that are free right now
--    (active, not under maintenance at NOW(), and not booked at NOW())
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_current_availability;
CREATE VIEW v_current_availability AS
SELECT
    r.resource_id,
    r.resource_code,
    r.resource_name,
    l.building,
    l.room_code,
    r.capacity
FROM resource r
JOIN location l ON l.location_id = r.location_id
WHERE r.is_active = TRUE
  AND NOT EXISTS (
        SELECT 1 FROM maintenance m
        WHERE m.resource_id = r.resource_id
          AND m.status <> 'COMPLETED'
          AND NOW() BETWEEN m.start_time AND m.end_time)
  AND NOT EXISTS (
        SELECT 1 FROM booking_item bi
        JOIN booking b ON b.booking_id = bi.booking_id
        WHERE bi.resource_id = r.resource_id
          AND b.status = 'APPROVED'
          AND NOW() BETWEEN b.start_time AND b.end_time);

-- ---------------------------------------------------------------------
-- 5. v_department_usage : bookings per department and status
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS v_department_usage;
CREATE VIEW v_department_usage AS
SELECT
    d.dept_id,
    d.dept_name,
    b.status,
    COUNT(b.booking_id) AS total_bookings
FROM department d
JOIN app_user u ON u.dept_id = d.dept_id
JOIN booking b  ON b.user_id = u.user_id
GROUP BY d.dept_id, d.dept_name, b.status;

-- ---------------------------------------------------------------------
-- Verification: each view should return rows
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS booking_details_rows   FROM v_booking_details;
SELECT COUNT(*) AS pending_approval_rows  FROM v_pending_approvals;
SELECT COUNT(*) AS utilization_rows       FROM v_resource_utilization;
SELECT COUNT(*) AS available_now_rows     FROM v_current_availability;
SELECT COUNT(*) AS department_usage_rows  FROM v_department_usage;
