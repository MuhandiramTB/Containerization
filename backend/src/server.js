import express from 'express';
import cors from 'cors';
import pool, { initSchema, ping } from './db.js';
import { register, metricsMiddleware } from './metrics.js';

const app = express();
const PORT = process.env.PORT || 4000;

app.use(cors());
app.use(express.json());
app.use(metricsMiddleware);

// Structured request log line (JSON) — easy to aggregate in any log platform.
app.use((req, res, next) => {
  res.on('finish', () => {
    console.log(
      JSON.stringify({
        level: 'info',
        ts: new Date().toISOString(),
        method: req.method,
        path: req.path,
        status: res.statusCode,
      })
    );
  });
  next();
});

// --- Health probes (used by Docker, Azure, and load balancers) ---
// Liveness: process is up.
app.get('/health', (_req, res) => {
  res.json({ status: 'ok', service: 'backend', ts: new Date().toISOString() });
});

// Readiness: dependencies (DB) are reachable.
app.get('/ready', async (_req, res) => {
  try {
    await ping();
    res.json({ status: 'ready', db: 'up' });
  } catch (err) {
    res.status(503).json({ status: 'not-ready', db: 'down', error: err.message });
  }
});

// --- Prometheus metrics endpoint ---
app.get('/metrics', async (_req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

// --- Notes CRUD API ---
app.get('/api/notes', async (_req, res, next) => {
  try {
    const { rows } = await pool.query('SELECT * FROM notes ORDER BY created_at DESC');
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

app.post('/api/notes', async (req, res, next) => {
  try {
    const { title, body } = req.body;
    if (!title || typeof title !== 'string') {
      return res.status(400).json({ error: 'title is required' });
    }
    const { rows } = await pool.query(
      'INSERT INTO notes (title, body) VALUES ($1, $2) RETURNING *',
      [title, body || '']
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

app.delete('/api/notes/:id', async (req, res, next) => {
  try {
    const { rowCount } = await pool.query('DELETE FROM notes WHERE id = $1', [req.params.id]);
    if (rowCount === 0) return res.status(404).json({ error: 'not found' });
    res.status(204).end();
  } catch (err) {
    next(err);
  }
});

// Centralised error handler — logs as JSON and returns a clean message.
// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  console.error(JSON.stringify({ level: 'error', ts: new Date().toISOString(), message: err.message }));
  res.status(500).json({ error: 'internal server error' });
});

async function start() {
  // Retry schema init so the API survives the DB starting a little later.
  let attempts = 0;
  while (attempts < 10) {
    try {
      await initSchema();
      break;
    } catch (err) {
      attempts += 1;
      console.error(`DB not ready (attempt ${attempts}/10): ${err.message}`);
      await new Promise((r) => setTimeout(r, 3000));
    }
  }
  app.listen(PORT, () => console.log(`Backend API listening on :${PORT}`));
}

start();
