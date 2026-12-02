[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$BaseUrl = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$projectRoot = Split-Path -Parent $PSScriptRoot
$environmentFile = Join-Path $projectRoot '.env'

if (Test-Path -LiteralPath $environmentFile) {
    Get-Content -LiteralPath $environmentFile | ForEach-Object {
        if ($_ -match '^\s*([^#=\s]+)\s*=\s*(.*?)\s*$') {
            [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process')
        }
    }
}

$resolvedBaseUrl = if (-not [string]::IsNullOrWhiteSpace($BaseUrl)) {
    $BaseUrl.TrimEnd('/')
} else {
    $backendPort = if ($env:BACKEND_PORT) { [int]$env:BACKEND_PORT } else { 8080 }
    "http://127.0.0.1:$backendPort"
}

$demoPassword = 'SmartAidDemo2026!'
$e2ePassword = 'SmartAidE2E2026!'

function Assert-That([bool]$condition, [string]$message) {
    if (-not $condition) { throw "E2E cleanup assertion failed: $message" }
}

function Invoke-Api([string]$method, [string]$path, $body = $null, [string]$accessToken = $null) {
    $request = @{
        Method          = $method
        Uri             = "$resolvedBaseUrl$path"
        UseBasicParsing = $true
        TimeoutSec      = 30
    }
    if ($null -ne $body) {
        $request.ContentType = 'application/json'
        $request.Body = $body | ConvertTo-Json -Depth 5 -Compress
    }
    if (-not [string]::IsNullOrWhiteSpace($accessToken)) {
        $request.Headers = @{ Authorization = "Bearer $accessToken" }
    }

    $statusCode = 200
    $content = $null
    try {
        $response = Invoke-WebRequest @request
        $statusCode = [int]$response.StatusCode
        if ($null -ne $response.Content) {
            $content = if ($response.Content -is [byte[]]) {
                [System.Text.Encoding]::UTF8.GetString($response.Content)
            } else {
                [string]$response.Content
            }
        }
    } catch [System.Net.WebException] {
        $webResp = $_.Exception.Response
        if ($null -ne $webResp) {
            $statusCode = [int]$webResp.StatusCode
            $raw = $null
            if ($_.ErrorDetails -and -not [string]::IsNullOrEmpty($_.ErrorDetails.Message)) {
                $raw = $_.ErrorDetails.Message
            } else {
                $respStream = $webResp.GetResponseStream()
                if ($null -ne $respStream) {
                    if ($respStream.CanSeek) {
                        $respStream.Position = 0
                    }
                    $reader = [System.IO.StreamReader]::new($respStream, [System.Text.Encoding]::UTF8)
                    try {
                        $raw = $reader.ReadToEnd()
                    } finally {
                        $reader.Dispose()
                    }
                }
            }
            $content = $raw
        } else {
            throw
        }
    } catch {
        if ($_.Exception.PSObject.Properties['Response'] -and $null -ne $_.Exception.Response) {
            $resp = $_.Exception.Response
            $statusCode = [int]$resp.StatusCode
            if ($resp.PSObject.Properties['Content'] -and $null -ne $resp.Content) {
                $content = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            }
        } else {
            throw
        }
    }

    $parsed = $null
    if (-not [string]::IsNullOrWhiteSpace($content)) {
        try { $parsed = $content | ConvertFrom-Json } catch { $parsed = $content }
    }
    return ,([pscustomobject]@{ StatusCode = $statusCode; Body = $parsed; RawBody = $content; Json = $parsed })
}

function Get-Session([string]$email, [string]$userCredential) {
    $session = Invoke-Api 'POST' '/api/auth/login' @{ email = $email; password = $userCredential }
    Assert-That ($session.StatusCode -eq 200) "Login must succeed for the local test account $email."
    return $session.Body
}

$health = Invoke-Api 'GET' '/actuator/health'
Assert-That ($health.StatusCode -eq 200 -and $null -ne $health.Body -and $health.Body.status -eq 'UP') "Smart Aid API must be healthy at $resolvedBaseUrl."

$ems = Get-Session 'demo.ems@smartaid.local' $demoPassword
$volunteer = Get-Session 'demo.volunteer@smartaid.local' $demoPassword
$cancelledMissions = @()

# 1. Clean up any interrupted non-demo / E2E_AUTOMATED_* active mission on demo.volunteer
$activeMission = Invoke-Api 'GET' '/api/volunteers/missions/active' $null $volunteer.accessToken
if ($activeMission.StatusCode -eq 200 -and $null -ne $activeMission.Body.id) {
    $missionIncident = Invoke-Api 'GET' ("/api/ems/incidents/{0}" -f $activeMission.Body.incident.id) $null $ems.accessToken
    $incidentNotes = if ($missionIncident.StatusCode -eq 200) { [string]$missionIncident.Body.notes } else { '' }
    if ($incidentNotes -match '^E2E_AUTOMATED_' -or ($incidentNotes -notmatch '^DEMO_SCENARIO_')) {
        $missionCancellation = Invoke-Api 'PATCH' ("/api/volunteers/missions/{0}" -f $activeMission.Body.id) @{ status = 'CANCELLED' } $volunteer.accessToken
        Assert-That ($missionCancellation.StatusCode -eq 200) 'An interrupted fictional E2E mission on demo.volunteer must be cancellable.'
        $cancelledMissions += $activeMission.Body.id
    }
}

# 2. Sweep all active E2E_AUTOMATED_* incidents (both legacy E2E_AUTOMATED_<hex12> and E2E_AUTOMATED_<runId>_<testId>)
$dashboard = Invoke-Api 'GET' '/api/ems/dashboard' $null $ems.accessToken
Assert-That ($dashboard.StatusCode -eq 200) 'EMS dashboard must be available for E2E cleanup.'
$cancelledIncidents = @()

foreach ($summary in @($dashboard.Body.incidents)) {
    $detail = Invoke-Api 'GET' ("/api/ems/incidents/{0}" -f $summary.id) $null $ems.accessToken
    if ($detail.StatusCode -ne 200) { continue }

    $notes = [string]$detail.Body.notes
    if ($notes -match '^DEMO_SCENARIO_') { continue }
    if ($notes -notmatch '^E2E_AUTOMATED_') { continue }

    $targetStatus = if ([string]$summary.status -eq 'AT_HOSPITAL') { 'RESOLVED' } else { 'CANCELLED' }
    $cancellation = Invoke-Api 'PATCH' ("/api/incidents/{0}/status" -f $summary.id) @{
        status = $targetStatus
        reason = 'Cleanup of interrupted fictional E2E test scenario'
    } $ems.accessToken

    if ($cancellation.StatusCode -ne 200 -and $notes -match '^E2E_AUTOMATED_([a-f0-9]{12})$') {
        $reporterEmail = "e2e.$($matches[1])@smartaid.local"
        $reporter = Get-Session $reporterEmail $e2ePassword
        $cancellation = Invoke-Api 'PATCH' ("/api/incidents/{0}/status" -f $summary.id) @{
            status = $targetStatus
            reason = 'Cleanup of interrupted fictional E2E test scenario'
        } $reporter.accessToken
    }

    Assert-That ($cancellation.StatusCode -eq 200 -and $cancellation.Body.status -eq $targetStatus) "Tagged E2E incident $($summary.id) must transition to $targetStatus."
    $cancelledIncidents += $summary.id
}

# 3. Deactivate disaster mode if left active by an interrupted test run
$deactivatedDisasterMode = $false
$disasterStatus = Invoke-Api 'GET' '/api/disaster/status' $null $ems.accessToken
if ($disasterStatus.StatusCode -eq 200 -and $null -ne $disasterStatus.Body -and $disasterStatus.Body.active -eq $true) {
    $deactivated = Invoke-Api 'POST' '/api/disaster/deactivate' $null $ems.accessToken
    Assert-That ($deactivated.StatusCode -eq 200 -and $deactivated.Body.active -eq $false) 'Interrupted disaster mode must be deactivated cleanly.'
    $deactivatedDisasterMode = $true
}

[pscustomobject]@{
    result                         = 'PASS'
    baseUrl                        = $resolvedBaseUrl
    cancelledFictionalE2eMissions  = $cancelledMissions.Count
    cancelledFictionalE2eIncidents = $cancelledIncidents.Count
    deactivatedDisasterMode        = $deactivatedDisasterMode
} | ConvertTo-Json
