# Deployment Runbook

Step-by-step guide for the full DevOps flow. Maps to the session's Parts 1–4.

---

## Part 1 — Containerization (local)

1. **Build images and run the stack**

   ```bash
   cp .env.example .env
   docker compose up --build
   ```

2. **Verify**

   ```bash
   curl http://localhost:4000/health        # {"status":"ok",...}
   curl http://localhost:4000/ready         # {"status":"ready","db":"up"}
   open http://localhost:8080               # the Notes UI
   ```

   Networking: all three services share the `appnet` bridge network. The
   frontend's Nginx proxies `/api` to `http://backend:4000` by service name;
   the backend reaches Postgres at host `db`. The DB has **no host port**
   exposed (internal only).

---

## Part 2 — CI/CD

The pipelines live in `.github/workflows/`.

1. **CI** (`ci.yml`) runs automatically on every push/PR — tests + image builds.
2. **CD** (`cd.yml`) runs on push to `main` — pushes images to GHCR and deploys.

### One-time setup: Azure OIDC for GitHub Actions

```bash
# Create an app registration with a federated credential bound to this repo.
az ad app create --display-name "containerization-gh"
APP_ID=$(az ad app list --display-name "containerization-gh" --query "[0].appId" -o tsv)

az ad sp create --id "$APP_ID"

# Federated credential for pushes to main
az ad app federated-credential create --id "$APP_ID" --parameters '{
  "name": "gh-main",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:MuhandiramTB/Containerization:ref:refs/heads/main",
  "audiences": ["api://AzureADTokenExchange"]
}'

# Grant the SP Contributor on the resource group (after the group exists)
az role assignment create --assignee "$APP_ID" --role Contributor \
  --scope /subscriptions/<SUB>/resourceGroups/containerization-rg
```

Then add the four `AZURE_*` secrets (see README) under
**repo → Settings → Secrets and variables → Actions**.

---

## Part 3 — Cloud deployment (Azure Container Apps)

1. **Provision everything (Bicep)**

   ```bash
   export DB_PASSWORD='<strong-password>'
   az login
   bash infra/azure/deploy.sh
   ```

   This creates: Log Analytics + App Insights, a Container Apps environment,
   PostgreSQL Flexible Server, and the two container apps.

2. **Get the public URL**

   ```bash
   az containerapp show -n frontend -g containerization-rg \
     --query properties.configuration.ingress.fqdn -o tsv
   # -> https://frontend.<hash>.<region>.azurecontainerapps.io
   ```

3. **HTTPS/SSL** — already on. The FQDN is served over HTTPS with a managed
   certificate (`allowInsecure: false` forces redirect). For a custom domain:

   ```bash
   az containerapp hostname add    -n frontend -g containerization-rg --hostname app.example.com
   az containerapp hostname bind   -n frontend -g containerization-rg --hostname app.example.com \
     --environment cdemo-env --validation-method CNAME
   # Azure issues a free managed TLS certificate for the bound domain.
   ```

4. **Database connection** — the backend container app receives `PGHOST`,
   `PGUSER`, `PGDATABASE`, `PGPASSWORD` (as a secret), and `DB_SSL=true` from
   the Bicep template. It points at the Flexible Server FQDN.

---

## Part 4 — Monitoring

### Local (Prometheus + Grafana)

```bash
docker compose -f docker-compose.yml -f monitoring/docker-compose.monitoring.yml up -d
```

- Grafana → http://localhost:3000 (admin/admin) → dashboard
  **"Backend API — Observability"** is auto-loaded.
- Prometheus → http://localhost:9090 → **Status → Targets** shows the backend
  being scraped; **Alerts** shows the configured rules.

### Azure

- **Logs** aggregate automatically into Log Analytics. Query:

  ```kusto
  ContainerAppConsoleLogs_CL
  | where ContainerAppName_s == "backend"
  | order by TimeGenerated desc
  ```

- **Metrics** are visible under each container app → **Metrics**.
- **Alerting** — deploy the alert rules:

  ```bash
  BACKEND_ID=$(az containerapp show -n backend -g containerization-rg --query id -o tsv)
  az deployment group create -g containerization-rg -f infra/azure/alerts.bicep \
    -p emailAddress=you@example.com backendAppResourceId="$BACKEND_ID"
  ```

---

## Verification checklist (Hour 4)

- [ ] `docker compose up` brings up all 3 services healthy
- [ ] Frontend reachable, can create/delete notes
- [ ] `/health` and `/ready` return 200
- [ ] CI pipeline green on the PR
- [ ] CD pushed images to GHCR
- [ ] Azure public HTTPS URL loads the app
- [ ] Grafana dashboard shows live metrics
- [ ] An alert rule is visible in Prometheus / Azure Monitor
