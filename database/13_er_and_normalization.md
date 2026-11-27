# Smart Campus Resource & Lab Booking System
## 13. EER Model, Functional Dependencies and Normalization

Database: `smart_campus` (MySQL 8.0), 16 base tables after `01b_eer_specialization.sql`.

---

## 1. EER Diagram

Specialization: `APP_USER` is the supertype. `STUDENT`, `FACULTY`, `COORDINATOR` and `ADMIN_STAFF` are subtypes. The specialization is **disjoint** (a user is in at most one subtype) and **total** (every user is in exactly one subtype). Both are enforced by the verification query in `01b` and by the role triggers.

```mermaid
erDiagram
    DEPARTMENT {
        int dept_id PK
        string dept_code UK
        string dept_name
    }
    APP_USER {
        int user_id PK
        int dept_id FK
        string full_name
        string email UK
        string role
        bool is_active
    }
    STUDENT {
        int user_id PK, FK
        string roll_no UK
        int year_of_study
    }
    FACULTY {
        int user_id PK, FK
        string employee_id UK
        string designation
    }
    COORDINATOR {
        int user_id PK, FK
        string employee_id UK
        string lab_scope
    }
    ADMIN_STAFF {
        int user_id PK, FK
        string employee_id UK
        string access_level
    }
    LOCATION {
        int location_id PK
        string building
        int floor_no
        string room_code UK
    }
    RESOURCE_TYPE {
        int type_id PK
        string type_name UK
        bool requires_approval
        int max_booking_hours
    }
    RESOURCE {
        int resource_id PK
        string resource_code UK
        int type_id FK
        int location_id FK
        int coordinator_id FK
        int capacity
        bool is_active
    }
    BOOKING {
        int booking_id PK
        int user_id FK
        string purpose
        datetime start_time
        datetime end_time
        int expected_users
        string status
    }
    BOOKING_ITEM {
        int booking_item_id PK
        int booking_id FK
        int resource_id FK
    }
    APPROVAL {
        int approval_id PK
        int booking_id FK, UK
        int approver_id FK
        string decision
        datetime decided_at
    }
    CANCELLATION {
        int cancellation_id PK
        int booking_id FK, UK
        int cancelled_by FK
        datetime cancelled_at
    }
    MAINTENANCE {
        int maintenance_id PK
        int resource_id FK
        int reported_by FK
        datetime start_time
        datetime end_time
        string status
        decimal cost
    }
    USAGE_LOG {
        int usage_id PK
        int booking_item_id FK, UK
        datetime checkin_time
        datetime checkout_time
    }
    BOOKING_AUDIT {
        int audit_id PK
        int booking_id
        string action_type
        datetime action_time
    }

    DEPARTMENT ||--o{ APP_USER : employs
    APP_USER ||--o| STUDENT : "is a"
    APP_USER ||--o| FACULTY : "is a"
    APP_USER ||--o| COORDINATOR : "is a"
    APP_USER ||--o| ADMIN_STAFF : "is a"
    LOCATION ||--o{ RESOURCE : houses
    RESOURCE_TYPE ||--o{ RESOURCE : categorizes
    COORDINATOR ||--o{ RESOURCE : coordinates
    APP_USER ||--o{ BOOKING : requests
    BOOKING ||--|{ BOOKING_ITEM : includes
    RESOURCE ||--o{ BOOKING_ITEM : "requested in"
    BOOKING ||--o| APPROVAL : "decided by"
    APP_USER ||--o{ APPROVAL : approves
    BOOKING ||--o| CANCELLATION : "cancelled by"
    APP_USER ||--o{ CANCELLATION : cancels
    RESOURCE ||--o{ MAINTENANCE : undergoes
    APP_USER ||--o{ MAINTENANCE : reports
    BOOKING_ITEM ||--o| USAGE_LOG : "checked in"
```

`BOOKING_AUDIT` is written by triggers and has no foreign keys, so it is an append-only log rather than part of the transactional model.

---

## 2. Relationships, Cardinality and Participation

