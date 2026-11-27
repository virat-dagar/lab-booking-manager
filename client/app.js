// Smart Campus Resource & Lab Booking - frontend
// Plain JavaScript. Talks to the Express API under /api.
// The signed-in user is chosen from a picker; the choice is sent to the
// server in the X-User-Id header.

const state = {
  users: [],
  userId: null,
  resources: [],
  selectedId: null,
};

const LOCALE = "en-IN";

// ---------- helpers ----------

// Escapes text before it goes into the page, so data from the database
// can never run as HTML.
function esc(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function fmtDateTime(iso) {
  return new Date(iso).toLocaleString(LOCALE, {
    day: "2-digit",
    month: "short",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

function fmtTime(iso) {
  return new Date(iso).toLocaleTimeString(LOCALE, {
    hour: "2-digit",
    minute: "2-digit",
  });
}

function statusBadge(status) {
  const cls = String(status).toLowerCase();
  return `<span class="badge ${esc(cls)}">${esc(status)}</span>`;
}

function showMessage(el, text, type) {
  el.className = `message ${type}`;
  el.textContent = text;
  if (type === "ok") {
    setTimeout(() => {
      if (el.textContent === text) {
        el.className = "message";
        el.textContent = "";
      }
    }, 6000);
  }
}

function clearMessage(el) {
  el.className = "message";
  el.textContent = "";
}

// Wrapper around fetch. Adds the user header and turns error responses
// into thrown errors carrying the server's message.
async function api(path, options = {}) {
  const headers = { "Content-Type": "application/json" };
  if (state.userId) headers["X-User-Id"] = String(state.userId);

  const response = await fetch(path, {
    ...options,
    headers: { ...headers, ...(options.headers || {}) },
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = new Error(
      data.error || `Request failed (${response.status})`,
    );
    error.status = response.status;
    throw error;
  }
  return data;
}

function currentUser() {
  return state.users.find((u) => u.user_id === state.userId) || null;
}

function isStaff(user) {
  return user && (user.role === "COORDINATOR" || user.role === "ADMIN");
}

// ---------- startup ----------

async function init() {
  setupTabs();
  setupUserPicker();
  await loadUsers();
  await loadResources();
  showTab("book");
}

async function loadUsers() {
  state.users = await api("/api/users");
  const select = document.getElementById("user-select");
  const saved = Number(localStorage.getItem("campusUserId"));
  const fallback =
    state.users.find((u) => u.role === "STUDENT") || state.users[0];

  select.innerHTML = state.users
    .map(
      (u) =>
        `<option value="${u.user_id}">${esc(u.full_name)} (${esc(u.role.toLowerCase())})</option>`,
    )
    .join("");

  const initial = state.users.find((u) => u.user_id === saved) || fallback;
  state.userId = initial.user_id;
  select.value = String(initial.user_id);
  updateRoleBadge();
}

function setupUserPicker() {
  document.getElementById("user-select").addEventListener("change", (event) => {
    state.userId = Number(event.target.value);
    localStorage.setItem("campusUserId", String(state.userId));
    updateRoleBadge();
    refreshActiveView();
  });
}

function updateRoleBadge() {
  const user = currentUser();
  const staff = isStaff(user);
  document.getElementById("user-role").textContent = user ? user.role : "";

  // Staff-only tabs are hidden for students
  document
    .querySelectorAll(".staff-only")
    .forEach((el) => el.classList.toggle("hidden", !staff));

  const active = document.querySelector(".tab.active");
  if (!staff && active && active.classList.contains("staff-only")) {
    showTab("book");
  }
}

// ---------- tabs ----------

function setupTabs() {
  document.querySelectorAll(".tab").forEach((tab) => {
    tab.addEventListener("click", () => showTab(tab.dataset.tab));
  });
  document
    .getElementById("all-resource-filter")
    .addEventListener("change", (event) => {
      allFilter = event.target.value;
      loadAllBookings();
    });
}

function showTab(name) {
  const tab = document.querySelector(`.tab[data-tab="${name}"]`);
  if (tab && tab.classList.contains("staff-only") && !isStaff(currentUser())) {
    name = "book";
  }
  document
    .querySelectorAll(".tab")
    .forEach((t) => t.classList.toggle("active", t.dataset.tab === name));
  document
    .querySelectorAll(".view")
    .forEach((v) => v.classList.toggle("active", v.id === `view-${name}`));
  if (name === "mine") loadMyBookings();
  if (name === "approvals") loadApprovals();
  if (name === "all") loadAllBookings();
}

function refreshActiveView() {
  const active = document.querySelector(".tab.active");
  if (active) showTab(active.dataset.tab);
  if (state.selectedId) selectResource(state.selectedId);
}

// ---------- book a resource ----------

async function loadResources() {
  state.resources = await api("/api/resources");
  const grid = document.getElementById("resource-grid");
  grid.innerHTML = state.resources
    .map(
      (r) => `
    <div class="resource-card ${r.resource_id === state.selectedId ? "selected" : ""}"
         data-id="${r.resource_id}">
      <div class="code">${esc(r.resource_code)}</div>
      <div class="name">${esc(r.resource_name)}</div>
      <div class="meta">${esc(r.type_name)} · ${esc(r.building)} · ${esc(r.room_code)}</div>
      <div class="meta">Capacity ${esc(r.capacity)} · up to ${esc(r.max_booking_hours)} h</div>
      <div style="margin-top:8px">
        ${
          r.requires_approval
            ? '<span class="badge pending">Needs approval</span>'
            : '<span class="badge auto">Auto-approved</span>'
        }
      </div>
    </div>`,
    )
    .join("");

  grid.querySelectorAll(".resource-card").forEach((card) => {
    card.addEventListener("click", () =>
      selectResource(Number(card.dataset.id)),
    );
  });
}

async function selectResource(id) {
  state.selectedId = id;
  document
    .querySelectorAll(".resource-card")
    .forEach((c) =>
      c.classList.toggle("selected", Number(c.dataset.id) === id),
    );

  const resource = state.resources.find((r) => r.resource_id === id);
  if (!resource) return;

  const panel = document.getElementById("detail");
  panel.innerHTML = `
    <h3>${esc(resource.resource_name)}</h3>
    <div class="sub">${esc(resource.resource_code)} · ${esc(resource.building)}, ${esc(resource.room_code)}</div>
    <div id="detail-specs"><p class="muted">Loading specifications…</p></div>
    <h4>Busy times (upcoming)</h4>
    <div id="detail-schedule"><p class="muted">Loading…</p></div>
    <h4>Request a booking</h4>
    <form id="booking-form" class="booking-form">
      <label>Purpose
        <input type="text" name="purpose" required maxlength="255" placeholder="e.g. DBMS practical">
      </label>
      <div class="form-row">
        <label>Start
          <input type="datetime-local" name="start_time" required>
        </label>
        <label>End
          <input type="datetime-local" name="end_time" required>
        </label>
      </div>
      <label>Expected users
        <input type="number" name="expected_users" min="1" max="${esc(resource.capacity)}" value="1" required>
      </label>
      <button type="submit" class="primary">Submit request</button>
      <div id="booking-message" class="message"></div>
    </form>`;

  document
    .getElementById("booking-form")
    .addEventListener("submit", (e) => submitBooking(e, resource));

  const [config, schedule] = await Promise.allSettled([
    api(`/api/resources/${id}/config`),
    api(`/api/resources/${id}/schedule`),
  ]);
  renderSpecs(config);
  renderSchedule(schedule);
}

function formatSpecValue(value) {
  if (Array.isArray(value)) return value.map(formatSpecValue).join(", ");
  if (value && typeof value === "object") {
    return Object.entries(value)
      .map(([k, v]) => `${k}: ${formatSpecValue(v)}`)
      .join("; ");
  }
  if (typeof value === "boolean") return value ? "Yes" : "No";
  return String(value);
}

function renderSpecs(result) {
  const box = document.getElementById("detail-specs");
  if (result.status !== "fulfilled") {
    box.innerHTML = '<p class="muted">Specifications unavailable.</p>';
    return;
  }
  const config = result.value;
  const specs = config.specs || {};
  const rows = Object.entries(specs)
    .map(
      ([key, value]) => `
    <dt>${esc(key.replace(/_/g, " "))}</dt>
    <dd>${esc(formatSpecValue(value))}</dd>`,
    )
    .join("");
  box.innerHTML = `<h4>Specifications</h4><dl class="specs">${rows}</dl>`;
}

function renderSchedule(result) {
  const box = document.getElementById("detail-schedule");
  if (result.status !== "fulfilled") {
    box.innerHTML = '<p class="muted">Schedule unavailable.</p>';
    return;
  }
  const slots = result.value;
  if (slots.length === 0) {
    box.innerHTML =
      '<p class="muted">No upcoming bookings. The resource is free.</p>';
    return;
  }
  box.innerHTML = `<ul class="slots">${slots
    .map(
      (s) => `
    <li>
      <span>${esc(fmtDateTime(s.start_time))} – ${esc(fmtTime(s.end_time))}</span>
      ${statusBadge(s.status)}
    </li>`,
    )
    .join("")}</ul>`;
}

async function submitBooking(event, resource) {
  event.preventDefault();
  const form = event.target;
  const message = document.getElementById("booking-message");
  const submit = form.querySelector('button[type="submit"]');

  if (!state.userId) {
    showMessage(message, "Choose a user first.", "err");
    return;
  }

  const start = new Date(form.start_time.value);
  const end = new Date(form.end_time.value);
  if (!(end > start)) {
    showMessage(message, "The end time must be after the start time.", "err");
    return;
  }

  submit.disabled = true;
  clearMessage(message);
  try {
    const result = await api("/api/bookings", {
      method: "POST",
      body: JSON.stringify({
        resource_id: resource.resource_id,
        purpose: form.purpose.value,
        start_time: form.start_time.value,
        end_time: form.end_time.value,
        expected_users: Number(form.expected_users.value),
      }),
    });
    const outcome = resource.requires_approval
      ? `Request #${result.booking_id} submitted. It is waiting for coordinator approval.`
      : `Booking #${result.booking_id} confirmed.`;
    showMessage(message, outcome, "ok");
    form.reset();
    await selectResource(resource.resource_id);
  } catch (err) {
    // The database's own rule message is shown here, for example
    // "Requested slot overlaps an existing booking".
    showMessage(message, err.message, "err");
  } finally {
    submit.disabled = false;
  }
}

// ---------- my bookings ----------

async function loadMyBookings() {
  const body = document.getElementById("mine-body");
  const message = document.getElementById("mine-message");
  clearMessage(message);

  if (!state.userId) {
    body.innerHTML =
      '<tr><td colspan="7" class="empty">Choose a user first.</td></tr>';
    return;
  }

  try {
    const rows = await api("/api/bookings/mine");
    if (rows.length === 0) {
      body.innerHTML =
        '<tr><td colspan="7" class="empty">No bookings yet.</td></tr>';
      return;
    }
    body.innerHTML = rows
      .map((b) => {
        const canCancel = b.status === "PENDING" || b.status === "APPROVED";
        return `
        <tr>
          <td>${esc(b.booking_id)}</td>
          <td>${esc(b.purpose)}</td>
          <td>${esc(b.resources)}</td>
          <td>${esc(fmtDateTime(b.start_time))}</td>
          <td>${esc(fmtTime(b.end_time))}</td>
          <td>${statusBadge(b.status)}</td>
          <td>${
            canCancel
              ? `<button class="danger" data-cancel="${esc(b.booking_id)}">Cancel</button>`
              : ""
          }</td>
        </tr>`;
      })
      .join("");

    body.querySelectorAll("[data-cancel]").forEach((btn) => {
      btn.addEventListener("click", () => cancelBooking(btn.dataset.cancel));
    });
  } catch (err) {
    showMessage(message, err.message, "err");
  }
}

async function cancelBooking(id) {
  const reason = window.prompt("Reason for cancelling (optional):", "") ?? null;
  if (reason === null) return;
  const message = document.getElementById("mine-message");
  try {
    await api(`/api/bookings/${id}/cancel`, {
      method: "POST",
      body: JSON.stringify({ reason: reason || "Cancelled by user" }),
    });
    showMessage(message, `Booking #${id} cancelled.`, "ok");
    loadMyBookings();
  } catch (err) {
    showMessage(message, err.message, "err");
  }
}

// ---------- approvals ----------

async function loadApprovals() {
  const list = document.getElementById("approvals-list");
  const message = document.getElementById("approvals-message");
  clearMessage(message);

  try {
    const rows = await api("/api/approvals");
    if (rows.length === 0) {
      list.innerHTML =
        '<div class="empty">No requests waiting for approval.</div>';
      return;
    }
    list.innerHTML = rows
      .map(
        (r) => `
      <div class="approval-card">
        <div>
          <div class="title">${esc(r.resource_code)} · ${esc(r.purpose)}</div>
          <div class="detail-line">
            ${esc(r.requester)} (${esc(r.department)}) ·
            ${esc(fmtDateTime(r.start_time))} – ${esc(fmtTime(r.end_time))}
          </div>
        </div>
        <div class="actions">
          <button class="approve" data-id="${esc(r.booking_id)}" data-decision="APPROVED">Approve</button>
          <button class="reject" data-id="${esc(r.booking_id)}" data-decision="REJECTED">Reject</button>
        </div>
      </div>`,
      )
      .join("");

    list.querySelectorAll("[data-decision]").forEach((btn) => {
      btn.addEventListener("click", () =>
        decide(btn.dataset.id, btn.dataset.decision),
      );
    });
  } catch (err) {
    // A student opening this tab gets the refusal here
    list.innerHTML = "";
    showMessage(message, err.message, "err");
  }
}

async function decide(id, decision) {
  const remarks = window.prompt(
    decision === "APPROVED" ? "Remarks (optional):" : "Reason for rejecting:",
    "",
  );
  if (remarks === null) return;
  const message = document.getElementById("approvals-message");
  try {
    await api(`/api/approvals/${id}`, {
      method: "POST",
      body: JSON.stringify({ decision, remarks: remarks || null }),
    });
    showMessage(message, `Booking #${id} ${decision.toLowerCase()}.`, "ok");
    loadApprovals();
  } catch (err) {
    showMessage(message, err.message, "err");
  }
}

// ---------- all bookings (staff) ----------

let allFilter = "";

function populateResourceFilter() {
  const select = document.getElementById("all-resource-filter");
  if (select.options.length > 1) return; // already filled
  state.resources.forEach((r) => {
    const option = document.createElement("option");
    option.value = r.resource_code;
    option.textContent = `${r.resource_code} · ${r.resource_name}`;
    select.appendChild(option);
  });
}

async function loadAllBookings() {
  const body = document.getElementById("all-body");
  const message = document.getElementById("all-message");
  clearMessage(message);
  populateResourceFilter();

  if (!isStaff(currentUser())) {
    body.innerHTML =
      '<tr><td colspan="8" class="empty">Only coordinators and admins can view this.</td></tr>';
    return;
  }

  const query = allFilter ? `?resource=${encodeURIComponent(allFilter)}` : "";
  try {
    const rows = await api(`/api/staff/bookings${query}`);
    if (rows.length === 0) {
      body.innerHTML =
        '<tr><td colspan="8" class="empty">No bookings for this filter.</td></tr>';
      return;
    }
    body.innerHTML = rows
      .map((b) => {
        const canCancel = b.status === "PENDING" || b.status === "APPROVED";
        return `
        <tr>
          <td>${esc(b.booking_id)}</td>
          <td>${esc(b.requester)}<div class="muted" style="font-size:12px">${esc(b.department)}</div></td>
          <td>${esc(b.resources)}</td>
          <td>${esc(b.purpose)}</td>
          <td>${esc(fmtDateTime(b.start_time))}</td>
          <td>${esc(fmtTime(b.end_time))}</td>
          <td>${statusBadge(b.status)}</td>
          <td>${
            canCancel
              ? `<button class="danger" data-staff-cancel="${esc(b.booking_id)}" data-status="${esc(b.status)}">Cancel</button>`
              : ""
          }</td>
        </tr>`;
      })
      .join("");

    body.querySelectorAll("[data-staff-cancel]").forEach((btn) => {
      btn.addEventListener("click", () =>
        staffCancel(btn.dataset.staffCancel, btn.dataset.status),
      );
    });
  } catch (err) {
    body.innerHTML = "";
    showMessage(message, err.message, "err");
  }
}

async function staffCancel(id, status) {
  const message = document.getElementById("all-message");
  const warning =
    status === "APPROVED"
      ? " This revokes an approved booking and frees the slot."
      : "";
  if (!window.confirm(`Cancel booking #${id}?${warning}`)) return;

  const reason = window.prompt(
    "Reason (optional):",
    "Cancelled by coordinator",
  );
  if (reason === null) return;

  try {
    await api(`/api/staff/bookings/${id}/cancel`, {
      method: "POST",
      body: JSON.stringify({ reason: reason || "Cancelled by coordinator" }),
    });
    showMessage(message, `Booking #${id} cancelled.`, "ok");
    loadAllBookings();
  } catch (err) {
    showMessage(message, err.message, "err");
  }
}

// ---------- go ----------

init().catch((err) => {
  console.error(err);
  document
    .querySelector("main")
    .insertAdjacentHTML(
      "afterbegin",
      `<div class="message err">Could not reach the server: ${esc(err.message)}</div>`,
    );
});
