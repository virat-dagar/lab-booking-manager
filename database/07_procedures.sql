-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 07_procedures.sql : transactional booking workflow
-- Run order: 01 -> 02 -> 03 -> 04 -> 05 -> 06 -> 07
--
-- Procedures:
--   sp_request_booking   lock resource, check rules and overlap, insert
--   sp_decide_booking    approve or reject a pending booking
--   sp_cancel_booking    cancel a pending or approved booking
--
-- Every procedure is one transaction: either all of its changes are
-- saved, or none are. Errors roll back and are passed to the caller.
-- =====================================================================

USE smart_campus;

DROP PROCEDURE IF EXISTS sp_request_booking;
DROP PROCEDURE IF EXISTS sp_decide_booking;
DROP PROCEDURE IF EXISTS sp_cancel_booking;

DELIMITER $$

-- ---------------------------------------------------------------------
-- sp_request_booking
--   The row lock on the resource (FOR UPDATE) makes concurrent requests
--   for the same resource wait in turn, so two users cannot both see a
--   slot as free and both book it.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_request_booking (
    IN  p_user_id      INT,
    IN  p_resource_id  INT,
    IN  p_purpose      VARCHAR(255),
    IN  p_start        DATETIME,
    IN  p_end          DATETIME,
    IN  p_expected     INT,
    OUT p_booking_id   INT
)
BEGIN
    DECLARE v_exists     INT DEFAULT 0;
    DECLARE v_active     BOOLEAN;
    DECLARE v_capacity   INT;
    DECLARE v_max_hours  INT;
    DECLARE v_requires   BOOLEAN;
    DECLARE v_conflicts  INT;
    DECLARE v_status     VARCHAR(20);

    -- Any error: undo everything in this transaction, then re-raise it
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_end <= p_start THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'End time must be after start time';
    END IF;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_exists FROM resource WHERE resource_id = p_resource_id;
    IF v_exists = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Resource does not exist';
    END IF;

    -- Lock the resource row. Other requests for this resource wait here.
    SELECT r.is_active, r.capacity, t.max_booking_hours, t.requires_approval
      INTO v_active, v_capacity, v_max_hours, v_requires
    FROM resource r
    JOIN resource_type t ON t.type_id = r.type_id
    WHERE r.resource_id = p_resource_id
    FOR UPDATE;

    IF v_active = FALSE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Resource is not active';
    END IF;

    IF p_expected > v_capacity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Expected users exceed resource capacity';
    END IF;

    IF TIMESTAMPDIFF(MINUTE, p_start, p_end) > v_max_hours * 60 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking exceeds the maximum duration for this resource type';
    END IF;

    -- Overlap rule: existing < new_end AND existing_end > new_start
    -- Back-to-back bookings (one ends when the next starts) are allowed.
    SELECT COUNT(*) INTO v_conflicts
    FROM booking b
    JOIN booking_item bi ON bi.booking_id = b.booking_id
    WHERE bi.resource_id = p_resource_id
      AND b.status = 'APPROVED'
      AND b.start_time < p_end
      AND b.end_time   > p_start
    -- Locking read: sees the latest committed bookings, even those that were
    -- committed while this session was waiting for the resource lock above
    FOR UPDATE;

    IF v_conflicts > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Requested slot overlaps an existing booking';
    END IF;

    -- Resources that need approval start as PENDING; the rest are APPROVED
    SET v_status = IF(v_requires, 'PENDING', 'APPROVED');

    INSERT INTO booking (user_id, purpose, start_time, end_time, expected_users, status)
    VALUES (p_user_id, p_purpose, p_start, p_end, p_expected, v_status);

    SET p_booking_id = LAST_INSERT_ID();

    INSERT INTO booking_item (booking_id, resource_id)
    VALUES (p_booking_id, p_resource_id);

    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- sp_decide_booking
