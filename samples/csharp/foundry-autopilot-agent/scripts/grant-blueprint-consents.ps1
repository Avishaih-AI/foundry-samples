$ErrorActionPreference = "Stop"

$blueprintAppId = $env:AGENT_IDENTITY_BLUEPRINT_ID
if ([string]::IsNullOrWhiteSpace($blueprintAppId)) {
    throw "AGENT_IDENTITY_BLUEPRINT_ID is not set."
}

$blueprintSpObjectId = az ad sp show --id $blueprintAppId --query id -o tsv
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($blueprintSpObjectId)) {
    throw "Failed to resolve the blueprint service principal."
}

$graphToken = az account get-access-token --resource https://graph.microsoft.com/ --query accessToken -o tsv
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($graphToken)) {
    throw "Failed to acquire a Microsoft Graph access token."
}

function Ensure-OAuth2PermissionGrant {
    param(
        [string]$ResourceAppId,
        [string]$Scope,
        [string]$Description
    )

    $resourceSpObjectId = az ad sp show --id $ResourceAppId --query id -o tsv
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($resourceSpObjectId)) {
        throw "Failed to resolve the service principal for $Description ($ResourceAppId)."
    }

    $headers = @{
        "Content-Type"  = "application/json"
        "Accept"        = "application/json"
        "Authorization" = "Bearer $graphToken"
    }
    $filter = "clientId eq '$blueprintSpObjectId' and resourceId eq '$resourceSpObjectId' and consentType eq 'AllPrincipals'"
    $existingResponse = Invoke-RestMethod `
        -Uri ("https://graph.microsoft.com/v1.0/oauth2PermissionGrants?`$filter=" + [uri]::EscapeDataString($filter)) `
        -Headers $headers

    $existing = $existingResponse.value | Select-Object -First 1
    $desiredScopes = @($Scope -split '\s+' | Where-Object { $_ })

    if ($existing) {
        $existingScopes = @()
        if (-not [string]::IsNullOrWhiteSpace($existing.scope)) {
            $existingScopes = @($existing.scope -split '\s+' | Where-Object { $_ })
        }
        $mergedScopes = @($existingScopes + $desiredScopes | Select-Object -Unique)
        $mergedScopeText = $mergedScopes -join ' '

        $existingScopeText = ($existingScopes | Sort-Object) -join ' '
        $mergedScopeTextSorted = ($mergedScopes | Sort-Object) -join ' '
        if ($existingScopeText -ne $mergedScopeTextSorted) {
            Invoke-RestMethod `
                -Uri "https://graph.microsoft.com/v1.0/oauth2PermissionGrants/$($existing.id)" `
                -Method Patch `
                -Headers $headers `
                -Body (@{ scope = $mergedScopeText } | ConvertTo-Json) | Out-Null
            Write-Host "Updated $Description consent: $mergedScopeText"
        }
        else {
            Write-Host "$Description consent already includes the required scopes."
        }
        return
    }

    $body = @{
        clientId    = $blueprintSpObjectId
        consentType = "AllPrincipals"
        principalId = $null
        resourceId  = $resourceSpObjectId
        scope       = $Scope
    } | ConvertTo-Json

    Invoke-RestMethod `
        -Uri "https://graph.microsoft.com/v1.0/oauth2PermissionGrants" `
        -Method Post `
        -Headers $headers `
        -Body $body | Out-Null
    Write-Host "Granted $Description consent: $Scope"
}

Ensure-OAuth2PermissionGrant `
    -ResourceAppId "ea9ffc3e-8a23-4a7d-836d-234d7c7565c1" `
    -Scope "McpServers.Word.All McpServers.Mail.All McpServers.OneDriveSharepoint.All McpServers.Teams.All McpServers.Excel.All McpServers.Calendar.All" `
    -Description "Agent 365 MCP"

Ensure-OAuth2PermissionGrant `
    -ResourceAppId "fdcc1f02-fc51-4226-8753-f668596af7f7" `
    -Scope "WorkIQAgent.Ask" `
    -Description "Work IQ"