| Relationship | Cardinality | Participation | Enforced by |
|---|---|---|---|
| DEPARTMENT – APP_USER | 1 : N | User: mandatory (one department). Department: optional | `fk_user_dept` NOT NULL |
| APP_USER – STUDENT / FACULTY / COORDINATOR / ADMIN_STAFF | 1 : 0..1 each | Disjoint and total across subtypes | Role triggers, `01b` verification query |
| LOCATION – RESOURCE | 1 : N | Resource: mandatory. Location: optional | `fk_resource_location` NOT NULL |
| RESOURCE_TYPE – RESOURCE | 1 : N | Both mandatory | `fk_resource_type` NOT NULL |
| COORDINATOR – RESOURCE | 1 : N | Resource: mandatory. Coordinator: optional | `fk_resource_coordinator` (references subtype) |
| APP_USER – BOOKING | 1 : N | Booking: mandatory. User: optional | `fk_booking_user` NOT NULL |
| BOOKING – RESOURCE (via BOOKING_ITEM) | M : N | Booking: at least one item. Resource: optional | Unique (booking, resource); item-count check in `sp_request_booking` |
| BOOKING – APPROVAL | 1 : 0..1 | Approval optional until decided | `UNIQUE (booking_id)` |
| BOOKING – CANCELLATION | 1 : 0..1 | Cancellation optional | `UNIQUE (booking_id)` |
| APP_USER (approver) – APPROVAL | 1 : N | Approval: mandatory approver | FK; role checked in `sp_decide_booking` |
| APP_USER (canceller) – CANCELLATION | 1 : N | Mandatory canceller | FK; permission checked in `sp_cancel_booking` |
| RESOURCE – MAINTENANCE | 1 : N | Maintenance mandatory per resource | FK; blocking rules in triggers 06 |
| APP_USER (reporter) – MAINTENANCE | 1 : N | Mandatory reporter | FK |
| BOOKING_ITEM – USAGE_LOG | 1 : 0..1 | Check-in optional | `UNIQUE (booking_item_id)` |

**Participation that the database cannot fully enforce:** "a booking has at least one item" and "a booking has an approval once it is APPROVED" are checked in the stored procedures, not by a table constraint. This is a limit of MySQL's constraint system and is stated in the report rather than hidden.

---

## 3. Relations, Keys and Functional Dependencies

Notation: `→` means "functionally determines". PK is the primary key. CK lists candidate keys (any column set that uniquely identifies a row). Every relation below has its functional dependencies derived from the business rules, not from the sample data.

| Relation | Attributes | Candidate keys | Functional dependencies | Highest normal form |
|---|---|---|---|---|
| department | dept_id, dept_code, dept_name | dept_id, dept_code | dept_id → dept_code, dept_name; dept_code → dept_id, dept_name | BCNF |
| app_user | user_id, dept_id, full_name, email, phone, role, is_active, created_at | user_id, email | user_id → all; email → all | BCNF |
| student | user_id, roll_no, year_of_study | user_id, roll_no | user_id → roll_no, year_of_study; roll_no → user_id, year_of_study | BCNF |
| faculty | user_id, employee_id, designation | user_id, employee_id | user_id → employee_id, designation; employee_id → user_id, designation | BCNF |
| coordinator | user_id, employee_id, lab_scope | user_id, employee_id | user_id → employee_id, lab_scope; employee_id → user_id, lab_scope | BCNF |
| admin_staff | user_id, employee_id, access_level | user_id, employee_id | user_id → employee_id, access_level; employee_id → user_id, access_level | BCNF |
| location | location_id, building, floor_no, room_code | location_id, (building, room_code) | location_id → all; (building, room_code) → location_id, floor_no | BCNF |
| resource_type | type_id, type_name, description, requires_approval, max_booking_hours | type_id, type_name | type_id → all; type_name → all | BCNF |
| resource | resource_id, resource_code, resource_name, type_id, location_id, coordinator_id, capacity, is_active | resource_id, resource_code | resource_id → all; resource_code → all | BCNF |
| booking | booking_id, user_id, purpose, start_time, end_time, expected_users, status, created_at | booking_id | booking_id → all | BCNF |
| booking_item | booking_item_id, booking_id, resource_id | booking_item_id, (booking_id, resource_id) | booking_item_id → all; (booking_id, resource_id) → booking_item_id | BCNF |
| approval | approval_id, booking_id, approver_id, decision, remarks, decided_at | approval_id, booking_id | approval_id → all; booking_id → all | BCNF |
| cancellation | cancellation_id, booking_id, cancelled_by, reason, cancelled_at | cancellation_id, booking_id | cancellation_id → all; booking_id → all | BCNF |
| maintenance | maintenance_id, resource_id, reported_by, issue_description, start_time, end_time, status, cost | maintenance_id | maintenance_id → all | BCNF |
| usage_log | usage_id, booking_item_id, checkin_time, checkout_time, condition_notes | usage_id, booking_item_id | usage_id → all; booking_item_id → all | BCNF |
| booking_audit | audit_id, booking_id, action_type, old_status, new_status, action_time | audit_id | audit_id → all | BCNF |

