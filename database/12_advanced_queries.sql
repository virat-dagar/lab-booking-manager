-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 12_advanced_queries.sql : complex SQL for analysis and availability
-- Run order: 01 -> ... -> 10 -> 12   (run 09 cleanup first)
--
-- Requires MySQL 8.0.31 or later for INTERSECT and EXCEPT.
-- Check your version with:  SELECT VERSION();
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- Q1: Find resources available in a requested interval
--     Correlated NOT EXISTS checks both bookings and maintenance.
--     Request: LAB-305-style check on 3 Dec 2026, 09:00-11:00
-- ---------------------------------------------------------------------
SELECT r.resource_code, r.resource_name, r.capacity
FROM resource r
WHERE r.is_active = TRUE
  AND NOT EXISTS (
        SELECT 1
        FROM booking_item bi
        JOIN booking b ON b.booking_id = bi.booking_id
        WHERE bi.resource_id = r.resource_id
          AND b.status IN ('PENDING', 'APPROVED')
          AND b.start_time < '2026-12-03 11:00:00'
          AND b.end_time   > '2026-12-03 09:00:00')
  AND NOT EXISTS (
        SELECT 1
        FROM maintenance m
        WHERE m.resource_id = r.resource_id
          AND m.status <> 'COMPLETED'
          AND m.start_time < '2026-12-03 11:00:00'
          AND m.end_time   > '2026-12-03 09:00:00')
ORDER BY r.resource_code;

-- ---------------------------------------------------------------------
-- Q2: Monthly utilization per resource using a CTE
--     Step 1 (CTE): booked hours per resource per month.
--     Step 2: divide by available hours in that month (10 hours a day).
-- ---------------------------------------------------------------------
WITH monthly_hours AS (
    SELECT
        bi.resource_id,
        DATE_FORMAT(b.start_time, '%Y-%m') AS booking_month,
        SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)) / 60 AS booked_hours
    FROM booking b
    JOIN booking_item bi ON bi.booking_id = b.booking_id
    WHERE b.status IN ('APPROVED', 'COMPLETED')
    GROUP BY bi.resource_id, booking_month
)
SELECT
    r.resource_code,
    mh.booking_month,
    ROUND(mh.booked_hours, 1) AS booked_hours,
    ROUND(mh.booked_hours
          / (DAY(LAST_DAY(STR_TO_DATE(CONCAT(mh.booking_month, '-01'), '%Y-%m-%d'))) * 10)
          * 100, 2) AS utilization_pct
FROM monthly_hours mh
JOIN resource r ON r.resource_id = mh.resource_id
ORDER BY r.resource_code, mh.booking_month;

-- ---------------------------------------------------------------------
-- Q3: Rank resources by booked hours with RANK and DENSE_RANK
--     Difference: RANK leaves gaps after ties, DENSE_RANK does not.
-- ---------------------------------------------------------------------
SELECT
    resource_code,
    booked_hours,
    RANK()       OVER (ORDER BY booked_hours DESC) AS rank_position,
    DENSE_RANK() OVER (ORDER BY booked_hours DESC) AS dense_rank_position
FROM v_resource_utilization
ORDER BY booked_hours DESC, resource_code;

-- ---------------------------------------------------------------------
-- Q4: Departments above the institutional average (subquery in HAVING)
--     The inner query counts bookings per department, including zero
--     (LEFT JOIN), and the outer average is taken over those counts.
-- ---------------------------------------------------------------------
SELECT d.dept_name, COUNT(b.booking_id) AS total_bookings
FROM department d
JOIN app_user u ON u.dept_id = d.dept_id
JOIN booking  b ON b.user_id = u.user_id
GROUP BY d.dept_id, d.dept_name
HAVING COUNT(b.booking_id) > (
    SELECT AVG(dept_total) FROM (
        SELECT COUNT(b2.booking_id) AS dept_total
        FROM department d2
        LEFT JOIN app_user u2 ON u2.dept_id = d2.dept_id
        LEFT JOIN booking  b2 ON b2.user_id = u2.user_id
        GROUP BY d2.dept_id
    ) AS dept_counts
)
ORDER BY total_bookings DESC;

-- ---------------------------------------------------------------------
-- Q5: Correlated subquery: users with at least one cancelled booking
--     The inner query runs once for each user row.
-- ---------------------------------------------------------------------
SELECT
    u.user_id,
    u.full_name,
    (SELECT COUNT(*) FROM booking b
      WHERE b.user_id = u.user_id AND b.status = 'CANCELLED') AS cancelled_bookings
FROM app_user u
WHERE (SELECT COUNT(*) FROM booking b
        WHERE b.user_id = u.user_id AND b.status = 'CANCELLED') >= 1
