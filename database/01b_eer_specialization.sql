-- =====================================================================
-- Smart Campus Resource & Lab Booking System
-- 01b_eer_specialization.sql : EER specialization of app_user
--
-- Model: app_user is the supertype. STUDENT, FACULTY, COORDINATOR and
-- ADMIN_STAFF are subtypes. The constraint is DISJOINT (a user is in at
-- most one subtype) and TOTAL (every user is in exactly one subtype).
--
-- Run order: 01 -> 02 -> 01b -> 03 -> ... -> 12
--   This file needs the users from 02_seed.sql, so it runs after 02.
--   On the current database, run it once; it does not drop anything.
-- =====================================================================

USE smart_campus;

-- ---------------------------------------------------------------------
-- 1. SUBTYPE TABLES (each row shares its primary key with app_user)
-- ---------------------------------------------------------------------
CREATE TABLE student (
    user_id        INT PRIMARY KEY,
    roll_no        VARCHAR(20) NOT NULL UNIQUE,
    year_of_study  TINYINT     NOT NULL,
    CONSTRAINT fk_student_user FOREIGN KEY (user_id)
        REFERENCES app_user (user_id) ON DELETE CASCADE,
    CONSTRAINT chk_student_year CHECK (year_of_study BETWEEN 1 AND 4)
) ENGINE=InnoDB;

