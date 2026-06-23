import { useEffect, useState } from 'react';

// API base is injected at build time. In containers, Nginx proxies /api to the
// backend, so the default empty base (same-origin /api) works in production.
const API = import.meta.env.VITE_API_BASE_URL || '';

export default function App() {
  const [notes, setNotes] = useState([]);
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [error, setError] = useState('');

  async function load() {
    try {
      const res = await fetch(`${API}/api/notes`);
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      setNotes(await res.json());
      setError('');
    } catch (e) {
      setError(`Could not load notes: ${e.message}`);
    }
  }

  useEffect(() => {
    load();
  }, []);

  async function addNote(e) {
    e.preventDefault();
    if (!title.trim()) return;
    await fetch(`${API}/api/notes`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ title, body }),
    });
    setTitle('');
    setBody('');
    load();
  }

  async function remove(id) {
    await fetch(`${API}/api/notes/${id}`, { method: 'DELETE' });
    load();
  }

  return (
    <main style={{ maxWidth: 640, margin: '2rem auto', fontFamily: 'system-ui, sans-serif' }}>
      <h1>📝 Notes</h1>
      <p style={{ color: '#666' }}>Fullstack containerization demo — React + Express + PostgreSQL</p>

      {error && <p style={{ color: 'crimson' }}>{error}</p>}

      <form onSubmit={addNote} style={{ display: 'grid', gap: 8, marginBottom: 24 }}>
        <input
          placeholder="Title"
          value={title}
          onChange={(e) => setTitle(e.target.value)}
          style={{ padding: 8 }}
        />
        <textarea
          placeholder="Body"
          value={body}
          onChange={(e) => setBody(e.target.value)}
          rows={3}
          style={{ padding: 8 }}
        />
        <button type="submit" style={{ padding: 10, cursor: 'pointer' }}>
          Add note
        </button>
      </form>

      <ul style={{ listStyle: 'none', padding: 0, display: 'grid', gap: 12 }}>
        {notes.map((n) => (
          <li key={n.id} style={{ border: '1px solid #ddd', borderRadius: 8, padding: 12 }}>
            <div style={{ display: 'flex', justifyContent: 'space-between' }}>
              <strong>{n.title}</strong>
              <button onClick={() => remove(n.id)} style={{ cursor: 'pointer' }}>
                ✕
              </button>
            </div>
            {n.body && <p style={{ margin: '8px 0 0' }}>{n.body}</p>}
          </li>
        ))}
        {notes.length === 0 && !error && <li style={{ color: '#999' }}>No notes yet.</li>}
      </ul>
    </main>
  );
}
