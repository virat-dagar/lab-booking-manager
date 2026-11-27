fk_booking_user-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 04b_app_views.sql : views needed by the web application
-- Run order: 01 -> 02 -> 01b -> 03 -> 04 -> 04b -> ... -> 12
--
-- Why these views exist:
--   * The student account can read views but not the booking tables.
--   * "My bookings" needs user_id, so v_booking_details gains that column.
--   * The resource schedule shows WHEN a resource is taken, not WHO took
--     it, so v_resource_schedule leaves out names and user IDs.
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- v_booking_details, now with user_id (used for "my bookings")
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_booking_details AS
SELECT
    b.booking_id,
    b.user_id,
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
GROUP BY b.booking_id, b.user_id, u.full_name, u.email, d.dept_name,
         b.purpose, b.start_time, b.end_time, b.expected_users, b.status;

-- ---------------------------------------------------------------------
-- v_resource_schedule: busy time slots per resource, no personal data
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_resource_schedule AS
SELECT
    bi.resource_id,
    b.start_time,
    b.end_time,
    b.status
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE b.status IN ('PENDING', 'APPROVED');

-- ---------------------------------------------------------------------
-- Grants for the student account (the coordinator account already has
-- SELECT on everything)
-- ---------------------------------------------------------------------
GRANT SELECT ON smart_campus.v_booking_details   TO 'campus_student'@'localhost';
GRANT SELECT ON smart_campus.v_resource_schedule TO 'campus_student'@'localhost';
FLUSH PRIVILEGES;

-- ---------------------------------------------------------------------
-- Verification
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS booking_details_rows   FROM v_booking_details;   -- expect 234 (+ any new bookings)
SELECT COUNT(*) AS schedule_rows          FROM v_resource_schedule;
SHOW GRANTS FOR 'campus_student'@'localhost';