--   Only a PENDING booking can be decided. Before approving, the
--   procedure re-checks for overlaps with APPROVED bookings, in case the
--   slot was taken after the request was made.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_decide_booking (
    IN p_booking_id  INT,
    IN p_approver_id INT,
    IN p_decision    VARCHAR(10),   -- 'APPROVED' or 'REJECTED'
    IN p_remarks     VARCHAR(255)
)
BEGIN
    DECLARE v_status    VARCHAR(20);
    DECLARE v_start     DATETIME;
    DECLARE v_end       DATETIME;
    DECLARE v_role      VARCHAR(20);
    DECLARE v_conflicts INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_decision NOT IN ('APPROVED', 'REJECTED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Decision must be APPROVED or REJECTED';
    END IF;

    START TRANSACTION;

    SELECT status, start_time, end_time
      INTO v_status, v_start, v_end
    FROM booking
    WHERE booking_id = p_booking_id
    FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking does not exist';
    END IF;

    SELECT role INTO v_role FROM app_user WHERE user_id = p_approver_id;
    IF v_role NOT IN ('COORDINATOR', 'ADMIN') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only coordinators or admins can decide bookings';
    END IF;

    IF v_status <> 'PENDING' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only pending bookings can be decided';
    END IF;

    IF p_decision = 'APPROVED' THEN
        -- Lock every resource in this booking, in a fixed (ascending) order
        -- so two procedures can never wait on each other in opposite order.
        SELECT r.resource_id
        FROM resource r
        JOIN booking_item bi ON bi.resource_id = r.resource_id
        WHERE bi.booking_id = p_booking_id
        ORDER BY r.resource_id
        FOR UPDATE;

        SELECT COUNT(*) INTO v_conflicts
        FROM booking_item mine
        JOIN booking_item theirs ON theirs.resource_id = mine.resource_id
        JOIN booking b           ON b.booking_id = theirs.booking_id
        WHERE mine.booking_id = p_booking_id
          AND b.booking_id <> p_booking_id
          AND b.status = 'APPROVED'
          AND b.start_time < v_end
          AND b.end_time   > v_start
        FOR UPDATE;   -- locking read: see the latest committed approvals

        IF v_conflicts > 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Cannot approve: the slot now overlaps an approved booking';
        END IF;

        -- Maintenance may have been scheduled after this request was made
        SELECT COUNT(*) INTO v_conflicts
        FROM booking_item bi
        JOIN maintenance m ON m.resource_id = bi.resource_id
        WHERE bi.booking_id = p_booking_id
          AND m.status <> 'COMPLETED'
          AND m.start_time < v_end
          AND m.end_time   > v_start;

        IF v_conflicts > 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Cannot approve: the resource is under maintenance during this slot';
        END IF;
    END IF;

    INSERT INTO approval (booking_id, approver_id, decision, remarks)
    VALUES (p_booking_id, p_approver_id, p_decision, p_remarks);

    UPDATE booking SET status = p_decision WHERE booking_id = p_booking_id;

    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- sp_cancel_booking
--   The booking owner, or a coordinator or admin, can cancel a PENDING
--   or APPROVED booking. The status change and cancellation record are
--   saved together.
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_cancel_booking (
    IN p_booking_id INT,
    IN p_user_id    INT,
    IN p_reason     VARCHAR(255)
)
BEGIN
    DECLARE v_status  VARCHAR(20);
    DECLARE v_owner   INT;
    DECLARE v_role    VARCHAR(20);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT status, user_id INTO v_status, v_owner
    FROM booking
    WHERE booking_id = p_booking_id
    FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking does not exist';
    END IF;

    SELECT role INTO v_role FROM app_user WHERE user_id = p_user_id;

    IF p_user_id <> v_owner AND v_role NOT IN ('COORDINATOR', 'ADMIN') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only the booking owner or staff can cancel this booking';
    END IF;

    IF v_status NOT IN ('PENDING', 'APPROVED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only pending or approved bookings can be cancelled';
    END IF;

    UPDATE booking SET status = 'CANCELLED' WHERE booking_id = p_booking_id;

    INSERT INTO cancellation (booking_id, cancelled_by, reason)
    VALUES (p_booking_id, p_user_id, p_reason);

    COMMIT;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- Verification: the three procedures should be listed
-- ---------------------------------------------------------------------
SHOW PROCEDURE STATUS WHERE Db = 'smart_campus';