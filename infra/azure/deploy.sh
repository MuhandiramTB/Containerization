#!/usr/bin/env bash
# Provision the full stack on Azure Container Apps.
# Prereqs: Azure CLI logged in (`az login`) and the containerapp extension.
set -euo pipefail

# ---- Config (override via environment) --------------------------------------
RG="${RG:-containerization-rg}"
LOCATION="${LOCATION:-eastus}"
DB_PASSWORD="${DB_PASSWORD:?Set DB_PASSWORD to a strong password}"

echo "==> Ensuring Container Apps CLI extension is installed"
az extension add --name containerapp --upgrade --only-show-errors
az provider register --namespace Microsoft.App --wait
az provider register --namespace Microsoft.OperationalInsights --wait

echo "==> Creating resource group: $RG ($LOCATION)"
az group create --name "$RG" --location "$LOCATION" --only-show-errors >/dev/null

echo "==> Deploying infrastructure (Bicep)"
az deployment group create \
  --resource-group "$RG" \
  --template-file "$(dirname "$0")/main.bicep" \
  --parameters "@$(dirname "$0")/main.parameters.json" \
  --parameters dbAdminPassword="$DB_PASSWORD" \
  --only-show-errors

echo "==> Deployment outputs"
FRONTEND_URL=$(az deployment group show -g "$RG" -n main --query properties.outputs.frontendUrl.value -o tsv)
echo "Public frontend (HTTPS): $FRONTEND_URL"
echo "Done. Open the URL above in a browser."
