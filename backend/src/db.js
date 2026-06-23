import pg from 'pg';

const { Pool } = pg;

// Connection details come from the environment (12-Factor: config in the environment).
// In docker-compose the host is the `db` service name; in Azure it's the managed DB host.
const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  // Fall back to discrete vars if no connection string is provided.
  host: process.env.PGHOST,
  port: process.env.PGPORT ? Number(process.env.PGPORT) : undefined,
  user: process.env.PGUSER,
  password: process.env.PGPASSWORD,
  database: process.env.PGDATABASE,
  // Azure managed Postgres requires SSL; enable it when DB_SSL=true.
  ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false,
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 5000,
});

pool.on('error', (err) => {
  console.error('Unexpected error on idle PostgreSQL client', err);
});

// Create the table on startup so the demo works out of the box.
export async function initSchema() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS notes (
      id SERIAL PRIMARY KEY,
      title TEXT NOT NULL,
      body TEXT NOT NULL DEFAULT '',
      created_at TIMESTAMPTZ NOT NULL DEFAULT now()
    );
  `);
}

export async function ping() {
  await pool.query('SELECT 1');
}

export default pool;