**Why the non-trivial dependencies look the way they do:**

- `resource_type` holds `requires_approval` and `max_booking_hours` because every resource of one type shares them. If they were stored on `resource`, changing a type's rule would require updating every row of that type. That update anomaly is what the split prevents.
- `capacity` is on `resource`, not `location`. Two resources in the same room can have different capacities (a 60-seat lab and a projector in the same room). Storing capacity on `location` would make the capacity of a room's equipment depend on the room, which is wrong for this data.
- `location` has `floor_no` because `(building, room_code)` determines the floor for this campus. This is the only place floor is stored, so there is no transitive chain such as `room_code → floor_no → building`.

---

## 4. Normalization Argument

**First normal form (1NF).** Every attribute is atomic and single-valued. Multi-valued facts are separated into their own rows: a booking with several resources has several `booking_item` rows, and a user's specialization is in its own table. Equipment specifications that vary by category are kept in MongoDB (see `11_mongo_resource_config.js`) rather than in repeating MySQL columns.

**Second normal form (2NF).** Every relation's keys in this design are single-column primary keys except `booking_item`, which has a composite candidate key `(booking_id, resource_id)`. Its only non-key attribute is `booking_item_id`, which is itself a key, so no non-key attribute depends on part of a composite key. The 2NF requirement holds.

**Third normal form (3NF).** No non-key attribute depends on another non-key attribute. The transitive dependencies that a naive design would create are removed:

- In a flat `booking` table that stored `resource_code` and `resource_name`, the chain `booking → resource → resource_name` would be transitive. Our design keeps resource facts in `resource` and refers to them by `resource_id`.
- `app_user.dept_id` refers to `department`. Department name is never copied into `app_user`.
- `resource.location_id` refers to `location`. Building and floor are never copied into `resource`.

**Boyce–Codd normal form (BCNF).** For every relation, each determinant (the left side of each functional dependency) is a candidate key. Checking the table above: every row's left-hand side is one of its candidate keys, so every relation is in BCNF. BCNF is therefore reached, not only 3NF.

---

## 5. Deliberate Redundancy

Three pieces of data are stored in more than one place. Each one is a conscious trade-off, not an oversight:

1. **`booking.status` and `approval.decision`.** The status is derivable from approvals and cancellations, but it is stored so that the overlap check and the availability queries can filter on it directly through an index. Consistency is maintained by `sp_decide_booking` and `sp_cancel_booking`, which update both in one transaction.
2. **`booking_audit`.** The history of status changes is already implied by the current state. The audit table is kept on purpose, because the brief requires an audit trail that survives later changes. It is append-only and written only by triggers.
3. **Maintenance costs in MySQL and MongoDB.** The parts totals in `maintenance_reports` must match `maintenance.cost`. This is checked manually in the demo. It is the one place where two databases hold the same figure, and it is a known limitation of splitting the data across two systems.

---

## 6. Summary

The schema is in BCNF. Every functional dependency has a candidate key on its left side. Specialization is handled through subtype tables with role triggers, so the EER model is not just documented but enforced. The three deliberate redundancies are each justified by a specific requirement (indexed filtering, the audit trail, and the NoSQL split), and each one is stated here so that it can be defended in the presentation.
