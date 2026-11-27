// Database connections.
//
// Two MySQL pools, one per database account. The student pool can only
// do what campus_student is allowed to do; the coordinator pool can do
// what campus_coordinator is allowed to do. The permissions are enforced
// by MySQL, not by this code.

require("dotenv").config();
const mysql = require("mysql2/promise");
const { MongoClient } = require("mongodb");

const baseConfig = {
  host: process.env.MYSQL_HOST,
  port: Number(process.env.MYSQL_PORT),
  database: process.env.MYSQL_DB,
  waitForConnections: true,
  connectionLimit: 10,
};

const studentPool = mysql.createPool({
  ...baseConfig,
  user: process.env.STUDENT_USER,
  password: process.env.STUDENT_PASSWORD,
});

const coordPool = mysql.createPool({
  ...baseConfig,
  user: process.env.COORD_USER,
  password: process.env.COORD_PASSWORD,
});

let mongoDb = null;

async function getMongoDb() {
  if (!mongoDb) {
    const client = new MongoClient(process.env.MONGO_URL);
    await client.connect();
    mongoDb = client.db(process.env.MONGO_DB);
  }
  return mongoDb;
}

module.exports = { studentPool, coordPool, getMongoDb };
