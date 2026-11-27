-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 01_schema.sql : Version 1 relational schema (3NF)
-- DBMS: MySQL 8.0+   Engine: InnoDB
-- WARNING: drops and recreates the smart_campus database.
-- =====================================================================

DROP DATABASE IF EXISTS smart_campus;
CREATE DATABASE smart_campus CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE smart_campus;

-- ---------------------------------------------------------------------
-- 1. DEPARTMENT : academic / administrative units
-- ---------------------------------------------------------------------
CREATE TABLE department (
    dept_id    INT AUTO_INCREMENT PRIMARY KEY,
    dept_code  VARCHAR(10)  NOT NULL UNIQUE,
    dept_name  VARCHAR(120) NOT NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. APP_USER : students, faculty, coordinators, admins
--    (named app_user because USER is a reserved word in MySQL)
-- ---------------------------------------------------------------------
CREATE TABLE app_user (
    user_id     INT AUTO_INCREMENT PRIMARY KEY,
    dept_id     INT          NOT NULL,
    full_name   VARCHAR(120) NOT NULL,
    email       VARCHAR(150) NOT NULL UNIQUE,
    phone       VARCHAR(15),
    role        ENUM('STUDENT','FACULTY','COORDINATOR','ADMIN') NOT NULL,
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_user_dept FOREIGN KEY (dept_id)
        REFERENCES department (dept_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. LOCATION : physical rooms / halls
--    Room capacity is a property of the bookable resource, not the room.
-- ---------------------------------------------------------------------
CREATE TABLE location (
    location_id  INT AUTO_INCREMENT PRIMARY KEY,
    building     VARCHAR(50) NOT NULL,
    floor_no     INT         NOT NULL,
    room_code    VARCHAR(20) NOT NULL,
    CONSTRAINT uq_location_room UNIQUE (building, room_code),
    CONSTRAINT chk_location_floor CHECK (floor_no >= 0)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. RESOURCE_TYPE : category of bookable resource
--    Rules that depend on the category live here, not on each resource.
-- ---------------------------------------------------------------------
CREATE TABLE resource_type (
    type_id            INT AUTO_INCREMENT PRIMARY KEY,
    type_name          VARCHAR(60)  NOT NULL UNIQUE,
    description        VARCHAR(255),
    requires_approval  BOOLEAN      NOT NULL DEFAULT TRUE,
    max_booking_hours  INT          NOT NULL DEFAULT 4,
    CONSTRAINT chk_type_max_hours CHECK (max_booking_hours > 0)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. RESOURCE : labs, halls, projectors, printers, kits
-- ---------------------------------------------------------------------
CREATE TABLE resource (
    resource_id     INT AUTO_INCREMENT PRIMARY KEY,
    resource_code   VARCHAR(20)  NOT NULL UNIQUE,
    resource_name   VARCHAR(120) NOT NULL,
    type_id         INT          NOT NULL,
    location_id     INT          NOT NULL,
    coordinator_id  INT          NOT NULL,
    capacity        INT          NOT NULL DEFAULT 1,
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_resource_type     FOREIGN KEY (type_id)
        REFERENCES resource_type (type_id),
    CONSTRAINT fk_resource_location FOREIGN KEY (location_id)
        REFERENCES location (location_id),
    CONSTRAINT fk_resource_coord    FOREIGN KEY (coordinator_id)
        REFERENCES app_user (user_id),
    CONSTRAINT chk_resource_capacity CHECK (capacity >= 0)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. BOOKING : a request for a time slot, made by one user
-- ---------------------------------------------------------------------
CREATE TABLE booking (
    booking_id     INT AUTO_INCREMENT PRIMARY KEY,
    user_id        INT          NOT NULL,
    purpose        VARCHAR(255) NOT NULL,
    start_time     DATETIME     NOT NULL,
    end_time       DATETIME     NOT NULL,
    expected_users INT          NOT NULL DEFAULT 1,
    status         ENUM('PENDING','APPROVED','REJECTED','CANCELLED','COMPLETED')
                   NOT NULL DEFAULT 'PENDING',
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_booking_user FOREIGN KEY (user_id)
        REFERENCES app_user (user_id),
    CONSTRAINT chk_booking_time  CHECK (end_time > start_time),
    CONSTRAINT chk_booking_users CHECK (expected_users > 0)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. BOOKING_ITEM : resources requested inside a booking (M:N bridge)
--    Times belong to the booking, so they are not repeated here.
-- ---------------------------------------------------------------------
CREATE TABLE booking_item (
    booking_item_id INT AUTO_INCREMENT PRIMARY KEY,
    booking_id      INT NOT NULL,
    resource_id     INT NOT NULL,
    CONSTRAINT fk_item_booking  FOREIGN KEY (booking_id)
        REFERENCES booking (booking_id) ON DELETE CASCADE,
    CONSTRAINT fk_item_resource FOREIGN KEY (resource_id)
        REFERENCES resource (resource_id),
    CONSTRAINT uq_item_once UNIQUE (booking_id, resource_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8. APPROVAL : one decision per booking (1:1 with booking)
-- ---------------------------------------------------------------------
CREATE TABLE approval (
    approval_id  INT AUTO_INCREMENT PRIMARY KEY,
    booking_id   INT          NOT NULL UNIQUE,
    approver_id  INT          NOT NULL,
    decision     ENUM('APPROVED','REJECTED') NOT NULL,
    remarks      VARCHAR(255),
    decided_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_approval_booking  FOREIGN KEY (booking_id)
        REFERENCES booking (booking_id),
    CONSTRAINT fk_approval_approver FOREIGN KEY (approver_id)
        REFERENCES app_user (user_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 9. CANCELLATION : cancellation details (1:1 with booking)
-- ---------------------------------------------------------------------
CREATE TABLE cancellation (
    cancellation_id  INT AUTO_INCREMENT PRIMARY KEY,
    booking_id       INT          NOT NULL UNIQUE,
    cancelled_by     INT          NOT NULL,
    reason           VARCHAR(255),
    cancelled_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_cancel_booking FOREIGN KEY (booking_id)
        REFERENCES booking (booking_id),
    CONSTRAINT fk_cancel_user    FOREIGN KEY (cancelled_by)
        REFERENCES app_user (user_id)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 10. MAINTENANCE : downtime windows for a resource
--     A trigger (file 06) will block bookings that overlap these windows.
-- ---------------------------------------------------------------------
CREATE TABLE maintenance (
    maintenance_id     INT AUTO_INCREMENT PRIMARY KEY,
    resource_id        INT           NOT NULL,
    reported_by        INT           NOT NULL,
    issue_description  VARCHAR(255)  NOT NULL,
    start_time         DATETIME      NOT NULL,
    end_time           DATETIME      NOT NULL,
    status             ENUM('SCHEDULED','IN_PROGRESS','COMPLETED')
                       NOT NULL DEFAULT 'SCHEDULED',
    cost               DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    CONSTRAINT fk_maint_resource FOREIGN KEY (resource_id)
        REFERENCES resource (resource_id),
    CONSTRAINT fk_maint_user     FOREIGN KEY (reported_by)
        REFERENCES app_user (user_id),
    CONSTRAINT chk_maint_time CHECK (end_time > start_time),
    CONSTRAINT chk_maint_cost CHECK (cost >= 0)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 11. USAGE_LOG : actual check-in / check-out per booked resource
-- ---------------------------------------------------------------------
CREATE TABLE usage_log (
    usage_id         INT AUTO_INCREMENT PRIMARY KEY,
    booking_item_id  INT         NOT NULL UNIQUE,
    checkin_time     DATETIME    NOT NULL,
    checkout_time    DATETIME,
    condition_notes  VARCHAR(255),
    CONSTRAINT fk_usage_item FOREIGN KEY (booking_item_id)
        REFERENCES booking_item (booking_item_id),
    CONSTRAINT chk_usage_time CHECK (checkout_time IS NULL
                                     OR checkout_time > checkin_time)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 12. BOOKING_AUDIT : written automatically by triggers (file 06)
-- ---------------------------------------------------------------------
CREATE TABLE booking_audit (
    audit_id     INT AUTO_INCREMENT PRIMARY KEY,
    booking_id   INT          NOT NULL,
    action_type  VARCHAR(30)  NOT NULL,
    old_status   VARCHAR(20),
    new_status   VARCHAR(20),
    action_time  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Verification: should list 12 base tables
-- ---------------------------------------------------------------------
SHOW FULL TABLES WHERE Table_type = 'BASE TABLE';
