// =============================================================================
// Azure infrastructure for the Containerization demo (Infrastructure as Code).
//
// Provisions:
//   - Log Analytics workspace + Application Insights   (monitoring)
//   - Container Apps managed environment                (compute)
//   - Backend container app (internal-facing API)
//   - Frontend container app (external, HTTPS ingress)  -> public URL
//   - Azure Database for PostgreSQL Flexible Server     (managed database)
//
// HTTPS/SSL: Container Apps automatically serves the *.azurecontainerapps.io
// FQDN over HTTPS with a managed TLS certificate — no manual cert setup needed.
// For a custom domain, bind it and Azure issues a free managed certificate.
//
// Deploy:
//   az deployment group create -g <rg> -f main.bicep -p @main.parameters.json
// =============================================================================

@description('Azure region for all resources.')
param location string = resourceGroup().location

@description('Prefix used to name resources.')
param namePrefix string = 'cdemo'

@description('Container image for the backend (e.g. ghcr.io/<owner>/containerization/backend:latest).')
param backendImage string

@description('Container image for the frontend.')
param frontendImage string

@description('PostgreSQL administrator login.')
param dbAdminUser string = 'appadmin'

@secure()
@description('PostgreSQL administrator password.')
param dbAdminPassword string

@description('PostgreSQL database name.')
param dbName string = 'appdb'

var lawName = '${namePrefix}-law'
var appInsightsName = '${namePrefix}-ai'
var envName = '${namePrefix}-env'
var pgName = '${namePrefix}-pg-${uniqueString(resourceGroup().id)}'

// ----------------------------------------------------------------------------
// Monitoring: Log Analytics workspace + Application Insights
// ----------------------------------------------------------------------------
resource law 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: lawName
  location: location
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: law.id
  }
}

// ----------------------------------------------------------------------------
// Container Apps environment (logs flow to Log Analytics)
// ----------------------------------------------------------------------------
resource containerEnv 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: envName
  location: location
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: law.properties.customerId
        sharedKey: law.listKeys().primarySharedKey
      }
    }
  }
}

// ----------------------------------------------------------------------------
// PostgreSQL Flexible Server (managed database)
// ----------------------------------------------------------------------------
resource postgres 'Microsoft.DBforPostgreSQL/flexibleServers@2023-06-01-preview' = {
  name: pgName
  location: location
  sku: {
    name: 'Standard_B1ms'
    tier: 'Burstable'
  }
  properties: {
    version: '16'
    administratorLogin: dbAdminUser
    administratorLoginPassword: dbAdminPassword
    storage: { storageSizeGB: 32 }
    backup: { backupRetentionDays: 7 }
    highAvailability: { mode: 'Disabled' }
  }
}

resource pgDatabase 'Microsoft.DBforPostgreSQL/flexibleServers/databases@2023-06-01-preview' = {
  parent: postgres
  name: dbName
}

// Allow other Azure services (incl. Container Apps) to reach the DB.
resource pgFirewall 'Microsoft.DBforPostgreSQL/flexibleServers/firewallRules@2023-06-01-preview' = {
  parent: postgres
  name: 'AllowAzureServices'
  properties: {
    startIpAddress: '0.0.0.0'
    endIpAddress: '0.0.0.0'
  }
}

// ----------------------------------------------------------------------------
// Backend container app (internal ingress — reachable by the frontend only)
// ----------------------------------------------------------------------------
resource backend 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'backend'
  location: location
  properties: {
    managedEnvironmentId: containerEnv.id
    configuration: {
      ingress: {
        external: false        // internal-only; frontend reaches it over the env network
        targetPort: 4000
        transport: 'auto'
      }
      secrets: [
        { name: 'db-password', value: dbAdminPassword }
        { name: 'appinsights-conn', value: appInsights.properties.ConnectionString }
      ]
    }
    template: {
      containers: [
        {
          name: 'backend'
          image: backendImage
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: [
            { name: 'PORT', value: '4000' }
            { name: 'PGHOST', value: postgres.properties.fullyQualifiedDomainName }
            { name: 'PGPORT', value: '5432' }
            { name: 'PGUSER', value: '${dbAdminUser}' }
            { name: 'PGPASSWORD', secretRef: 'db-password' }
            { name: 'PGDATABASE', value: dbName }
            { name: 'DB_SSL', value: 'true' }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', secretRef: 'appinsights-conn' }
          ]
          probes: [
            { type: 'Liveness', httpGet: { path: '/health', port: 4000 }, initialDelaySeconds: 10, periodSeconds: 30 }
            { type: 'Readiness', httpGet: { path: '/ready', port: 4000 }, initialDelaySeconds: 5, periodSeconds: 10 }
          ]
        }
      ]
      scale: { minReplicas: 1, maxReplicas: 5 }
    }
  }
}

// ----------------------------------------------------------------------------
// Frontend container app (external HTTPS ingress — public URL)
// ----------------------------------------------------------------------------
resource frontend 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'frontend'
  location: location
  properties: {
    managedEnvironmentId: containerEnv.id
    configuration: {
      ingress: {
        external: true         // public; Azure terminates HTTPS with a managed cert
        targetPort: 80
        transport: 'auto'
        allowInsecure: false   // force HTTPS
      }
    }
    template: {
      containers: [
        {
          name: 'frontend'
          image: frontendImage
          resources: { cpu: json('0.25'), memory: '0.5Gi' }
          probes: [
            { type: 'Liveness', httpGet: { path: '/', port: 80 }, initialDelaySeconds: 5, periodSeconds: 30 }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 10
        rules: [
          {
            name: 'http-scale'
            http: { metadata: { concurrentRequests: '50' } }
          }
        ]
      }
    }
  }
}

// ----------------------------------------------------------------------------
// Outputs
// ----------------------------------------------------------------------------
output frontendUrl string = 'https://${frontend.properties.configuration.ingress.fqdn}'
output backendInternalFqdn string = backend.properties.configuration.ingress.fqdn
output postgresHost string = postgres.properties.fullyQualifiedDomainName
output appInsightsConnectionString string = appInsights.properties.ConnectionString
