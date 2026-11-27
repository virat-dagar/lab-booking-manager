// =====================================================================
// Smart Campus Resource & Lab Booking System
// 11_mongo_resource_config.js : MongoDB (NoSQL) extension
//
// Run with:   mongosh --file 11_mongo_resource_config.js
//
// WHY MONGODB HERE
//   MySQL holds the transactional core: bookings, approvals, locks,
//   overlap rules. Equipment specifications differ a lot by category
//   (a lab has PCs and software lists, a 3D printer has build volume and
//   filament types, a spectrometer has wavelength ranges). Forcing those
//   into fixed MySQL columns would leave most cells empty. Maintenance
//   reports are also semi-structured: notes, parts and checklists vary
//   by job. So those two kinds of data live in MongoDB, linked to MySQL
//   by resource_code and maintenance_id.
//
// COLLECTIONS
//   resource_config     one document per resource, specs embedded
//   maintenance_reports one document per maintenance job, parts and notes embedded
// =====================================================================

use("smart_campus_nosql");

// Start from a clean state so the script can be re-run
db.resource_config.drop();
db.maintenance_reports.drop();

// ---------------------------------------------------------------------
// 1. COLLECTIONS WITH SCHEMA VALIDATION
//    Documents are flexible inside "specs", but the core fields are
//    checked on every insert and update.
// ---------------------------------------------------------------------
db.createCollection("resource_config", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["resource_id", "resource_code", "category", "specs"],
      properties: {
        resource_id:   { bsonType: "int", description: "matches resource.resource_id in MySQL" },
        resource_code: { bsonType: "string", description: "matches resource.resource_code in MySQL" },
        category: {
          enum: ["COMPUTER_LAB", "ELECTRONICS_LAB", "SEMINAR_HALL",
                 "CLASSROOM", "EQUIPMENT", "RESEARCH_EQUIPMENT"]
        },
        specs: { bsonType: "object", description: "free-form, varies by category" }
      }
    }
  },
  validationAction: "error"
});

db.createCollection("maintenance_reports", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["maintenance_id", "resource_code", "status", "issue"],
      properties: {
        maintenance_id: { bsonType: "int", description: "matches maintenance.maintenance_id in MySQL" },
        resource_code:  { bsonType: "string" },
        status: { enum: ["SCHEDULED", "IN_PROGRESS", "COMPLETED"] },
        issue:  { bsonType: "string" },
        parts: {
          bsonType: "array",
          items: {
            bsonType: "object",
            required: ["name", "cost"],
            properties: {
              name: { bsonType: "string" },
              cost: { bsonType: ["int", "double", "decimal"], minimum: 0 }
            }
          }
        }
      }
    }
  },
  validationAction: "error"
});

// ---------------------------------------------------------------------
// 2. INSERT: resource configuration (15 documents, one per MySQL resource)
// ---------------------------------------------------------------------
db.resource_config.insertMany([
  { resource_id: 1,  resource_code: "LAB-305",  category: "COMPUTER_LAB",
    specs: { pcs: 60, os: "Ubuntu 24.04", software: ["MySQL 8.0 Workbench", "Python 3.12", "VS Code"],
             projector: true, ac: true, floor: 3 } },
  { resource_id: 2,  resource_code: "LAB-306",  category: "COMPUTER_LAB",
    specs: { pcs: 60, os: "Windows 11", software: ["MySQL Workbench", "Java 21"],
             projector: true, ac: true, floor: 3 } },
  { resource_id: 3,  resource_code: "ELEC-101", category: "ELECTRONICS_LAB",
    specs: { benches: 15, oscilloscopes: 8, power_supplies: 15, safety: ["ESD mats", "fire extinguisher"] } },
  { resource_id: 4,  resource_code: "SEM-A",    category: "SEMINAR_HALL",
    specs: { seats: 150, microphones: 4, av: { projector: "Epson 4K", screen_m: 6 } } },
  { resource_id: 5,  resource_code: "SEM-B",    category: "SEMINAR_HALL",
    specs: { seats: 120, microphones: 2, av: { projector: "Epson 1080p", screen_m: 4.5 } } },
  { resource_id: 6,  resource_code: "SC-201",   category: "CLASSROOM",
    specs: { seats: 60, av: { smartboard: true, document_camera: true } } },
  { resource_id: 7,  resource_code: "PROJ-01",  category: "EQUIPMENT",
    specs: { model: "Epson EB-X51", lumens: 3300, hdmi: true } },
  { resource_id: 8,  resource_code: "PROJ-02",  category: "EQUIPMENT",
    specs: { model: "Epson EB-X51", lumens: 3300, hdmi: true } },
  { resource_id: 9,  resource_code: "3DP-01",   category: "EQUIPMENT",
    specs: { model: "Creality Ender-3 V3", build_volume_mm: [220, 220, 250],
             filaments: ["PLA", "PETG"], nozzle_mm: 0.4 } },
  { resource_id: 10, resource_code: "3DP-02",   category: "EQUIPMENT",
    specs: { model: "Creality Ender-3 V3", build_volume_mm: [220, 220, 250],
             filaments: ["PLA"], nozzle_mm: 0.4 } },
  { resource_id: 11, resource_code: "OSC-01",   category: "EQUIPMENT",
    specs: { model: "Rigol DS1054Z", channels: 4, bandwidth_mhz: 50 } },
  { resource_id: 12, resource_code: "IOT-01",   category: "EQUIPMENT",
    specs: { model: "Arduino Uno R4", sensors_included: 12 } },
  { resource_id: 13, resource_code: "RPI-01",   category: "EQUIPMENT",
    specs: { model: "Raspberry Pi 5 8GB", sensors_included: 8 } },
  { resource_id: 14, resource_code: "UVVIS-01", category: "RESEARCH_EQUIPMENT",
    specs: { model: "Shimadzu UV-1800", wavelength_nm: [190, 1100], calibration_due: "2027-03-01" } },
  { resource_id: 15, resource_code: "RES-102",  category: "RESEARCH_EQUIPMENT",
    specs: { room: "Research Lab 102", fume_hoods: 2, biosafety_level: 1 } }
]);

