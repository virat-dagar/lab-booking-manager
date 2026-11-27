// REST routes.
//
// Business rules live in the stored procedures (07) and triggers (06).
// These routes only pass requests through and translate the results
// into HTTP responses.
//
// Identity: the client sends the user's ID in the X-User-Id header. This is
// a demo user picker, not real login. The procedures still check roles in
// the database, so the rules hold even if the header is wrong.

const express = require("express");
const { studentPool, coordPool, getMongoDb } = require("./db");

const router = express.Router();

// ---------- helpers ----------

function currentUserId(req) {
  const id = parseInt(req.get("X-User-Id"), 10);
  return Number.isInteger(id) && id > 0 ? id : null;
}

// Turns "2027-05-10T10:00" (from an HTML datetime-local input) into
// "2027-05-10 10:00:00" (MySQL DATETIME format). Returns null if invalid.
function toMySqlDateTime(value) {
  if (typeof value !== "string") return null;
  let s = value.trim().replace("T", " ");
  if (/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/.test(s)) s += ":00";
  return /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/.test(s) ? s : null;
}

// Maps database errors to HTTP responses.
//   45000 = a SIGNAL raised by our rules (overlap, capacity, role...) -> 422
//   1142  = access denied for this account                            -> 403
//   1205  = lock wait timeout (another booking was being processed)   -> 409
function handleDbError(res, err) {
  if (err.sqlState === "45000") {
    return res.status(422).json({ error: err.sqlMessage });
  }
  if (err.errno === 1142) {
    return res
      .status(403)
      .json({ error: "This action is not permitted for this account" });
  }
  if (err.errno === 1205) {
    return res
      .status(409)
      .json({ error: "The resource is busy. Please try again." });
  }
  console.error(err);
  return res.status(500).json({ error: "Server error" });
}

// Staff gate for read routes: the header user must be a coordinator or admin.
// The stored procedures check roles again on every write, so this is a
// second layer, not the only one.
async function requireStaff(req, res) {
  const userId = currentUserId(req);
  if (!userId) {
    res.status(400).json({ error: "Missing X-User-Id header" });
    return null;
  }
  try {
    const [rows] = await coordPool.query(
      "SELECT role FROM app_user WHERE user_id = ?",
      [userId],
    );
    if (
      rows.length &&
      (rows[0].role === "COORDINATOR" || rows[0].role === "ADMIN")
    ) {
      return userId;
    }
    res
      .status(403)
      .json({ error: "Only coordinators and admins can view this" });
    return null;
  } catch (err) {
    handleDbError(res, err);
    return null;
  }
}

// ---------- users (for the demo user picker) ----------

