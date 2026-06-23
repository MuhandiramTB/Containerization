# Containerization — Fullstack DevOps Demo

A complete, end-to-end DevOps reference project for the Month 5 Engineer session:
**containerize → orchestrate → CI/CD → cloud deploy → monitor**.

It deploys a small but real fullstack app:

| Component | Tech                              | Container       |
| --------- | --------------------------------- | --------------- |
| Frontend  | React + Vite, served by Nginx     | `frontend`      |
| Backend   | Node.js + Express REST API        | `backend`       |
| Database  | PostgreSQL 16                     | `db` / Azure PG |

The app is a tiny **Notes** CRUD: the frontend calls `/api/notes`, the backend
persists to PostgreSQL.

---

## Architecture

```
        ┌─────────────┐        /api/*         ┌─────────────┐        ┌──────────────┐
 user ─▶│  frontend   │ ───reverse-proxy────▶ │   backend   │ ─────▶ │  PostgreSQL  │
 HTTPS  │  (Nginx)    │                       │  (Express)  │  SQL   │              │
        └─────────────┘                       └─────────────┘        └──────────────┘
                                                    │
                                              /metrics, /health, /ready
                                                    │
                                       ┌────────────┴────────────┐
                                       ▼                          ▼
                                 Prometheus ─▶ Grafana      Azure Monitor
                                       │                    (Log Analytics +
                                  Alertmanager               App Insights)
```

---

## Repository layout

```
.
├── backend/                  Express API + Dockerfile (multi-stage)
│   ├── src/                  server, db, metrics, tests
│   └── Dockerfile
├── frontend/                 React/Vite app + Nginx Dockerfile (multi-stage)
│   ├── src/
│   ├── nginx.conf            SPA fallback + /api reverse proxy
│   └── Dockerfile
├── docker-compose.yml        frontend + backend + db on a private network
├── .github/workflows/
│   ├── ci.yml                test + docker build on every push/PR
│   └── cd.yml                build+push to GHCR, deploy to Azure on main
├── infra/azure/
│   ├── main.bicep            Container Apps env, apps, PostgreSQL, monitoring
│   ├── alerts.bicep          Azure Monitor alert rules + action group
│   ├── main.parameters.json
│   └── deploy.sh             one-command provisioning script
├── monitoring/
│   ├── prometheus.yml
│   ├── alert.rules.yml
│   ├── alertmanager.yml
│   ├── grafana/              datasource + dashboard provisioning
│   └── docker-compose.monitoring.yml
└── docs/
    └── DEPLOYMENT.md         step-by-step runbook
```

---

## Quick start (local)

```bash
# 1. Configure environment
cp .env.example .env

# 2. Build and run the whole stack
docker compose up --build

# Frontend  -> http://localhost:8080
# Backend   -> http://localhost:4000/health
```

### With monitoring

```bash
docker compose up -d --build
docker compose -f docker-compose.yml -f monitoring/docker-compose.monitoring.yml up -d

# Grafana     -> http://localhost:3000   (admin / admin)
# Prometheus  -> http://localhost:9090
```

---

## API

| Method | Path              | Description            |
| ------ | ----------------- | ---------------------- |
| GET    | `/health`         | Liveness probe         |
| GET    | `/ready`          | Readiness (checks DB)  |
| GET    | `/metrics`        | Prometheus metrics     |
| GET    | `/api/notes`      | List notes             |
| POST   | `/api/notes`      | Create a note          |
| DELETE | `/api/notes/:id`  | Delete a note          |

---

## CI/CD

- **`ci.yml`** — runs on every push/PR: matrix tests (backend with a Postgres
  service container, frontend), then verifies both Docker images build with
  Buildx + GitHub Actions layer caching.
- **`cd.yml`** — runs on push to `main`: builds and pushes both images to
  **GHCR** (tagged with the commit SHA and `latest`), then deploys to **Azure
  Container Apps** via OIDC login.

### Required GitHub secrets (for CD)

| Secret                    | Purpose                          |
| ------------------------- | -------------------------------- |
| `AZURE_CLIENT_ID`         | OIDC federated app registration  |
| `AZURE_TENANT_ID`         | Azure AD tenant                  |
| `AZURE_SUBSCRIPTION_ID`   | Target subscription              |
| `AZURE_RESOURCE_GROUP`    | Resource group name              |

`GITHUB_TOKEN` (built-in) is used to push to GHCR.

---

## Cloud deployment (Azure)

See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for the full runbook. Summary:

```bash
export DB_PASSWORD='<strong-password>'
az login
bash infra/azure/deploy.sh
# prints the public HTTPS URL of the frontend
```

**HTTPS/SSL** is automatic — Azure Container Apps serves the
`*.azurecontainerapps.io` FQDN with a managed TLS certificate.

---

## Monitoring

- **Metrics** — the backend exposes Prometheus metrics at `/metrics`
  (request rate, latency histogram, error rate, Node process metrics).
- **Logging** — structured JSON logs to stdout; in Azure they aggregate into
  **Log Analytics** automatically via the Container Apps environment.
- **Dashboard** — pre-provisioned Grafana dashboard (`Backend API —
  Observability`) loads on startup.
- **Alerting** — Prometheus alert rules (`BackendDown`, `HighErrorRate`,
  `HighLatencyP95`) route through Alertmanager locally; Azure Monitor alert
  rules (`alerts.bicep`) cover the cloud deployment.

---

## Deliverables checklist

| # | Deliverable          | Where                                    |
| - | -------------------- | ---------------------------------------- |
| 1 | Dockerfiles          | `backend/Dockerfile`, `frontend/Dockerfile` |
| 2 | docker-compose.yml   | `docker-compose.yml`                     |
| 3 | CI/CD pipeline       | `.github/workflows/`                     |
| 4 | Production URL       | output of `infra/azure/deploy.sh`        |
| 5 | Monitoring dashboard | `monitoring/grafana/dashboards/`         |