// ---------------------------------------------------------------------
// 3. INSERT: maintenance reports
//    maintenance_id values match the four rows in MySQL's maintenance table.
//    Parts totals match the MySQL cost column for jobs 1, 2 and 4.
// ---------------------------------------------------------------------
db.maintenance_reports.insertMany([
  { maintenance_id: 1, resource_code: "LAB-305", status: "COMPLETED",
    issue: "AC servicing",
    parts: [ { name: "Gas refill", cost: 2500 }, { name: "Filter replacement", cost: 2000 } ],
    notes: [ { by: 23, text: "Serviced all 4 units. No faults found.", at: new Date("2026-08-20T16:00:00Z") } ],
    checklist: { ac_units_checked: 4, filters_cleaned: true } },

  { maintenance_id: 2, resource_code: "3DP-01", status: "COMPLETED",
    issue: "Nozzle replacement",
    parts: [ { name: "Hotend nozzle 0.4mm", cost: 300 }, { name: "PTFE tube", cost: 500 } ],
    notes: [ { by: 24, text: "Clogged nozzle replaced. Test print passed.", at: new Date("2026-08-11T15:30:00Z") } ],
    checklist: { test_print_done: true, bed_levelled: true } },

  { maintenance_id: 3, resource_code: "ELEC-101", status: "SCHEDULED",
    issue: "Oscilloscope probe calibration",
    parts: [],
    notes: [ { by: 24, text: "Calibration vendor contacted.", at: new Date("2026-11-20T10:00:00Z") } ],
    checklist: { vendor_booked: true } },

  { maintenance_id: 4, resource_code: "RES-102", status: "SCHEDULED",
    issue: "Ventilation repair",
    parts: [ { name: "Fan motor", cost: 1500 }, { name: "Duct sealant", cost: 1000 } ],
    notes: [],
    checklist: { fume_hood_airflow_checked: false } }
]);

// ---------------------------------------------------------------------
// 4. INDEXES
// ---------------------------------------------------------------------
db.resource_config.createIndex({ resource_code: 1 }, { unique: true });
db.resource_config.createIndex({ category: 1 });
db.maintenance_reports.createIndex({ maintenance_id: 1 }, { unique: true });
db.maintenance_reports.createIndex({ resource_code: 1, status: 1 });

// ---------------------------------------------------------------------
// 5. CRUD OPERATIONS
// ---------------------------------------------------------------------

// READ: computer labs with their PC count and software list
db.resource_config.find(
  { category: "COMPUTER_LAB" },
  { _id: 0, resource_code: 1, "specs.pcs": 1, "specs.software": 1 }
);

// READ: printers that accept PETG
db.resource_config.find(
  { category: "EQUIPMENT", "specs.filaments": "PETG" },
  { _id: 0, resource_code: 1, "specs.model": 1 }
);

// UPDATE: add a software package to LAB-305 without rewriting the document
db.resource_config.updateOne(
  { resource_code: "LAB-305" },
  { $push: { "specs.software": "Docker Desktop" } }
);

// UPDATE: add a note to maintenance job 3 (the note is appended, not overwritten)
db.maintenance_reports.updateOne(
  { maintenance_id: 3 },
  { $push: { notes: { by: 23, text: "Vendor visit confirmed for next week.", at: new Date() } } }
);

// DELETE: create a temporary document, then remove it
db.resource_config.insertOne({
  resource_id: 99, resource_code: "TEMP-99", category: "EQUIPMENT", specs: { note: "temporary" }
});
db.resource_config.deleteOne({ resource_code: "TEMP-99" });

// ---------------------------------------------------------------------
// 6. AGGREGATION PIPELINES
// ---------------------------------------------------------------------

// A1: how many resources are in each category, and which codes
db.resource_config.aggregate([
  { $group: { _id: "$category", resources: { $sum: 1 }, codes: { $push: "$resource_code" } } },
  { $sort: { resources: -1, _id: 1 } }
]);

// A2: total parts cost per resource (compare with MySQL maintenance.cost)
db.maintenance_reports.aggregate([
  { $unwind: "$parts" },
  { $group: { _id: "$resource_code", parts_cost: { $sum: "$parts.cost" }, parts_count: { $sum: 1 } } },
  { $sort: { parts_cost: -1 } }
]);

// A3: join maintenance reports to resource categories with $lookup.
//     This is the referencing side of the design, where MongoDB joins
//     two collections without embedding the data twice.
db.maintenance_reports.aggregate([
  { $lookup: { from: "resource_config", localField: "resource_code",
               foreignField: "resource_code", as: "resource" } },
  { $unwind: "$resource" },
  { $project: { _id: 0, maintenance_id: 1, resource_code: 1, status: 1,
                issue: 1, category: "$resource.category" } },
  { $sort: { maintenance_id: 1 } }
]);

// ---------------------------------------------------------------------
// 7. VERIFICATION
// ---------------------------------------------------------------------
print("resource_config documents:  " + db.resource_config.countDocuments());   // expect 15
print("maintenance_reports:        " + db.maintenance_reports.countDocuments()); // expect 4
print("Validation rejects bad data:");
try {
  db.resource_config.insertOne({ resource_code: "BAD", category: "NOT_A_CATEGORY" });
  print("  FAIL: invalid document was accepted");
} catch (e) {
  print("  PASS: invalid document rejected");
}
