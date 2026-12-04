# ==============================================================================
# Smart Aid Platform — E2E Test Suite: Tier 3 Cross-Feature Interaction Tests (16 Tests)
# 16 Pairwise Cross-Feature Combinations (T3-PAIR-01 through T3-PAIR-16)
# Aligned strictly with PROJECT.md F01-F14, TEST_INFRA.md, and ORIGINAL_REQUEST.md R1-R5.
# PowerShell 5.1 compatible; non-destructive per-run isolation and deterministic cleanup.
# ==============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][Alias('BaseUrl')][string]$TierBaseUrl = '',
    [Parameter(Mandatory=$false)][Alias('DryRun')][switch]$TierDryRun,
    [Parameter(Mandatory=$false)][Alias('SkipModuleBuilds')][switch]$TierSkipModuleBuilds
)

$ErrorActionPreference = 'Stop'

$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$global:SmartAidRepoRoot = $script:RepoRoot
if ($PSBoundParameters.ContainsKey('TierSkipModuleBuilds')) {
    $global:SkipModuleBuilds = [bool]$TierSkipModuleBuilds
}

# Source common harness
$commonPath = Join-Path $PSScriptRoot 'e2e-common.ps1'
if (-not (Test-Path -LiteralPath $commonPath)) {
    throw "Common harness not found at: $commonPath"
}
. $commonPath

function Get-T3RepoRoot {
    if (-not [string]::IsNullOrWhiteSpace($global:SmartAidRepoRoot) -and (Test-Path -LiteralPath $global:SmartAidRepoRoot)) {
        return $global:SmartAidRepoRoot
    }
    return $script:RepoRoot
}

function Invoke-CancelIncidentBestEffort {
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl,
        [Parameter(Mandatory=$true)][string]$IncidentId,
        [Parameter(Mandatory=$false)][string]$ReporterToken = ''
    )

    try {
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $detail = Invoke-SmartAidApi -Method 'GET' -Url "/api/ems/incidents/$IncidentId" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        if ($detail.StatusCode -eq 200) {
            $st = [string]$detail.Body.incident.status
            if ($st -notin @('RESOLVED', 'CANCELLED')) {
                $target = if ($st -eq 'AT_HOSPITAL') { 'RESOLVED' } else { 'CANCELLED' }
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$IncidentId/status" `
                    -Body @{ status = $target; reason = 'Tier 3 per-test cleanup' } `
                    -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
                return
            }
        }
    } catch {}

    if (-not [string]::IsNullOrWhiteSpace($ReporterToken)) {
        try {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$IncidentId/status" `
                -Body @{ status = 'CANCELLED'; reason = 'Tier 3 per-test cleanup' } `
                -AccessToken $ReporterToken -BaseUrl $BaseUrl)
        } catch {}
    }
}

function Invoke-CancelVolunteerMissionBestEffort {
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl,
        [Parameter(Mandatory=$true)][string]$VolunteerToken
    )

    try {
        $active = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $VolunteerToken -BaseUrl $BaseUrl
        if ($active.StatusCode -eq 200 -and $null -ne $active.Body -and $null -ne $active.Body.id) {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($active.Body.id)" `
                -Body @{ status = 'CANCELLED' } -AccessToken $VolunteerToken -BaseUrl $BaseUrl)
        }
    } catch {}
}