ORDER BY cancelled_bookings DESC, u.full_name;

-- ---------------------------------------------------------------------
-- Q6: Window function: each user's booking count compared with the
--     average across all users. AVG(...) OVER () uses the full result
--     set without collapsing the rows.
-- ---------------------------------------------------------------------
SELECT
    x.user_id,
    x.full_name,
    x.total_bookings,
    ROUND(AVG(x.total_bookings) OVER (), 2) AS average_bookings,
    ROUND(x.total_bookings - AVG(x.total_bookings) OVER (), 2) AS difference_from_average
FROM (
    SELECT u.user_id, u.full_name, COUNT(b.booking_id) AS total_bookings
    FROM app_user u
    LEFT JOIN booking b ON b.user_id = u.user_id
    GROUP BY u.user_id, u.full_name
) AS x
ORDER BY difference_from_average DESC, x.full_name;

-- ---------------------------------------------------------------------
-- Q7: Set operations on resource IDs
--     A: resources that were requested but never approved (EXCEPT)
--     B: resources that have an approved booking AND a pending request (INTERSECT)
-- ---------------------------------------------------------------------

-- Q7a: requested (any status) EXCEPT approved
SELECT r.resource_code, r.resource_name
FROM resource r
JOIN (
    SELECT bi.resource_id
    FROM booking_item bi
    JOIN booking b ON b.booking_id = bi.booking_id
    EXCEPT
    SELECT bi.resource_id
    FROM booking_item bi
    JOIN booking b ON b.booking_id = bi.booking_id
    WHERE b.status IN ('APPROVED', 'COMPLETED')
) AS never_approved ON never_approved.resource_id = r.resource_id
ORDER BY r.resource_code;

-- Q7b: approved AND pending at the same time (INTERSECT)
SELECT r.resource_code, r.resource_name
FROM resource r
JOIN (
    SELECT bi.resource_id
    FROM booking_item bi
    JOIN booking b ON b.booking_id = bi.booking_id
    WHERE b.status IN ('APPROVED', 'COMPLETED')
    INTERSECT
    SELECT bi.resource_id
    FROM booking_item bi
    JOIN booking b ON b.booking_id = bi.booking_id
    WHERE b.status = 'PENDING'
) AS both_states ON both_states.resource_id = r.resource_id
ORDER BY r.resource_code;

-- ---------------------------------------------------------------------
-- Q8: LAG window function: gap between consecutive bookings on LAB-305
--     Shows how much idle time separates each booking from the previous one.
--     Negative gaps would reveal overlaps; a gap of 0 means back-to-back.
-- ---------------------------------------------------------------------
SELECT
    b.booking_id,
    b.start_time,
    b.end_time,
    LAG(b.end_time) OVER w AS previous_end,
    TIMESTAMPDIFF(MINUTE, LAG(b.end_time) OVER w, b.start_time) AS gap_minutes
FROM booking b
JOIN booking_item bi ON bi.booking_id = b.booking_id
WHERE bi.resource_id = 1
  AND b.status IN ('APPROVED', 'COMPLETED')
WINDOW w AS (ORDER BY b.start_time)
ORDER BY b.start_time;

-- ---------------------------------------------------------------------
-- Q9: Reserved but never checked in
--     Approved bookings whose time has passed, with no usage_log row.
--     Expected: booking 1 (23 Nov 2026, LAB-305), because it has no check-in record.
-- ---------------------------------------------------------------------
SELECT
    b.booking_id,
    u.full_name,
    r.resource_code,
    b.start_time,
    b.status
FROM booking b
JOIN app_user u      ON u.user_id = b.user_id
JOIN booking_item bi ON bi.booking_id = b.booking_id
JOIN resource r      ON r.resource_id = bi.resource_id
LEFT JOIN usage_log ul ON ul.booking_item_id = bi.booking_item_id
WHERE b.status IN ('APPROVED', 'COMPLETED')
  AND b.end_time < NOW()
  AND ul.usage_id IS NULL
ORDER BY b.start_time;

-- ---------------------------------------------------------------------
-- Q10: Users ranked within their own department by booking count
--      ROW_NUMBER restarts for each department (PARTITION BY).
-- ---------------------------------------------------------------------
SELECT
    d.dept_name,
    u.full_name,
    COUNT(b.booking_id) AS total_bookings,
    ROW_NUMBER() OVER (PARTITION BY d.dept_id ORDER BY COUNT(b.booking_id) DESC, u.full_name)
        AS rank_in_department
FROM department d
JOIN app_user u ON u.dept_id = d.dept_id
LEFT JOIN booking b ON b.user_id = u.user_id
GROUP BY d.dept_id, d.dept_name, u.user_id, u.full_name
ORDER BY d.dept_name, rank_in_department;
