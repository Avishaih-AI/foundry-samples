param(
    [string]$BlueprintClientId
)

$ErrorActionPreference = "Stop"

# Fall back to the blueprint id env var when not passed in from agent creation.
if ([string]::IsNullOrEmpty($BlueprintClientId)) {
    $BlueprintClientId = $env:AGENT_IDENTITY_BLUEPRINT_ID
}

Write-Host "Starting post-provision script..."

# AZURE_LOCATION is a default azd environment variable
Write-Host "Resources were deployed to: location $env:LOCATION blueprintId $env:AGENT_IDENTITY_BLUEPRINT_ID subscriptionId $env:SUBSCRIPTION_ID agentName $env:AGENT_NAME agentVersion $env:AGENT_VERSION"

$AzureAIProjectEndpoint = $env:AZURE_AI_PROJECT_ENDPOINT
$AgentName = $env:AGENT_NAME

$agentPublishUrl = "$($AzureAIProjectEndpoint)/agents/$($AgentName)/microsoft365/publish?api-version=2025-11-15-preview"

# Construct JSON body based on Microsoft365PublishRequest
$body = @{
    agentDisplayName            = "David"
    # botServiceArmId             = "/subscriptions/$($env:SUBSCRIPTION_ID)/resourceGroups/$($env:RESOURCE_GROUP)/providers/Microsoft.BotService/botServices/$($env:AGENT_NAME)"
    publishAsAutopilot          = $true
    publishScope                = "Tenant"
    appVersion                  = "1.0.0"
    canRespondWithoutMention    = $true
    shortDescription            = "David, your AI assistant in Microsoft 365"
    fullDescription             = "David is an autopilot agent that helps the team with questions and tasks in Microsoft Teams and email."
    developerName               = "Avishai Halabi"
    developerWebsiteUrl         = "https://azure.microsoft.com"
    privacyUrl                  = "https://privacy.microsoft.com"
    termsOfUseUrl               = "https://www.microsoft.com/legal/terms-of-use"
    optionalPermissionScopes    = @(
        @{
            resourceAppId = "fdcc1f02-fc51-4226-8753-f668596af7f7"
            scopes        = @("WorkIQAgent.Ask")
        }
    )
    useAgenticUserTemplate      = $true
    agenticUserTemplate         = @{
            Id                         = "digitalWorkerTemplate"
            File                       = "agenticUserTemplateManifest.json"
            SchemaVersion              = "0.1.0-preview"
            AgentIdentityBlueprintId   = $BlueprintClientId
            CommunicationProtocol      = "activityProtocol"
    }
}

$jsonBody = $body | ConvertTo-Json -Depth 10

$aiAzureToken = az account get-access-token --resource https://ai.azure.com --query accessToken -o tsv


Write-Host "Sending Microsoft 365 publish request to $agentPublishUrl..."
Write-Host "JSON Body:"
Write-Host $jsonBody

# $workspaceName = "$($env:ACCOUNT_NAME)@$($env:PROJECT_NAME)@AML"
# Send POST request

try{
    $response = Invoke-RestMethod -Uri $agentPublishUrl `
    -Method Post `
    -Headers @{
        "Content-Type" = "application/json"
        "Accept"       = "application/json"
        "Authorization" = "Bearer $($aiAzureToken)"
    } `
    -Body $jsonBody

    Write-Host ""
    Write-Host "Response:"
    $response | ConvertTo-Json -Depth 5 | Write-Host
}
catch {
        $err = $_.ErrorDetails.Message | ConvertFrom-Json
    if ($err.error.code -eq "UserError" -and
        $err.error.message -like "*version already exists*") {

        Write-Host "A digital worker is already published with this version. Ignoring."
    }
    else {
        throw
    }
}

Write-Host ""
Write-Host "Publish digital worker script finished."
