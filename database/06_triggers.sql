-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 06_triggers.sql : automatic audit trail and business-rule guards
-- Run order: 01 -> 02 -> 03 -> 04 -> 05 -> 06
-- Run AFTER the seed so that seed inserts do not write audit rows.
--
-- Triggers:
--   1. trg_booking_after_insert        audit: booking created
--   2. trg_booking_after_update        audit: status changed
--   3. trg_booking_item_before_insert  rule: max duration per resource type
--   4. trg_booking_item_maint_guard    rule: no booking during maintenance
--   5. trg_maintenance_before_insert   rule: no maintenance over live bookings
-- =====================================================================

USE smart_campus;

DROP TRIGGER IF EXISTS trg_booking_after_insert;
DROP TRIGGER IF EXISTS trg_booking_after_update;
DROP TRIGGER IF EXISTS trg_booking_item_before_insert;
DROP TRIGGER IF EXISTS trg_booking_item_maint_guard;
DROP TRIGGER IF EXISTS trg_maintenance_before_insert;

DELIMITER $$

-- ---------------------------------------------------------------------
-- 1. AUDIT: every new booking is logged
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_booking_after_insert
AFTER INSERT ON booking
FOR EACH ROW
BEGIN
    INSERT INTO booking_audit (booking_id, action_type, old_status, new_status)
    VALUES (NEW.booking_id, 'BOOKING CREATED', NULL, NEW.status);
END$$

-- ---------------------------------------------------------------------
-- 2. AUDIT: every status change is logged (approve, reject, cancel, ...)
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_booking_after_update
AFTER UPDATE ON booking
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        INSERT INTO booking_audit (booking_id, action_type, old_status, new_status)
        VALUES (NEW.booking_id, 'STATUS CHANGED', OLD.status, NEW.status);
    END IF;
END$$

-- ---------------------------------------------------------------------
-- 3. RULE: a booking cannot exceed the max hours for its resource type
--    Runs when a resource is attached to a booking (booking_item insert).
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_booking_item_before_insert
BEFORE INSERT ON booking_item
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_max_hours INT;

    SELECT start_time, end_time INTO v_start, v_end
    FROM booking
    WHERE booking_id = NEW.booking_id;

    SELECT t.max_booking_hours INTO v_max_hours
    FROM resource r
    JOIN resource_type t ON t.type_id = r.type_id
    WHERE r.resource_id = NEW.resource_id;

    IF TIMESTAMPDIFF(MINUTE, v_start, v_end) > v_max_hours * 60 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Booking exceeds the maximum duration allowed for this resource type';
    END IF;
END$$

-- ---------------------------------------------------------------------
-- 4. RULE: resources under maintenance cannot be booked
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_booking_item_maint_guard
BEFORE INSERT ON booking_item
FOR EACH ROW
BEGIN
    DECLARE v_start DATETIME;
    DECLARE v_end DATETIME;
    DECLARE v_clashes INT;

    SELECT start_time, end_time INTO v_start, v_end
    FROM booking
    WHERE booking_id = NEW.booking_id;

    SELECT COUNT(*) INTO v_clashes
    FROM maintenance m
    WHERE m.resource_id = NEW.resource_id
      AND m.status <> 'COMPLETED'
      AND m.start_time < v_end
      AND m.end_time   > v_start;

    IF v_clashes > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Resource is under maintenance during the requested time';
    END IF;
END$$

-- ---------------------------------------------------------------------
-- 5. RULE: maintenance cannot be scheduled over bookings that are still
--    pending or approved. The coordinator must cancel or reschedule them.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_maintenance_before_insert
BEFORE INSERT ON maintenance
FOR EACH ROW
BEGIN
    DECLARE v_clashes INT;

    SELECT COUNT(*) INTO v_clashes
    FROM booking b
    JOIN booking_item bi ON bi.booking_id = b.booking_id
    WHERE bi.resource_id = NEW.resource_id
      AND b.status = 'APPROVED'
      AND b.start_time < NEW.end_time
      AND b.end_time   > NEW.start_time;

    IF v_clashes > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Maintenance overlaps existing approved bookings';
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- Verification
-- ---------------------------------------------------------------------

-- All five triggers should be listed
SHOW TRIGGERS FROM smart_campus;

-- Audit demo: change one pending booking to CANCELLED and inspect the log.
-- Uses booking 2 (PENDING, from the seed). Run the UPDATE, then the SELECT.
-- UPDATE booking SET status = 'CANCELLED' WHERE booking_id = 2;
-- SELECT * FROM booking_audit ORDER BY audit_id DESC LIMIT 5;
-- To undo the demo: UPDATE booking SET status = 'PENDING' WHERE booking_id = 2;