CREATE TABLE faculty (
    user_id      INT PRIMARY KEY,
    employee_id  VARCHAR(20) NOT NULL UNIQUE,
    designation  VARCHAR(60) NOT NULL,
    CONSTRAINT fk_faculty_user FOREIGN KEY (user_id)
        REFERENCES app_user (user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE coordinator (
    user_id      INT PRIMARY KEY,
    employee_id  VARCHAR(20) NOT NULL UNIQUE,
    lab_scope    VARCHAR(120) NOT NULL,
    CONSTRAINT fk_coordinator_user FOREIGN KEY (user_id)
        REFERENCES app_user (user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE admin_staff (
    user_id      INT PRIMARY KEY,
    employee_id  VARCHAR(20) NOT NULL UNIQUE,
    access_level ENUM('STANDARD', 'SUPER') NOT NULL,
    CONSTRAINT fk_admin_user FOREIGN KEY (user_id)
        REFERENCES app_user (user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. ROLE CONSISTENCY
--    A subtype row is only allowed when app_user.role matches it.
--    Without this, a user could have role 'STUDENT' but a faculty row.
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_student_role_check;
DROP TRIGGER IF EXISTS trg_faculty_role_check;
DROP TRIGGER IF EXISTS trg_coordinator_role_check;
DROP TRIGGER IF EXISTS trg_admin_role_check;
DROP TRIGGER IF EXISTS trg_app_user_role_lock;

DELIMITER $$

CREATE TRIGGER trg_student_role_check BEFORE INSERT ON student FOR EACH ROW
BEGIN
    IF (SELECT role FROM app_user WHERE user_id = NEW.user_id) <> 'STUDENT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role is not STUDENT';
    END IF;
END$$

CREATE TRIGGER trg_faculty_role_check BEFORE INSERT ON faculty FOR EACH ROW
BEGIN
    IF (SELECT role FROM app_user WHERE user_id = NEW.user_id) <> 'FACULTY' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role is not FACULTY';
    END IF;
END$$

CREATE TRIGGER trg_coordinator_role_check BEFORE INSERT ON coordinator FOR EACH ROW
BEGIN
    IF (SELECT role FROM app_user WHERE user_id = NEW.user_id) <> 'COORDINATOR' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role is not COORDINATOR';
    END IF;
END$$

CREATE TRIGGER trg_admin_role_check BEFORE INSERT ON admin_staff FOR EACH ROW
BEGIN
    IF (SELECT role FROM app_user WHERE user_id = NEW.user_id) <> 'ADMIN' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'User role is not ADMIN';
    END IF;
END$$

-- A user's role cannot change while they belong to a subtype.
-- Otherwise the subtype row would describe a role the user no longer has.
CREATE TRIGGER trg_app_user_role_lock BEFORE UPDATE ON app_user FOR EACH ROW
BEGIN
    IF NEW.role <> OLD.role AND (
           EXISTS (SELECT 1 FROM student     WHERE user_id = OLD.user_id) OR
           EXISTS (SELECT 1 FROM faculty     WHERE user_id = OLD.user_id) OR
           EXISTS (SELECT 1 FROM coordinator WHERE user_id = OLD.user_id) OR
           EXISTS (SELECT 1 FROM admin_staff WHERE user_id = OLD.user_id)) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot change role while the user belongs to a subtype';
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- 3. SEED: put each existing user into their subtype
-- ---------------------------------------------------------------------
INSERT INTO student (user_id, roll_no, year_of_study)
SELECT user_id,
       CONCAT('2501', LPAD(user_id, 6, '0')),
       1 + (user_id MOD 4)
FROM app_user
WHERE role = 'STUDENT';

INSERT INTO faculty (user_id, employee_id, designation)
SELECT user_id,
       CONCAT('EMP', LPAD(user_id, 4, '0')),
       ELT(user_id MOD 3 + 1, 'Assistant Professor', 'Associate Professor', 'Professor')
FROM app_user
WHERE role = 'FACULTY';

INSERT INTO coordinator (user_id, employee_id, lab_scope) VALUES
(23, 'EMP0023', 'Computer Labs'),
(24, 'EMP0024', 'Electronics and Equipment');

INSERT INTO admin_staff (user_id, employee_id, access_level) VALUES
(25, 'EMP0025', 'SUPER');

-- ---------------------------------------------------------------------
-- 4. TIGHTEN THE COORDINATOR RELATIONSHIP
--    resource.coordinator_id now points at the coordinator subtype, so
--    only coordinators can be assigned to a resource.
-- ---------------------------------------------------------------------
-- Data correction: the seed gave four resources (SEM-A, SEM-B, PROJ-01,
-- PROJ-02) to the admin, user 25. Only coordinators can coordinate a
-- resource now, so reassign them to the equipment coordinator (user 24).
UPDATE resource SET coordinator_id = 24 WHERE coordinator_id = 25;

ALTER TABLE resource DROP FOREIGN KEY fk_resource_coord;
ALTER TABLE resource
    ADD CONSTRAINT fk_resource_coordinator FOREIGN KEY (coordinator_id)
        REFERENCES coordinator (user_id);

-- ---------------------------------------------------------------------
-- 5. VERIFICATION
-- ---------------------------------------------------------------------

-- Subtype counts: expect STUDENT 17, FACULTY 5, COORDINATOR 2, ADMIN 1
SELECT 'student' AS subtype, COUNT(*) AS rows_count FROM student
UNION ALL SELECT 'faculty', COUNT(*) FROM faculty
UNION ALL SELECT 'coordinator', COUNT(*) FROM coordinator
UNION ALL SELECT 'admin_staff', COUNT(*) FROM admin_staff;

-- Total and disjoint check: expect 0 rows.
-- Lists any user who is in zero subtypes, or in more than one.
SELECT u.user_id, u.full_name
FROM app_user u
LEFT JOIN student s     ON s.user_id = u.user_id
LEFT JOIN faculty f     ON f.user_id = u.user_id
LEFT JOIN coordinator c ON c.user_id = u.user_id
LEFT JOIN admin_staff a ON a.user_id = u.user_id
WHERE (s.user_id IS NOT NULL) + (f.user_id IS NOT NULL)
    + (c.user_id IS NOT NULL) + (a.user_id IS NOT NULL) <> 1;

-- Role-consistency check: expect 0 rows
SELECT u.user_id, u.role
FROM app_user u
JOIN student s ON s.user_id = u.user_id
WHERE u.role <> 'STUDENT';