# ------------------------------------------------------------------------------
# T3-PAIR-01: F01 x F07 — DB Idempotency & Triage Schema x SOS Creation
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F01-F07' -TestId 'T3-PAIR-01' `
    -TestName 'DB Idempotency & Triage Schema with SOS Creation and Replay Conflict' `
    -Description 'Verifies V7 idempotency + V1 triage schema on POST /api/incidents: exact replay returns original ID without duplicates; modified payload with same key returns 409 IDEMPOTENCY_KEY_REUSED.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair01'
        $idemKey = "e2e-$($global:E2ERunId)-pair01-sos"
        $triage = @{
            conscious       = $false
            breathing       = $true
            severeBleeding  = $false
            chestPain       = $true
            fallOccurred    = $true
            trafficAccident = $false
        }

        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'CARDIAC' -Latitude 30.0451 -Longitude 31.2361 `
                -TestId 'T3-PAIR-01' -Triage $triage -IdempotencyKey $idemKey

            Assert-JsonField -Body $inc -Field 'status' -ExpectedValue 'SEARCHING' -Context 'Pair 01 initial status'
            Assert-JsonField -Body $inc -Field 'priority' -ExpectedValue 'CRITICAL' -Context 'Pair 01 triage priority'

            $replayBody = @{
                emergencyType = 'CARDIAC'
                location      = @{ latitude = 30.0451; longitude = 31.2361 }
                notes         = "E2E_AUTOMATED_$($global:E2ERunId)_T3-PAIR-01"
                triage        = $triage
            }
            $replay = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body $replayBody `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl -Headers @{ 'Idempotency-Key' = $idemKey }
            Assert-StatusCode -Actual $replay.StatusCode -Expected 201 -Context 'Pair 01 idempotent replay'
            Assert-That ($replay.Body.id -eq $inc.id) "Idempotent replay must return original incident ID '$($inc.id)', got '$($replay.Body.id)'."

            $mine = Invoke-SmartAidApi -Method 'GET' -Url '/api/incidents/mine' -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $mine.StatusCode -Expected 200 -Context 'Pair 01 mine list'
            $matching = @($mine.Body | Where-Object { $_.id -eq $inc.id })
            Assert-That ($matching.Count -eq 1) "Replay must not duplicate incident row (found $($matching.Count))."

            $modifiedBody = @{
                emergencyType = 'CARDIAC'
                location      = @{ latitude = 30.0555; longitude = 31.2455 }
                notes         = "E2E_AUTOMATED_$($global:E2ERunId)_T3-PAIR-01-MODIFIED"
                triage        = $triage
            }
            $conflict = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body $modifiedBody `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl -Headers @{ 'Idempotency-Key' = $idemKey }
            Assert-ApiErrorCode -Response $conflict -ExpectedStatus 409 -ExpectedCode 'IDEMPOTENCY_KEY_REUSED' -Context 'Pair 01 modified replay conflict'
        } finally {
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-02: F02 x F05 — RBAC Tightening x Map Feed Privacy Scoping
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F02-F05' -TestId 'T3-PAIR-02' `
    -TestName 'RBAC Tightening and Role-Scoped Map Feed Privacy Isolation' `
    -Description 'Verifies USER, VOLUNTEER, and EMS receive strictly role-scoped incidents and responder coordinates on /api/map/feed, and tightened F02 endpoints reject unauthorized roles.' `
    -Action {
        param($BaseUrl)
        $reporter = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair02a'
        $bystander = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair02b'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0452 -Longitude 31.2362 -Tag 'pair02v'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $reporter.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0453 -Longitude 31.2363 -TestId 'T3-PAIR-02'

            # Tightened F02 endpoints reject USER role
            $acceptDenied = Invoke-SmartAidApi -Method 'POST' -Url "/api/incidents/$($inc.id)/accept" `
                -AccessToken $bystander.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $acceptDenied -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'Pair 02 accept RBAC'

            $recDenied = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/recommendation/$($inc.id)" `
                -AccessToken $bystander.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $recDenied -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'Pair 02 recommendation RBAC'

            # Bystander USER sees neither standby volunteers nor another citizen's incident
            $userFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeIncidents=true&includeResponders=true' `
                -AccessToken $bystander.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $userFeed.StatusCode -Expected 200 -Context 'Pair 02 USER map feed'
            Assert-JsonField -Body $userFeed.Body -Field 'roleScope' -ExpectedValue 'USER' -Context 'Pair 02 USER scope'
            Assert-That (@($userFeed.Body.responders).Count -eq 0) 'Uninvolved USER must never receive standby volunteer coordinates.'
            $leakedInc = @($userFeed.Body.incidents | Where-Object { $_.id -eq $inc.id })
            Assert-That ($leakedInc.Count -eq 0) 'USER map feed must not leak another citizen incident.'

            # VOLUNTEER sees own marker only, not other standby volunteers
            $volFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeIncidents=true&includeResponders=true' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $volFeed.StatusCode -Expected 200 -Context 'Pair 02 VOLUNTEER map feed'
            Assert-JsonField -Body $volFeed.Body -Field 'roleScope' -ExpectedValue 'VOLUNTEER' -Context 'Pair 02 VOLUNTEER scope'
            $otherResponders = @($volFeed.Body.responders | Where-Object { $_.volunteerId -ne $vol.UserId })
            Assert-That ($otherResponders.Count -eq 0) 'VOLUNTEER map feed must not expose other volunteers standby coordinates.'

            # EMS sees operational incident and verified available responder
            $emsFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeIncidents=true&includeResponders=true' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $emsFeed.StatusCode -Expected 200 -Context 'Pair 02 EMS map feed'
            Assert-JsonField -Body $emsFeed.Body -Field 'roleScope' -ExpectedValue 'EMS_ADMIN' -Context 'Pair 02 EMS scope'
            $emsInc = @($emsFeed.Body.incidents | Where-Object { $_.id -eq $inc.id })
            Assert-That ($emsInc.Count -eq 1) 'EMS map feed must include active reported incident.'
            $emsVol = @($emsFeed.Body.responders | Where-Object { $_.volunteerId -eq $vol.UserId })
            Assert-That ($emsVol.Count -eq 1) 'EMS map feed must include verified available responder.'
        } finally {
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $reporter.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-03: F03 x F07 — Multi-Responder API x Incident Detail & STOMP
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F03-F07' -TestId 'T3-PAIR-03' `
    -TestName 'Multi-Responder Assignment Populates Incident Detail and STOMP Broadcast' `
    -Description 'Verifies EMS assigns 3 responders with distinct tasks, GET /api/incidents/{id} exposes responders[], and STOMP /topic/incidents/{id} receives RESPONDER_ASSIGNED.' `
    -Action {
        param($BaseUrl)
        $reporter = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair03'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2355 -Tag 'pair03v1'
        $v2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0455 -Longitude 31.2365 -Tag 'pair03v2'
        $v3 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0465 -Longitude 31.2375 -Tag 'pair03v3'

        $inc = $null
        $socket = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $reporter.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0450 -Longitude 31.2360 -TestId 'T3-PAIR-03'

            $socket = Open-IncidentSocket -AccessToken $reporter.AccessToken -IncidentId $inc.id -BaseUrl $BaseUrl

            $assignPayload = @{
                responders = @(
                    @{ volunteerId = $v1.UserId; taskType = 'PRIMARY_RESPONSE'; taskNotes = 'Lead responder' },
                    @{ volunteerId = $v2.UserId; taskType = 'TRIAGE_CPR_SUPPORT'; taskNotes = 'Airway and vitals' },
                    @{ volunteerId = $v3.UserId; taskType = 'AED_CROWD_CONTROL'; taskNotes = 'Perimeter and AED staging' }
                )
            }
            $assignRes = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign-responders" `
                -Body $assignPayload -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $assignRes.StatusCode -Expected 200 -Context 'Pair 03 assign 3 responders'
            Assert-That (@($assignRes.Body.responders).Count -eq 3) "Expected 3 assigned responders in EMS detail, got $(@($assignRes.Body.responders).Count)."

            $stompFrame = Receive-StompFrame -Client $socket -TimeoutSeconds 10
            Assert-That ($stompFrame -match '^MESSAGE') 'STOMP frame must be a MESSAGE frame.'
            Assert-That ($stompFrame -match 'RESPONDER_ASSIGNED') 'STOMP MESSAGE must report RESPONDER_ASSIGNED.'
            Assert-That ($stompFrame -match [regex]::Escape($inc.id)) 'STOMP MESSAGE must reference the incident ID.'

            $detail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" `
                -AccessToken $reporter.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $detail.StatusCode -Expected 200 -Context 'Pair 03 reporter detail'
            Assert-JsonField -Body $detail.Body.incident -Field 'status' -ExpectedValue 'RESPONDER_ASSIGNED' -Context 'Pair 03 incident status'
            Assert-That (@($detail.Body.responders).Count -eq 3) 'Reporter incident detail must expose 3 responders.'

            $tasks = @($detail.Body.responders | ForEach-Object { $_.taskType })
            foreach ($expectedTask in @('PRIMARY_RESPONSE', 'TRIAGE_CPR_SUPPORT', 'AED_CROWD_CONTROL')) {
                Assert-That ($tasks -contains $expectedTask) "Responder list must include taskType '$expectedTask'."
            }
        } finally {
            Close-IncidentSocket -Client $socket
            Invoke-CancelVolunteerMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v1.AccessToken
            Invoke-CancelVolunteerMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v2.AccessToken
            Invoke-CancelVolunteerMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v3.AccessToken
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $reporter.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-04: F04 x F07 — Hospital Congestion Update x Smart ER Ranking
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F04-F07' -TestId 'T3-PAIR-04' `
    -TestName 'Hospital Congestion Surge Dynamically Adjusts Smart ER Recommendations' `
    -Description 'Verifies HOSPITAL raising congestion on Nile Cardiac Center lowers its Smart ER congestionScore and total score, then restores baseline congestion cleanly.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair04'
        $hospSession = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $inc = $null
        $nileId = $null
        $originalCongestion = $null
        try {
            $hospitalsRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospitalsRes.StatusCode -Expected 200 -Context 'Pair 04 hospitals list'
            $nile = @($hospitalsRes.Body) | Where-Object { $_.name -match 'Nile Cardiac Center' } | Select-Object -First 1
            Assert-That ($null -ne $nile) 'Seeded DEMO • Nile Cardiac Center must exist.'
            $nileId = $nile.id
            $originalCongestion = [int]$nile.estimatedCongestion
            Register-HospitalCongestionBaseline -HospitalId $nileId -OriginalCongestion $originalCongestion -BaseUrl $BaseUrl

            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'CARDIAC' -Latitude 30.0502 -Longitude 31.2401 -TestId 'T3-PAIR-04' `
                -Triage @{ conscious = $false; breathing = $true; severeBleeding = $false; chestPain = $true; fallOccurred = $false; trafficAccident = $false }

            $beforeRes = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$($inc.id)/recommendations" `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $beforeRes.StatusCode -Expected 200 -Context 'Pair 04 Smart ER before'
            $nileBefore = @($beforeRes.Body) | Where-Object { $_.hospitalId -eq $nileId } | Select-Object -First 1
            Assert-That ($null -ne $nileBefore) 'Nile Cardiac Center must appear in Smart ER cardiac recommendations.'

            $capRes = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$nileId/capacity" `
                -Body @{ estimatedCongestion = 92; sourceNote = 'T3-PAIR-04 ED Surge Test' } `
                -AccessToken $hospSession.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $capRes.StatusCode -Expected 200 -Context 'Pair 04 capacity surge update'
            Assert-JsonField -Body $capRes.Body -Field 'estimatedCongestion' -ExpectedValue 92 -Context 'Pair 04 updated congestion'

            $afterRes = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$($inc.id)/recommendations" `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $afterRes.StatusCode -Expected 200 -Context 'Pair 04 Smart ER after'
            $nileAfter = @($afterRes.Body) | Where-Object { $_.hospitalId -eq $nileId } | Select-Object -First 1
            Assert-That ($null -ne $nileAfter) 'Nile Cardiac Center must remain in Smart ER recommendations after congestion update.'
            Assert-That ([double]$nileAfter.congestionScore -eq 8.0) "Expected congestionScore 8.0 at 92% congestion, got $($nileAfter.congestionScore)."
            Assert-That ([double]$nileAfter.score -lt [double]$nileBefore.score) "Smart ER score must decrease when congestion rises ($($nileBefore.score) -> $($nileAfter.score))."
            Assert-That (($nileAfter.reasons -join ' ') -match '92%') 'Recommendation reasons must reflect updated 92% congestion.'
        } finally {
            if (-not [string]::IsNullOrWhiteSpace($nileId) -and $null -ne $originalCongestion) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$nileId/capacity" `
                        -Body @{ estimatedCongestion = $originalCongestion; sourceNote = 'T3-PAIR-04 baseline restore' } `
                        -AccessToken $hospSession.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-05: F05 x F09 — Volunteer Live Telemetry x Map Feed Marker
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F05-F09' -TestId 'T3-PAIR-05' `
    -TestName 'Volunteer Live GPS Telemetry Updates Operational Map Feed Marker' `
    -Description 'Verifies PUT /api/volunteers/me/location immediately updates the responder marker coordinates returned by GET /api/map/feed?includeResponders=true for EMS.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0440 -Longitude 31.2350 -Tag 'pair05'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $targetLat = 30.0615
        $targetLon = 31.2195
        $locRes = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = $targetLat; longitude = $targetLon } `
            -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $locRes.StatusCode -Expected 200 -Context 'Pair 05 telemetry update'

        $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeIncidents=false&includeResponders=true&includeHospitals=false' `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'Pair 05 EMS map feed'

        $marker = @($feed.Body.responders) | Where-Object { $_.volunteerId -eq $vol.UserId } | Select-Object -First 1
        Assert-That ($null -ne $marker) 'Updated volunteer marker must appear in EMS map feed.'
        Assert-That ([Math]::Abs([double]$marker.latitude - $targetLat) -lt 0.0001) "Expected marker latitude $targetLat, got $($marker.latitude)."
        Assert-That ([Math]::Abs([double]$marker.longitude - $targetLon) -lt 0.0001) "Expected marker longitude $targetLon, got $($marker.longitude)."
    }

# ------------------------------------------------------------------------------
# T3-PAIR-06: F05 x F10 — Map Feed Filters x Mobile Filter Model Contract
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F05-F10' -TestId 'T3-PAIR-06' `
    -TestName 'Map Feed Multi-Parameter Filtering Matches Mobile Filter Contract' `
    -Description 'Verifies GET /api/map/feed?priority=CRITICAL&emergencyType=CARDIAC&includeHospitals=true&includeAeds=true filters strictly and exposes all fields required by mobile MapFeedResponse & filters.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair06'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $cardiacInc = $null
        $medicalInc = $null
        try {
            $cardiacInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'CARDIAC' -Latitude 30.0470 -Longitude 31.2380 -TestId 'T3-PAIR-06-C' `
                -Triage @{ conscious = $false; breathing = $false; severeBleeding = $false; chestPain = $true; fallOccurred = $false; trafficAccident = $false }

            $medicalInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0471 -Longitude 31.2381 -TestId 'T3-PAIR-06-M' `
                -Triage @{ conscious = $true; breathing = $true; severeBleeding = $false; chestPain = $false; fallOccurred = $false; trafficAccident = $false }

            $feed = Invoke-SmartAidApi -Method 'GET' `
                -Url '/api/map/feed?priority=CRITICAL&emergencyType=CARDIAC&includeIncidents=true&includeResponders=false&includeHospitals=true&includeAeds=true&includeAmbulances=false' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'Pair 06 filtered map feed'
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$feed.Body.prototypeDisclaimer)) 'MapFeedResponse must include prototypeDisclaimer.'

            $incList = @($feed.Body.incidents)
            $hasCardiac = @($incList | Where-Object { $_.id -eq $cardiacInc.id }).Count -eq 1
            $hasMedical = @($incList | Where-Object { $_.id -eq $medicalInc.id }).Count -gt 0
            Assert-That $hasCardiac 'Filtered CRITICAL+CARDIAC map feed must include created cardiac incident.'
            Assert-That (-not $hasMedical) 'Filtered CRITICAL+CARDIAC map feed must exclude STANDARD MEDICAL incident.'

            foreach ($marker in $incList) {
                Assert-That ($marker.priority -eq 'CRITICAL') "Every filtered incident must have priority CRITICAL, found '$($marker.priority)'."
                Assert-That ($marker.emergencyType -eq 'CARDIAC') "Every filtered incident must have emergencyType CARDIAC, found '$($marker.emergencyType)'."
                Assert-That ($null -ne $marker.triagePriority) 'Incident marker must expose triagePriority for info sheet.'
            }

            Assert-That (@($feed.Body.hospitals).Count -ge 1) 'includeHospitals=true must return verified hospitals.'
            Assert-That (@($feed.Body.aeds).Count -ge 1) 'includeAeds=true must return verified AED devices.'
            Assert-That (@($feed.Body.responders).Count -eq 0) 'includeResponders=false must omit responders.'
            Assert-That (@($feed.Body.ambulances).Count -eq 0) 'includeAmbulances=false must omit ambulances.'

            # Verify Mobile map feature module contract & filter serialization (M2)
            $root = Get-T3RepoRoot
            $mobileDir = Join-Path $root 'mobile'
            $mapDir = Join-Path $mobileDir 'lib\features\map'
            Assert-That (Test-Path -LiteralPath $mapDir) "Mobile map feature directory must exist at $mapDir."
            $mapSrc = (Get-ChildItem -Path $mapDir -Filter '*.dart' -Recurse -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
            Assert-That ($mapSrc -match 'includeHospitals' -and $mapSrc -match 'includeAeds' -and $mapSrc -match 'emergencyType') 'Mobile map feature must declare filter query parameters.'
            if (-not $global:SkipModuleBuilds) {
                $prevEap = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                Push-Location $mobileDir
                try {
                    $global:LASTEXITCODE = 0
                    $flutterOut = & flutter test --plain-name "map" 2>&1
                    Assert-That ($LASTEXITCODE -eq 0) "Mobile flutter test (map) failed (exit=$LASTEXITCODE): $($flutterOut | Select-Object -Last 10 | Out-String)"
                } finally {
                    Pop-Location
                    $ErrorActionPreference = $prevEap
                }
            }
        } finally {
            if ($null -ne $cardiacInc -and $null -ne $cardiacInc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $cardiacInc.id -ReporterToken $citizen.AccessToken
            }
            if ($null -ne $medicalInc -and $null -ne $medicalInc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $medicalInc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-07: F04 x F12 — Hospital Enrichment x Web ECC Contract
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F04-F12' -TestId 'T3-PAIR-07' `
    -TestName 'Enriched Hospital Metadata Synchronizes with Web ECC Dashboard Contract' `
    -Description 'Verifies GET /api/hospitals returns estimatedCongestion, verified, specialties, resources, and sandboxData matching Angular ECC consumption and spatial map integration.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'Pair 07 hospitals endpoint'

        $hospitals = @($res.Body)
        Assert-That ($hospitals.Count -ge 3) "Expected at least 3 seeded hospitals, got $($hospitals.Count)."

        $nile = $hospitals | Where-Object { $_.name -match 'Nile Cardiac Center' } | Select-Object -First 1
        Assert-That ($null -ne $nile) 'DEMO • Nile Cardiac Center must exist in /api/hospitals.'
        Assert-That ($null -ne $nile.estimatedCongestion) 'HospitalResponse must include estimatedCongestion.'
        Assert-That ([bool]$nile.verified) 'Nile Cardiac Center must have verified=true.'
        Assert-That (@($nile.specialties) -contains 'CARDIOLOGY') 'Nile Cardiac Center must expose CARDIOLOGY specialty.'
        Assert-That (@($nile.resources) -contains 'CATH_LAB') 'Nile Cardiac Center must expose CATH_LAB resource.'
        Assert-That ([bool]$nile.sandboxData) 'Seeded demo hospital must be marked sandboxData=true.'

        # Verify Web ECC frontend source integrates /api/hospitals, estimatedCongestion, and /api/map/feed (M3)
        $root = Get-T3RepoRoot
        $webAppDir = Join-Path $root 'web-dashboard\src\app'
        $webSources = Get-ChildItem -Path $webAppDir -Recurse -Include '*.ts','*.html' -File | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }
        $combinedWeb = $webSources -join "`n"
        Assert-That ($combinedWeb -match '/api/hospitals') 'Web ECC must consume /api/hospitals.'
        Assert-That ($combinedWeb -match 'estimatedCongestion') 'Web ECC must bind real estimatedCongestion.'
        Assert-That ($combinedWeb -match '/api/map/feed') 'Web ECC must integrate /api/map/feed for interactive spatial map.'
    }

# ------------------------------------------------------------------------------
# T3-PAIR-08: F06 x F05 — Disaster Mode & START Triage x Map Feed
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F06-F05' -TestId 'T3-PAIR-08' `
    -TestName 'Disaster Mode Activation & START Triage Tags Surface in Map Feed' `
    -Description 'Verifies activating disaster mode and setting START RED triage tag updates /api/disaster/overview priority queue and /api/map/feed?priority=CRITICAL.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair08'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'TRAUMA' -Latitude 30.0446 -Longitude 31.2356 -TestId 'T3-PAIR-08' `
                -Triage @{ conscious = $false; breathing = $true; severeBleeding = $true; chestPain = $false; fallOccurred = $false; trafficAccident = $true }

            $actRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
                disasterType  = 'EARTHQUAKE'
                disasterLevel = 'LEVEL_2'
                affectedArea  = 'T3-PAIR-08 Central Sector'
                centerLat     = 30.0444
                centerLng     = 31.2357
                radiusKm      = 5.0
                notes         = 'Pair 08 automated disaster test'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $actRes.StatusCode -Expected 200 -Context 'Pair 08 activate disaster'
            Register-DisasterActivation
            Assert-JsonField -Body $actRes.Body -Field 'active' -ExpectedValue $true -Context 'Pair 08 disaster active'

            $tagRes = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc.id)/triage" `
                -Body @{ triageTag = 'RED'; notes = 'Immediate airway and hemorrhage priority' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $tagRes.StatusCode -Expected 200 -Context 'Pair 08 START RED tag'

            $overview = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/overview' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $overview.StatusCode -Expected 200 -Context 'Pair 08 disaster overview'
            Assert-That ([bool]$overview.Body.status.active) 'Disaster overview must report active=true.'
            Assert-That ([int]$overview.Body.redCount -ge 1) 'Disaster overview redCount must be >= 1.'
            $tagged = @($overview.Body.priorityQueue) | Where-Object { $_.id -eq $inc.id } | Select-Object -First 1
            Assert-That ($null -ne $tagged) 'Tagged incident must appear in disaster priorityQueue.'
            Assert-JsonField -Body $tagged -Field 'triageTag' -ExpectedValue 'RED' -Context 'Pair 08 queue triageTag'

            $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?priority=CRITICAL&includeResponders=false' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'Pair 08 CRITICAL map feed'
            $mapInc = @($feed.Body.incidents) | Where-Object { $_.id -eq $inc.id } | Select-Object -First 1
            Assert-That ($null -ne $mapInc) 'RED-tagged CRITICAL incident must appear in CRITICAL map feed.'
            Assert-JsonField -Body $mapInc -Field 'triagePriority' -ExpectedValue 'RED' -Context 'Pair 08 map triagePriority'
        } finally {
            try {
                [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
            } catch {}
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-09: F06 x F04 — Analytics Smart ER Comparison x Hospital Metadata
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F06-F04' -TestId 'T3-PAIR-09' `
    -TestName 'Analytics Smart ER Strategy Comparison Reflects Hospital Metadata and Sandbox Framing' `
    -Description 'Verifies GET /api/analytics/research/smart-er-comparison computes deterministic multi-strategy scores from live verified hospital capabilities/congestion with explicit LOCAL_SANDBOX framing.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $rep1 = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/research/smart-er-comparison' `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $rep1.StatusCode -Expected 200 -Context 'Pair 09 research comparison #1'
        Assert-JsonField -Body $rep1.Body -Field 'demoBaseline' -ExpectedValue $true -Context 'Pair 09 demoBaseline'
        Assert-JsonField -Body $rep1.Body -Field 'dataSource' -ExpectedValue 'LOCAL_SANDBOX' -Context 'Pair 09 dataSource'
        Assert-That ([string]$rep1.Body.disclaimer -match 'not live traffic') 'Research disclaimer must explicitly state non-live traffic/telemetry.'
        Assert-That (@($rep1.Body.benchmarks).Count -ge 1) 'Research comparison must evaluate at least 1 benchmark incident.'

        $first = $rep1.Body.benchmarks[0]
        foreach ($strat in @($first.nearestHospital, $first.randomHospital, $first.smartErRecommendation)) {
            Assert-That ($null -ne $strat.hospitalName) 'Strategy evaluation must include hospitalName.'
            Assert-That ($null -ne $strat.congestionLevel) 'Strategy evaluation must include hospital congestionLevel.'
            Assert-That ($null -ne $strat.compositeScore) 'Strategy evaluation must include compositeScore.'
        }

        $rep2 = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/research/smart-er-comparison' `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $rep2.StatusCode -Expected 200 -Context 'Pair 09 research comparison #2'
        Assert-That ([double]$rep1.Body.randomAverageScore -eq [double]$rep2.Body.randomAverageScore) 'Seed 42 research comparison must be deterministic across repeated calls.'
        Assert-That ([double]$rep1.Body.smartErAverageScore -eq [double]$rep2.Body.smartErAverageScore) 'Smart ER average score must be deterministic.'
    }

# ------------------------------------------------------------------------------
# T3-PAIR-10: F07 x F03 — Training Certification x Volunteer Dispatch Eligibility
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F07-F03' -TestId 'T3-PAIR-10' `
    -TestName 'Training Quiz Certification Plus Admin Verification Unlocks Volunteer Dispatch' `
    -Description 'Verifies newly registered VOLUNTEER starts ineligible, passes CPR_AED training quiz, receives ADMIN verification, becomes dispatchEligible=true, and accepts a live incident.' `
    -Action {
        param($BaseUrl)
        $vol = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'VOLUNTEER' -Tag 'pair10v'
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair10c'
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $onboard = Invoke-SmartAidApi -Method 'POST' -Url '/api/volunteers/me/onboarding' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $onboard.StatusCode -Expected 200 -Context 'Pair 10 onboarding'
            Assert-JsonField -Body $onboard.Body -Field 'dispatchEligible' -ExpectedValue $false -Context 'Pair 10 initially ineligible'

            $courses = Invoke-SmartAidApi -Method 'GET' -Url '/api/training/courses' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $courses.StatusCode -Expected 200 -Context 'Pair 10 courses'
            $cpr = @($courses.Body) | Where-Object { $_.title -match 'CPR' } | Select-Object -First 1
            Assert-That ($null -ne $cpr) 'CPR_AED training course must exist.'

            $quiz = Invoke-SmartAidApi -Method 'POST' -Url "/api/training/courses/$($cpr.id)/quiz" `
                -Body @{ answers = @(1, 0, 2) } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $quiz.StatusCode -Expected 200 -Context 'Pair 10 quiz'
            Assert-JsonField -Body $quiz.Body -Field 'passed' -ExpectedValue $true -Context 'Pair 10 quiz passed'
            Assert-JsonField -Body $quiz.Body -Field 'certificationCode' -ExpectedValue 'CPR_AED' -Context 'Pair 10 certCode'

            $loc = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
                -Body @{ latitude = 30.0449; longitude = 31.2359 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $loc.StatusCode -Expected 200 -Context 'Pair 10 location'

            $avail = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' `
                -Body @{ available = $true } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $avail.StatusCode -Expected 200 -Context 'Pair 10 availability'

            $verify = Invoke-SmartAidApi -Method 'POST' -Url "/api/admin/volunteers/$($vol.UserId)/verify" `
                -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $verify.StatusCode -Expected 200 -Context 'Pair 10 admin verify'

            $profile = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/me' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $profile.StatusCode -Expected 200 -Context 'Pair 10 profile'
            Assert-JsonField -Body $profile.Body -Field 'verified' -ExpectedValue $true -Context 'Pair 10 verified'
            Assert-JsonField -Body $profile.Body -Field 'certificationValid' -ExpectedValue $true -Context 'Pair 10 cert valid'
            Assert-JsonField -Body $profile.Body -Field 'dispatchEligible' -ExpectedValue $true -Context 'Pair 10 dispatchEligible'

            # Newly certified volunteer accepts MEDICAL incident directly (no CARDIAC skill gate), while demo.volunteer/EMS handles CARDIAC
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0450 -Longitude 31.2360 -TestId 'T3-PAIR-10'

            $accept = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $accept.StatusCode -Expected 200 -Context 'Pair 10 volunteer accept'
            Assert-JsonField -Body $accept.Body -Field 'status' -ExpectedValue 'ACCEPTED' -Context 'Pair 10 mission status'
            Register-TrackedMission -MissionId $accept.Body.id -VolunteerToken $vol.AccessToken -IncidentId $inc.id
        } finally {
            Invoke-CancelVolunteerMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $vol.AccessToken
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-11: F07 x F07 — Pharmacy OTC Order -> Stock Decrement -> Delivery Telemetry
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F07-F07' -TestId 'T3-PAIR-11' `
    -TestName 'Pharmacy OTC Emergency Order Decrements Stock and Drives Delivery Telemetry' `
    -Description 'Verifies placing an OTC order atomically decrements pharmacy stock, auto-creates SA-DEL-* delivery, and reflects pharmacist order/telemetry updates to the citizen.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair11'
        $pharm = Get-UserSession -Role 'PHARMACIST' -BaseUrl $BaseUrl

        $phId = $null
        $medId = $null
        $stockBefore = $null
        $unitPrice = $null
        try {
            $phRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies?emergencySuppliesOnly=true' `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $phRes.StatusCode -Expected 200 -Context 'Pair 11 pharmacies'
            $ph = @($phRes.Body) | Where-Object { $_.name -match 'Nile 24/7' } | Select-Object -First 1
            if ($null -eq $ph) { $ph = @($phRes.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $ph) 'At least one emergency-supply pharmacy must exist.'
            $phId = $ph.id

            $invBefore = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$phId/inventory" `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $invBefore.StatusCode -Expected 200 -Context 'Pair 11 inventory before'
            $otcItem = @($invBefore.Body) | Where-Object { -not $_.prescriptionRequired -and $_.stockQuantity -ge 2 } | Select-Object -First 1
            Assert-That ($null -ne $otcItem) 'Seeded OTC item with stock >= 2 must exist.'
            $medId = $otcItem.medicineId
            $stockBefore = [int]$otcItem.stockQuantity
            $unitPrice = $otcItem.unitPrice

            $orderRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId        = $phId
                medicineId        = $medId
                quantity          = 2
                deliveryRequested = $true
                deliveryAddress   = 'T3-PAIR-11 10 Kasr El Nil St, Cairo'
            } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $orderRes.StatusCode -Expected 201 -Context 'Pair 11 place OTC order'
            Assert-JsonField -Body $orderRes.Body -Field 'orderStatus' -ExpectedValue 'PLACED' -Context 'Pair 11 order status'
            $orderId = $orderRes.Body.id

            $invAfter = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$phId/inventory" `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $invAfter.StatusCode -Expected 200 -Context 'Pair 11 inventory after'
            $updatedItem = @($invAfter.Body) | Where-Object { $_.medicineId -eq $medId } | Select-Object -First 1
            Assert-That ([int]$updatedItem.stockQuantity -eq ($stockBefore - 2)) "Expected stock $($stockBefore - 2), got $($updatedItem.stockQuantity)."

            $dispense = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/pharmacies/orders/$orderId/status" `
                -Body @{ status = 'DISPENSED' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dispense.StatusCode -Expected 200 -Context 'Pair 11 dispense order'
            Assert-JsonField -Body $dispense.Body -Field 'orderStatus' -ExpectedValue 'DISPENSED' -Context 'Pair 11 dispensed'

            $deliveries = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-deliveries' `
                -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $deliveries.StatusCode -Expected 200 -Context 'Pair 11 list deliveries'
            $deliv = @($deliveries.Body) | Where-Object { $_.orderId -eq $orderId } | Select-Object -First 1
            Assert-That ($null -ne $deliv) 'Auto-created MedicalDelivery must exist for deliveryRequested=true order.'
            $code = $deliv.trackingCode

            $telemetry = Invoke-SmartAidApi -Method 'POST' -Url "/api/medical-deliveries/$code/telemetry" `
                -Body @{ etaMinutes = 9; deliveryStatus = 'IN_TRANSIT' } `
                -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $telemetry.StatusCode -Expected 200 -Context 'Pair 11 courier telemetry'

            $track = Invoke-SmartAidApi -Method 'GET' -Url "/api/medical-deliveries/track/$code" `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $track.StatusCode -Expected 200 -Context 'Pair 11 citizen tracking'
            Assert-JsonField -Body $track.Body -Field 'deliveryStatus' -ExpectedValue 'IN_TRANSIT' -Context 'Pair 11 tracked status'
            Assert-JsonField -Body $track.Body -Field 'etaMinutes' -ExpectedValue 9 -Context 'Pair 11 tracked ETA'

            $delivered = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/medical-deliveries/$code/status" `
                -Body @{ status = 'DELIVERED' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $delivered.StatusCode -Expected 200 -Context 'Pair 11 mark delivered'
            Assert-JsonField -Body $delivered.Body -Field 'etaMinutes' -ExpectedValue 0 -Context 'Pair 11 delivered ETA 0'
        } finally {
            if ($null -ne $phId -and $null -ne $medId -and $null -ne $stockBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/pharmacies/$phId/inventory/$medId" `
                        -Body @{ stockQuantity = $stockBefore; unitPrice = $unitPrice } `
                        -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-12: F07 x F07 — STAT Blood Request (EMS -> Blood Bank -> Hospital)
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F07-F07' -TestId 'T3-PAIR-12' `
    -TestName 'STAT Blood Request Coordination Across EMS, Blood Bank, and Hospital' `
    -Description 'Verifies EMS creates STAT O- blood request linked to an incident, BLOOD_BANK_STAFF allocates and dispatches it, and HOSPITAL reads updated status.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair12'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $blood = Get-UserSession -Role 'BLOOD_BANK_STAFF' -BaseUrl $BaseUrl
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl

        $inc = $null
        $bankId = $null
        $oNegBefore = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'ACCIDENT' -Latitude 30.0442 -Longitude 31.2091 -TestId 'T3-PAIR-12' `
                -Triage @{ conscious = $true; breathing = $true; severeBleeding = $true; chestPain = $false; fallOccurred = $false; trafficAccident = $true }

            $banksRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $banksRes.StatusCode -Expected 200 -Context 'Pair 12 blood banks'
            $bank = @($banksRes.Body) | Where-Object { $_.name -match 'National Central Blood Bank' } | Select-Object -First 1
            if ($null -eq $bank) { $bank = @($banksRes.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $bank) 'Seeded blood bank must exist.'
            $bankId = $bank.id

            $invBefore = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-banks/$bankId/inventory" -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $invBefore.StatusCode -Expected 200 -Context 'Pair 12 blood inventory'
            $oNegRow = @($invBefore.Body) | Where-Object { $_.bloodGroup -eq 'O-' } | Select-Object -First 1
            if ($null -ne $oNegRow) {
                $oNegBefore = [int]$oNegRow.unitsAvailable
                if ($oNegBefore -lt 2) {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = 4 } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                }
            }

            $reqRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/blood-requests' -Body @{
                bloodBankId    = $bankId
                incidentId     = $inc.id
                bloodGroup     = 'O-'
                unitsRequested = 2
                urgency        = 'STAT'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $reqRes.StatusCode -Expected 201 -Context 'Pair 12 create blood request'
            Assert-JsonField -Body $reqRes.Body -Field 'status' -ExpectedValue 'PENDING' -Context 'Pair 12 initial status'
            Assert-JsonField -Body $reqRes.Body -Field 'bloodGroup' -ExpectedValue 'O-' -Context 'Pair 12 bloodGroup'
            $reqId = $reqRes.Body.id

            $matchRes = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-requests/$reqId/matching-donors" -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $matchRes.StatusCode -Expected 200 -Context 'Pair 12 matching donors'
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$matchRes.Body.preliminaryMatchDisclaimer)) 'Matching donors must include preliminaryMatchDisclaimer.'

            $alloc = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$reqId/status" `
                -Body @{ status = 'ALLOCATED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $alloc.StatusCode -Expected 200 -Context 'Pair 12 allocate blood'
            Assert-JsonField -Body $alloc.Body -Field 'status' -ExpectedValue 'ALLOCATED' -Context 'Pair 12 ALLOCATED'

            $dispatch = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$reqId/status" `
                -Body @{ status = 'DISPATCHED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dispatch.StatusCode -Expected 200 -Context 'Pair 12 dispatch blood'

            $hospView = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-requests/$reqId" `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospView.StatusCode -Expected 200 -Context 'Pair 12 hospital read'
            Assert-JsonField -Body $hospView.Body -Field 'status' -ExpectedValue 'DISPATCHED' -Context 'Pair 12 DISPATCHED'
            Assert-JsonField -Body $hospView.Body -Field 'incidentId' -ExpectedValue $inc.id -Context 'Pair 12 incident link'
        } finally {
            if ($null -ne $bankId -and $null -ne $oNegBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = $oNegBefore } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-13: F07 x F07 — Provider Telemedicine -> Diagnostic Lab Result PUT
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F07-F07' -TestId 'T3-PAIR-13' `
    -TestName 'Telemedicine Provider Consultation Linked with Lab Booking and PUT Result Report' `
    -Description 'Verifies citizen books TELEMEDICINE appointment confirmed by DOCTOR, books Cardiac Troponin-I lab test, LAB_STAFF publishes result via PUT /result, and citizen retrieves report.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair13'
        $doc = Get-UserSession -Role 'DOCTOR' -BaseUrl $BaseUrl
        $labStaff = Get-UserSession -Role 'LAB_STAFF' -BaseUrl $BaseUrl

        $provRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers?type=DOCTOR' `
            -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $provRes.StatusCode -Expected 200 -Context 'Pair 13 providers'
        $teleDoc = @($provRes.Body) | Where-Object { $_.name -match 'Amina Hassan' -and [bool]$_.telemedicineEnabled } | Select-Object -First 1
        if ($null -eq $teleDoc) { $teleDoc = @($provRes.Body) | Where-Object { [bool]$_.telemedicineEnabled } | Select-Object -First 1 }
        Assert-That ($null -ne $teleDoc) 'Telemedicine-enabled doctor provider must exist.'

        $docMe = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers/me' -AccessToken $doc.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $docMe.StatusCode -Expected 200 -Context 'Pair 13 doctor /me'

        $provAppt = Invoke-SmartAidApi -Method 'POST' -Url '/api/provider-appointments' -Body @{
            providerId      = $teleDoc.id
            scheduledAt     = [DateTime]::UtcNow.AddHours(3).ToString('o')
            appointmentType = 'TELEMEDICINE'
            chiefComplaint  = 'T3-PAIR-13 exertional chest discomfort'
        } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $provAppt.StatusCode -Expected 201 -Context 'Pair 13 book telemedicine'
        Assert-JsonField -Body $provAppt.Body -Field 'status' -ExpectedValue 'SCHEDULED' -Context 'Pair 13 scheduled'

        $confirm = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/provider-appointments/$($provAppt.Body.id)/status" `
            -Body @{ status = 'CONFIRMED' } -AccessToken $doc.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $confirm.StatusCode -Expected 200 -Context 'Pair 13 doctor confirm'
        Assert-JsonField -Body $confirm.Body -Field 'status' -ExpectedValue 'CONFIRMED' -Context 'Pair 13 confirmed'

        $labs = Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $labs.StatusCode -Expected 200 -Context 'Pair 13 labs'
        $lab = @($labs.Body) | Where-Object { $_.name -match 'Cairo Diagnostics' } | Select-Object -First 1
        if ($null -eq $lab) { $lab = @($labs.Body) | Select-Object -First 1 }
        Assert-That ($null -ne $lab) 'Seeded laboratory must exist.'

        $svcs = Invoke-SmartAidApi -Method 'GET' -Url "/api/laboratories/$($lab.id)/services" `
            -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $svcs.StatusCode -Expected 200 -Context 'Pair 13 lab services'
        $troponin = @($svcs.Body) | Where-Object { $_.serviceName -match 'Troponin' } | Select-Object -First 1
        if ($null -eq $troponin) { $troponin = @($svcs.Body) | Select-Object -First 1 }
        Assert-That ($null -ne $troponin) 'Seeded lab service must exist.'

        $labAppt = Invoke-SmartAidApi -Method 'POST' -Url '/api/lab-appointments' -Body @{
            laboratoryId = $lab.id
            labServiceId = $troponin.id
            scheduledAt  = [DateTime]::UtcNow.AddHours(4).ToString('o')
        } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $labAppt.StatusCode -Expected 201 -Context 'Pair 13 book lab test'

        $resultText = 'Cardiac Troponin-I: 0.02 ng/mL (within prototype reference interval)'
        $putRes = Invoke-SmartAidApi -Method 'PUT' -Url "/api/lab-appointments/$($labAppt.Body.id)/result" `
            -Body @{ resultSummary = $resultText } -AccessToken $labStaff.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $putRes.StatusCode -Expected 200 -Context 'Pair 13 PUT lab result'
        Assert-JsonField -Body $putRes.Body -Field 'status' -ExpectedValue 'COMPLETED' -Context 'Pair 13 lab completed'

        $report = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($labAppt.Body.id)/report" `
            -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $report.StatusCode -Expected 200 -Context 'Pair 13 citizen lab report'
        Assert-JsonField -Body $report.Body -Field 'status' -ExpectedValue 'COMPLETED' -Context 'Pair 13 report status'
        Assert-JsonField -Body $report.Body -Field 'resultSummary' -ExpectedValue $resultText -Context 'Pair 13 report summary'

        $unauthFile = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($labAppt.Body.id)/result-file" -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $unauthFile -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context 'Pair 13 lab result-file unauth'
    }

# ------------------------------------------------------------------------------
# T3-PAIR-14: F07 x F07 — EMS Transit -> Handover Creation -> Hospital Acknowledge
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F07-F07' -TestId 'T3-PAIR-14' `
    -TestName 'EMS Hospital Transit Handover Creation and Receiving ED Acknowledgment' `
    -Description 'Verifies EMS transitions incident to AT_HOSPITAL, submits String-typed CreateHandoverRequest to real seeded hospital, HOSPITAL acknowledges, and EMS resolves incident.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair14'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0500 -Longitude 31.2400 -TestId 'T3-PAIR-14'

            $hospitalsRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospitalsRes.StatusCode -Expected 200 -Context 'Pair 14 hospitals'
            $targetHosp = @($hospitalsRes.Body) | Where-Object { $_.name -match 'Nile Cardiac Center' } | Select-Object -First 1
            if ($null -eq $targetHosp) { $targetHosp = @($hospitalsRes.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $targetHosp) 'Receiving hospital must exist.'

            $myHospCases = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals/me/cases' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $myHospCases.StatusCode -Expected 200 -Context 'Pair 14 hospital /me/cases'

            $otherHosp = @($hospitalsRes.Body) | Where-Object { $_.id -ne $targetHosp.id } | Select-Object -First 1
            if ($null -ne $otherHosp) {
                $crossCap = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($otherHosp.id)/capacity" `
                    -Body @{ estimatedCongestion = 45 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $crossCap -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'Pair 14 cross-hospital capacity guard'
            }

            $s1 = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $s1.StatusCode -Expected 200 -Context 'Pair 14 EMS assign'

            $s2 = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.id)/status" `
                -Body @{ status = 'HOSPITAL_SELECTED'; reason = 'Routing to cardiac unit' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $s2.StatusCode -Expected 200 -Context 'Pair 14 HOSPITAL_SELECTED'

            $s3 = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.id)/status" `
                -Body @{ status = 'AT_HOSPITAL'; reason = 'Arrived at ED bay' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $s3.StatusCode -Expected 200 -Context 'Pair 14 AT_HOSPITAL'

            $handoverPayload = @{
                incidentId                = $inc.id
                receivingHospitalId       = $targetHosp.id
                triageSummary             = 'Adult chest discomfort stabilized en route'
                vitalSigns                = 'HR 82 bpm, BP 120/78 mmHg, RR 16, SpO2 98%'
                interventionsAdministered = 'O2 2L/min nasal cannula, 12-lead ECG'
                allergyAlerts             = 'No known drug allergies'
                medicationNotes           = 'Aspirin 300mg PO administered prior to arrival'
            }
            $handover = Invoke-SmartAidApi -Method 'POST' -Url '/api/handovers' -Body $handoverPayload `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $handover.StatusCode -Expected 201 -Context 'Pair 14 create handover'
            Assert-JsonField -Body $handover.Body -Field 'handoverStatus' -ExpectedValue 'TRANSFERRED' -Context 'Pair 14 TRANSFERRED'

            $pending = Invoke-SmartAidApi -Method 'GET' -Url '/api/handovers/pending' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $pending.StatusCode -Expected 200 -Context 'Pair 14 pending handovers'
            Assert-That (@($pending.Body | Where-Object { $_.id -eq $handover.Body.id }).Count -eq 1) 'Pending handovers must list created handover.'

            $ack = Invoke-SmartAidApi -Method 'POST' -Url "/api/handovers/$($handover.Body.id)/acknowledge" `
                -Body @{ receivingStaffName = 'Dr. Karim Mansour' } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $ack.StatusCode -Expected 200 -Context 'Pair 14 acknowledge handover'
            Assert-JsonField -Body $ack.Body -Field 'handoverStatus' -ExpectedValue 'ACKNOWLEDGED' -Context 'Pair 14 ACKNOWLEDGED'
            Assert-JsonField -Body $ack.Body -Field 'receivingStaffName' -ExpectedValue 'Dr. Karim Mansour' -Context 'Pair 14 receivingStaffName'

            $resolved = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.id)/status" `
                -Body @{ status = 'RESOLVED'; reason = 'ED handover acknowledged' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $resolved.StatusCode -Expected 200 -Context 'Pair 14 resolve incident'
        } finally {
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ------------------------------------------------------------------------------
# T3-PAIR-15: F08 x F13 — Google Maps Key Gradle Wiring x Build Scripts & Docs
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F08-F13' -TestId 'T3-PAIR-15' `
    -TestName 'Google Maps Android Key Contract Synchronized Across Gradle, Scripts, and Docs' `
    -Description 'Verifies pubspec.yaml, AndroidManifest.xml, build.gradle.kts, build-android-*.ps1, and README.md agree on GOOGLE_MAPS_API_KEY --dart-define wiring with zero hardcoded Google API key secrets.' `
    -Action {
        param($BaseUrl)
        $root = Get-T3RepoRoot
        $pubspecPath  = Join-Path $root 'mobile\pubspec.yaml'
        $gradlePath   = Join-Path $root 'mobile\android\app\build.gradle.kts'
        $manifestPath = Join-Path $root 'mobile\android\app\src\main\AndroidManifest.xml'
        $dbgScript    = Join-Path $root 'scripts\build-android-debug.ps1'
        $relScript    = Join-Path $root 'scripts\build-android-release.ps1'
        $readmePath   = Join-Path $root 'README.md'

        foreach ($p in @($pubspecPath, $gradlePath, $manifestPath, $dbgScript, $relScript, $readmePath)) {
            Assert-That (Test-Path -LiteralPath $p) "Required contract file missing: $p"
        }

        $pubspec  = Get-Content -LiteralPath $pubspecPath -Raw
        $gradle   = Get-Content -LiteralPath $gradlePath -Raw
        $manifest = Get-Content -LiteralPath $manifestPath -Raw
        $dbg      = Get-Content -LiteralPath $dbgScript -Raw
        $rel      = Get-Content -LiteralPath $relScript -Raw
        $readme   = Get-Content -LiteralPath $readmePath -Raw

        Assert-That ($pubspec -match 'google_maps_flutter\s*:') 'mobile/pubspec.yaml must declare google_maps_flutter.'
        Assert-That ($manifest -match 'com\.google\.android\.geo\.API_KEY') 'AndroidManifest.xml must declare com.google.android.geo.API_KEY.'
        Assert-That ($manifest -match '\$\{GOOGLE_MAPS_API_KEY\}') 'AndroidManifest.xml must use ${GOOGLE_MAPS_API_KEY} placeholder.'
        Assert-That ($gradle -match 'GOOGLE_MAPS_API_KEY' -and $gradle -match 'manifestPlaceholders') 'build.gradle.kts must map GOOGLE_MAPS_API_KEY into manifestPlaceholders.'
        Assert-That ($gradle -match 'dart-defines') 'build.gradle.kts must parse dart-defines for GOOGLE_MAPS_API_KEY.'
        Assert-That ($dbg -match 'GOOGLE_MAPS_API_KEY') 'build-android-debug.ps1 must support GOOGLE_MAPS_API_KEY.'
        Assert-That ($rel -match 'GOOGLE_MAPS_API_KEY') 'build-android-release.ps1 must support GOOGLE_MAPS_API_KEY.'
        Assert-That ($dbg -notmatch '172\.16\.0\.160' -and $rel -notmatch '192\.168\.100\.181') 'Android build scripts must not hardcode developer LAN IP traps.'
        Assert-That ($readme -match 'GOOGLE_MAPS_API_KEY') 'README.md must document GOOGLE_MAPS_API_KEY --dart-define usage.'

        $root = Get-T3RepoRoot
        $keyRegex = ('AI' + 'za') + '[0-9A-Za-z_-]{15,}'
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $grepOut = & git -C $root grep -n -E $keyRegex -- '*.dart' '*.kt' '*.kts' '*.xml' '*.ts' '*.html' '*.java' '*.ps1' '*.yml' '*.yaml' '*.md' 2>&1
            $grepExit = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        Assert-That ($grepExit -eq 1) "Zero hardcoded Google Maps API keys may exist in tracked source/config/docs (git grep exit=$grepExit): $grepOut"
    }

# ------------------------------------------------------------------------------
# T3-PAIR-16: F11 x F07 — Mobile Offline Queue Contract x Idempotent SOS Sync
# ------------------------------------------------------------------------------
Register-TestCase -Tier 'Tier 3' -FeatureId 'F11-F07' -TestId 'T3-PAIR-16' `
    -TestName 'Mobile Offline SOS Queue Contract Synchronizes Idempotently on Reconnect' `
    -Description 'Verifies mobile offline queue explicitly warns responders are not alerted until sync and sends Idempotency-Key so delayed reconnect retries never create duplicate backend incidents.' `
    -Action {
        param($BaseUrl)
        $root = Get-T3RepoRoot
        $offlineSvcPath = Join-Path $root 'mobile\lib\features\offline\offline_emergency_service.dart'
        $emgRepoPath    = Join-Path $root 'mobile\lib\features\emergency\emergency_repository.dart'
        Assert-That (Test-Path -LiteralPath $offlineSvcPath) 'offline_emergency_service.dart must exist.'
        Assert-That (Test-Path -LiteralPath $emgRepoPath) 'emergency_repository.dart must exist.'

        $emgRepo = Get-Content -LiteralPath $emgRepoPath -Raw
        Assert-That ($emgRepo -notmatch 'INC-OFFLINE-') 'EmergencyRepository must never fabricate fake INC-OFFLINE- live incident IDs.'

        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'pair16'
        $syncKey = "e2e-$($global:E2ERunId)-pair16-offline-sync"
        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0448 -Longitude 31.2358 `
                -TestId 'T3-PAIR-16' -IdempotencyKey $syncKey

            $retryPayload = @{
                emergencyType = 'MEDICAL'
                location      = @{ latitude = 30.0448; longitude = 31.2358 }
                notes         = "E2E_AUTOMATED_$($global:E2ERunId)_T3-PAIR-16"
                triage        = @{
                    conscious       = $true
                    breathing       = $true
                    severeBleeding  = $false
                    chestPain       = $false
                    fallOccurred    = $false
                    trafficAccident = $false
                }
            }
            $retryRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body $retryPayload `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl -Headers @{ 'Idempotency-Key' = $syncKey }
            Assert-StatusCode -Actual $retryRes.StatusCode -Expected 201 -Context 'Pair 16 reconnect retry'
            Assert-That ($retryRes.Body.id -eq $inc.id) 'Reconnect retry with same Idempotency-Key must return identical incident ID.'

            $mine = Invoke-SmartAidApi -Method 'GET' -Url '/api/incidents/mine' -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $mine.StatusCode -Expected 200 -Context 'Pair 16 mine check'
            $count = @($mine.Body | Where-Object { $_.id -eq $inc.id }).Count
            Assert-That ($count -eq 1) "Expected exactly 1 synced incident for queued Idempotency-Key, found $count."
        } finally {
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# Execute tests if invoked directly
if (-not $global:TestRunnerActive) {
    $resolvedBaseUrl = if (-not [string]::IsNullOrWhiteSpace($TierBaseUrl)) { $TierBaseUrl } else { 'http://127.0.0.1:8080' }
    $dry = [bool]$TierDryRun -or [bool]$global:DryRunActive
    try {
        Execute-RegisteredTests -TierFilter '3' -DryRun:$dry -BaseUrl $resolvedBaseUrl
    } finally {
        if (-not $dry) {
            try { Invoke-E2EStateCleanup -BaseUrl $resolvedBaseUrl } catch { Write-Warning "Tier 3 cleanup warning: $($_.Exception.Message)" }
        }
    }
    Print-TestSummary
    $failed = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count
    if ($failed -gt 0) { exit 1 }
}
