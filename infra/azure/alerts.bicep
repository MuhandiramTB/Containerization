// Azure Monitor alert rules + action group for the deployed Container Apps.
// Deploy after main.bicep (references the same resource group).
//   az deployment group create -g <rg> -f alerts.bicep -p emailAddress=you@example.com

@description('Location for the alert resources.')
param location string = resourceGroup().location

@description('Email address to notify when an alert fires.')
param emailAddress string

@description('Resource ID of the backend container app to monitor.')
param backendAppResourceId string

// Action group — where alerts are delivered.
resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'cdemo-oncall'
  location: 'global'
  properties: {
    groupShortName: 'cdemo'
    enabled: true
    emailReceivers: [
      {
        name: 'oncall-email'
        emailAddress: emailAddress
        useCommonAlertSchema: true
      }
    ]
  }
}

// Alert: backend replica restart / unhealthy — high CPU as a simple example.
resource highCpuAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'cdemo-backend-high-cpu'
  location: 'global'
  properties: {
    severity: 2
    enabled: true
    scopes: [backendAppResourceId]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighCpu'
          metricName: 'UsageNanoCores'
          metricNamespace: 'Microsoft.App/containerApps'
          operator: 'GreaterThan'
          threshold: 800000000      // ~0.8 vCPU
          timeAggregation: 'Average'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      { actionGroupId: actionGroup.id }
    ]
  }
}
