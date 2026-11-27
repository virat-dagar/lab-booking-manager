-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 08_functions.sql : stored function for utilization reporting
-- Run order: 01 -> 02 -> ... -> 07 -> 08
-- =====================================================================

USE smart_campus;

DROP FUNCTION IF EXISTS fn_resource_utilization;

DELIMITER $$

-- ---------------------------------------------------------------------
-- fn_resource_utilization
--   Returns the percentage of available operating time that a resource
--   is booked between p_from and p_to (both dates inclusive).
--
--   Assumptions:
--     * Operating day = 10 hours (600 minutes).
--     * Only APPROVED and COMPLETED bookings count as usage.
--     * Each booking is clipped to the date range, so a booking that starts
--       before p_from or ends after p_to only counts for the days inside it.
-- ---------------------------------------------------------------------
CREATE FUNCTION fn_resource_utilization (
    p_resource_id INT,
    p_from        DATE,
    p_to          DATE
)
RETURNS DECIMAL(5,2)
READS SQL DATA
BEGIN
    DECLARE v_from       DATETIME;
    DECLARE v_to         DATETIME;
    DECLARE v_days       INT;
    DECLARE v_available  INT;
    DECLARE v_booked     DECIMAL(12,2) DEFAULT 0;

    IF p_to < p_from THEN
        RETURN 0.00;
    END IF;

    SET v_from      = TIMESTAMP(p_from);
    SET v_to        = TIMESTAMP(p_to) + INTERVAL 1 DAY;   -- inclusive end date
    SET v_days      = DATEDIFF(p_to, p_from) + 1;
    SET v_available = v_days * 10 * 60;                    -- minutes

    SELECT COALESCE(SUM(
               TIMESTAMPDIFF(MINUTE,
                             GREATEST(b.start_time, v_from),
                             LEAST(b.end_time, v_to))), 0)
      INTO v_booked
    FROM booking b
    JOIN booking_item bi ON bi.booking_id = b.booking_id
    WHERE bi.resource_id = p_resource_id
      AND b.status IN ('APPROVED', 'COMPLETED')
      AND b.start_time < v_to
      AND b.end_time   > v_from;

    RETURN ROUND(v_booked / v_available * 100, 2);
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- Tests
-- ---------------------------------------------------------------------

-- T1: hand-checkable case.
--   LAB-305 on 23 Nov 2026 has booking 1 (10:00-12:00, APPROVED) = 120 min.
--   Booking 2 is PENDING and booking 3 is REJECTED, so neither counts.
--   Expected: 120 / 600 = 20.00
SELECT fn_resource_utilization(1, '2026-11-23', '2026-11-23') AS expected_20_00;

-- T2: a range with no bookings returns 0.00
SELECT fn_resource_utilization(1, '2026-09-01', '2026-09-01') AS expected_0_00;

-- T3: reversed dates return 0.00
SELECT fn_resource_utilization(1, '2026-11-30', '2026-11-01') AS expected_0_00;

-- Report: utilization of every resource for September to November 2026
SELECT
    r.resource_code,
    r.resource_name,
    fn_resource_utilization(r.resource_id, '2026-09-01', '2026-11-30') AS utilization_pct
FROM resource r
ORDER BY utilization_pct DESC;