router.get("/users", async (req, res) => {
  try {
    const [rows] = await coordPool.query(
      `SELECT u.user_id, u.full_name, u.role, d.dept_name
         FROM app_user u
         JOIN department d ON d.dept_id = u.dept_id
        WHERE u.is_active = TRUE
        ORDER BY u.full_name`,
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// ---------- resources ----------

router.get("/resources", async (req, res) => {
  try {
    const [rows] = await studentPool.query(
      `SELECT r.resource_id, r.resource_code, r.resource_name, r.capacity,
              t.type_name, t.requires_approval, t.max_booking_hours,
              l.building, l.room_code
         FROM resource r
         JOIN resource_type t ON t.type_id = r.type_id
         JOIN location l      ON l.location_id = r.location_id
        WHERE r.is_active = TRUE
        ORDER BY r.resource_code`,
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// Busy slots for one resource (no names, no user IDs)
router.get("/resources/:id/schedule", async (req, res) => {
  try {
    const [rows] = await studentPool.query(
      `SELECT start_time, end_time, status
         FROM v_resource_schedule
        WHERE resource_id = ?
        ORDER BY start_time`,
      [Number(req.params.id)],
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// Specifications from MongoDB (the NoSQL part of the system)
router.get("/resources/:id/config", async (req, res) => {
  try {
    const db = await getMongoDb();
    const doc = await db
      .collection("resource_config")
      .findOne(
        { resource_id: Number(req.params.id) },
        { projection: { _id: 0 } },
      );
    if (!doc) return res.status(404).json({ error: "No configuration found" });
    res.json(doc);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: "Configuration service unavailable" });
  }
});

// ---------- bookings (student side) ----------

// The logged-in user's bookings
router.get("/bookings/mine", async (req, res) => {
  const userId = currentUserId(req);
  if (!userId)
    return res.status(400).json({ error: "Missing X-User-Id header" });
  try {
    const [rows] = await studentPool.query(
      `SELECT booking_id, purpose, start_time, end_time, status, resources
         FROM v_booking_details
        WHERE user_id = ?
        ORDER BY start_time DESC`,
      [userId],
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// Request a booking. Calls sp_request_booking, which locks the resource,
// checks every rule and the overlap, then inserts in one transaction.
router.post("/bookings", async (req, res) => {
  const userId = currentUserId(req);
  if (!userId)
    return res.status(400).json({ error: "Missing X-User-Id header" });

  const resourceId = parseInt(req.body.resource_id, 10);
  const purpose =
    typeof req.body.purpose === "string" ? req.body.purpose.trim() : "";
  const start = toMySqlDateTime(req.body.start_time);
  const end = toMySqlDateTime(req.body.end_time);
  const expected = parseInt(req.body.expected_users, 10);

  if (
    !Number.isInteger(resourceId) ||
    !purpose ||
    !start ||
    !end ||
    !Number.isInteger(expected) ||
    expected < 1
  ) {
    return res.status(400).json({ error: "Invalid booking details" });
  }

  const conn = await studentPool.getConnection();
  try {
    await conn.query(
      "CALL sp_request_booking(?, ?, ?, ?, ?, ?, @new_booking_id)",
      [userId, resourceId, purpose, start, end, expected],
    );
    const [rows] = await conn.query("SELECT @new_booking_id AS booking_id");
    res.status(201).json(rows[0]);
  } catch (err) {
    handleDbError(res, err);
  } finally {
    conn.release();
  }
});

// Cancel a booking. Owner, coordinator or admin only (checked in the procedure).
router.post("/bookings/:id/cancel", async (req, res) => {
  const userId = currentUserId(req);
  if (!userId)
    return res.status(400).json({ error: "Missing X-User-Id header" });
  const reason = (req.body.reason || "Cancelled by user")
    .toString()
    .slice(0, 255);
  try {
    await studentPool.query("CALL sp_cancel_booking(?, ?, ?)", [
      Number(req.params.id),
      userId,
      reason,
    ]);
    res.json({ ok: true });
  } catch (err) {
    handleDbError(res, err);
  }
});

// ---------- approvals (coordinator side) ----------

router.get("/approvals", async (req, res) => {
  const staffId = await requireStaff(req, res);
  if (!staffId) return;
  try {
    const [rows] = await coordPool.query(
      `SELECT booking_id, requester, department, resource_code,
              start_time, end_time, purpose
         FROM v_pending_approvals
        ORDER BY start_time`,
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// Approve or reject. Calls sp_decide_booking, which re-checks the overlap
// before approving and rejects anyone who is not a coordinator or admin.
router.post("/approvals/:id", async (req, res) => {
  const approverId = await requireStaff(req, res);
  if (!approverId) return;
  const decision = req.body.decision;
  if (decision !== "APPROVED" && decision !== "REJECTED") {
    return res
      .status(400)
      .json({ error: "Decision must be APPROVED or REJECTED" });
  }
  const remarks = (req.body.remarks || "").toString().slice(0, 255) || null;
  try {
    await coordPool.query("CALL sp_decide_booking(?, ?, ?, ?)", [
      Number(req.params.id),
      approverId,
      decision,
      remarks,
    ]);
    res.json({ ok: true });
  } catch (err) {
    handleDbError(res, err);
  }
});

// ---------- staff: who booked what, and cancelling ----------

// Every booking with the requester, department, resources and time.
// Optional filter: ?resource=LAB-305
router.get("/staff/bookings", async (req, res) => {
  const staffId = await requireStaff(req, res);
  if (!staffId) return;
  const resource = (req.query.resource || "").toString().trim();
  try {
    const params = [];
    let where = "";
    if (resource) {
      where = "WHERE resources LIKE ?";
      params.push(`%${resource}%`);
    }
    const [rows] = await coordPool.query(
      `SELECT booking_id, requester, department, purpose,
              start_time, end_time, status, resources
         FROM v_booking_details
         ${where}
        ORDER BY start_time DESC
        LIMIT 300`,
      params,
    );
    res.json(rows);
  } catch (err) {
    handleDbError(res, err);
  }
});

// Cancel a PENDING or APPROVED booking. For an approved booking this
// revokes the approval and frees the slot. sp_cancel_booking checks the
// role again and writes the audit row.
router.post("/staff/bookings/:id/cancel", async (req, res) => {
  const staffId = await requireStaff(req, res);
  if (!staffId) return;
  const reason = (req.body.reason || "Cancelled by coordinator")
    .toString()
    .slice(0, 255);
  try {
    await coordPool.query("CALL sp_cancel_booking(?, ?, ?)", [
      Number(req.params.id),
      staffId,
      reason,
    ]);
    res.json({ ok: true });
  } catch (err) {
    handleDbError(res, err);
  }
});

module.exports = router;
