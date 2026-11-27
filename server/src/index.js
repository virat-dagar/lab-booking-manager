// Server entry point.
// Serves the API under /api and the plain HTML/CSS/JS client from ../client.

require("dotenv").config();
const path = require("path");
const express = require("express");
const cors = require("cors");
const { studentPool, getMongoDb } = require("./db");
const routes = require("./routes");

const app = express();
const PORT = Number(process.env.PORT) || 3000;

app.use(cors());
app.use(express.json());

// Health check: confirms the server can reach MySQL and MongoDB
app.get("/api/health", async (req, res) => {
  const status = { mysql: "down", mongo: "down" };
  try {
    await studentPool.query("SELECT 1");
    status.mysql = "up";
  } catch (err) {
    status.mysql_error = err.code;
  }
  try {
    const db = await getMongoDb();
    await db.command({ ping: 1 });
    status.mongo = "up";
  } catch (err) {
    status.mongo_error = err.message;
  }
  const healthy = status.mysql === "up" && status.mongo === "up";
  res.status(healthy ? 200 : 503).json(status);
});

app.use("/api", routes);

// Serve the frontend (client folder sits next to server folder)
app.use(express.static(path.join(__dirname, "..", "..", "client")));

// Unknown API routes return JSON, not HTML
app.use("/api", (req, res) => res.status(404).json({ error: "Not found" }));

app.listen(PORT, () => {
  console.log(`Campus Resource Manager running at http://localhost:${PORT}`);
});
