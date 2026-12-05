# ==============================================================================
# Smart Aid Platform — E2E Test Suite: Tier 4 Real-World Scenarios (8 Scenarios)
# 8 Multi-Persona End-to-End Application Workloads (T4-SCEN-01 through T4-SCEN-08)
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

function Get-T4RepoRoot {
    if (-not [string]::IsNullOrWhiteSpace($global:SmartAidRepoRoot) -and (Test-Path -LiteralPath $global:SmartAidRepoRoot)) {
        return $global:SmartAidRepoRoot
    }
    return $script:RepoRoot
}

function Invoke-CancelScenarioIncidentBestEffort {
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
                    -Body @{ status = $target; reason = 'Tier 4 per-scenario cleanup' } `
                    -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
                return
            }
        }
    } catch {}

    if (-not [string]::IsNullOrWhiteSpace($ReporterToken)) {
        try {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$IncidentId/status" `
                -Body @{ status = 'CANCELLED'; reason = 'Tier 4 per-scenario cleanup' } `
                -AccessToken $ReporterToken -BaseUrl $BaseUrl)
        } catch {}
    }
}

function Invoke-CancelScenarioMissionBestEffort {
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

# ==============================================================================
# T4-SCEN-01: Out-of-Hospital Cardiac Arrest (OHCA) + AED + 3-Responder Smart Dispatch
#             + Smart ER Congestion Re-routing + STOMP + Handover + Resolution
# Exercises: F01, F03, F04, F05, F07, F09
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F03-F04' -TestId 'T4-SCEN-01' `
    -TestName 'OHCA Cardiac Arrest Multi-Responder Dispatch, Smart ER Re-Routing, STOMP & Handover' `
    -Description 'Exercises F01,F03,F04,F05,F07,F09: Medical profile -> STOMP subscribe -> Cardiac SOS -> AED query -> 3-responder EMS dispatch + 4th blocked 409 -> Congestion surge Smart ER check -> Transit -> Handover & Ack -> Resolved.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen01c'
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2355 -Tag 'scen01v1'
        $v2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0455 -Longitude 31.2365 -Tag 'scen01v2'
        $v3 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0465 -Longitude 31.2375 -Tag 'scen01v3'
        $v4 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0475 -Longitude 31.2385 -Tag 'scen01v4'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl

        $inc = $null
        $socket = $null
        $nileId = $null
        $originalCongestion = $null
        try {
            # 1. Citizen updates medical profile
            $profRes = Invoke-SmartAidApi -Method 'PUT' -Url '/api/medical-profile' -Body @{
                bloodType      = 'O-'
                allergies      = 'Penicillin allergy'
                medications    = 'Aspirin 81mg daily'
                emergencyNotes = 'Prior cardiac stent 2024'
                sharingConsent = $true
            } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $profRes.StatusCode -Expected 200 -Context 'SCEN-01 medical profile'

            # 2. Trigger CARDIAC SOS with explicit Idempotency-Key & critical triage
            $idemKey = "e2e-$($global:E2ERunId)-scen01-ohca"
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'CARDIAC' -Latitude 30.0450 -Longitude 31.2360 `
                -TestId 'T4-SCEN-01' -IdempotencyKey $idemKey -Triage @{
                    conscious       = $false
                    breathing       = $false
                    severeBleeding  = $false
                    chestPain       = $true
                    fallOccurred    = $false
                    trafficAccident = $false
                }
            Assert-JsonField -Body $inc -Field 'priority' -ExpectedValue 'CRITICAL' -Context 'SCEN-01 priority'
            Assert-JsonField -Body $inc -Field 'status' -ExpectedValue 'SEARCHING' -Context 'SCEN-01 status'

            # 3. Verify EMERGENCY_ALERT notification generated
            $notifs = Invoke-SmartAidApi -Method 'GET' -Url '/api/notifications' -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $notifs.StatusCode -Expected 200 -Context 'SCEN-01 notifications'
            Assert-That (@($notifs.Body | Where-Object { $_.type -eq 'EMERGENCY_ALERT' }).Count -ge 1) 'Citizen must receive EMERGENCY_ALERT notification.'

            # 4. Open STOMP WebSocket subscription
            $socket = Open-IncidentSocket -AccessToken $citizen.AccessToken -IncidentId $inc.id -BaseUrl $BaseUrl

            # 5. Query nearby AEDs + EMS Smart Dispatch + Map Feed
            $aeds = Invoke-SmartAidApi -Method 'GET' -Url '/api/aed-devices/nearby?lat=30.0450&lng=31.2360&radiusMeters=5000' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $aeds.StatusCode -Expected 200 -Context 'SCEN-01 nearby AEDs'
            Assert-That (@($aeds.Body).Count -ge 1) 'At least one nearby AED must be returned.'

            $dispatchRecs = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-dispatch/incidents/$($inc.id)/recommendations" `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dispatchRecs.StatusCode -Expected 200 -Context 'SCEN-01 smart dispatch'

            $mapFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeIncidents=true&includeResponders=true&includeAeds=true' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $mapFeed.StatusCode -Expected 200 -Context 'SCEN-01 EMS map feed'
            Assert-That (@($mapFeed.Body.incidents | Where-Object { $_.id -eq $inc.id }).Count -eq 1) 'Map feed must show OHCA incident.'

            # 6. EMS assigns 3 responders (PRIMARY_RESPONSE, TRIAGE_CPR_SUPPORT, AED_CROWD_CONTROL)
            $assignRes = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign-responders" -Body @{
                responders = @(
                    @{ volunteerId = $v1.UserId; taskType = 'PRIMARY_RESPONSE'; taskNotes = 'Lead chest compressions' },
                    @{ volunteerId = $v2.UserId; taskType = 'TRIAGE_CPR_SUPPORT'; taskNotes = 'Bag-valve-mask support' },
                    @{ volunteerId = $v3.UserId; taskType = 'AED_CROWD_CONTROL'; taskNotes = 'Retrieve Tahrir AED #2' }
                )
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $assignRes.StatusCode -Expected 200 -Context 'SCEN-01 assign 3 responders'
            Assert-That (@($assignRes.Body.responders).Count -eq 3) 'Exactly 3 responders must be assigned.'

            # 7. STOMP receives RESPONDER_ASSIGNED broadcast
            $stompMsg = Receive-StompFrame -Client $socket -TimeoutSeconds 10
            Assert-That ($stompMsg -match '^MESSAGE' -and $stompMsg -match 'RESPONDER_ASSIGNED') 'STOMP subscriber must receive RESPONDER_ASSIGNED frame.'

            # 8. 4th responder blocked with 409 MAX_RESPONDERS_ASSIGNED
            $fourth = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" `
                -AccessToken $v4.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $fourth -ExpectedStatus 409 -ExpectedCode 'MAX_RESPONDERS_ASSIGNED' -Context 'SCEN-01 4th responder cap'

            # 9. Reporter sees 3 responders in GET /api/incidents/{id}
            $repDetail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $repDetail.StatusCode -Expected 200 -Context 'SCEN-01 reporter incident detail'
            Assert-That (@($repDetail.Body.responders).Count -eq 3) 'Reporter incident detail must expose all 3 responders.'

            # 10. HOSPITAL updates Nile Cardiac Center congestion to 90% and EMS observes Smart ER impact
            $hospitalsRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospitalsRes.StatusCode -Expected 200 -Context 'SCEN-01 hospitals list'
            $nile = @($hospitalsRes.Body) | Where-Object { $_.name -match 'Nile Cardiac Center' } | Select-Object -First 1
            Assert-That ($null -ne $nile) 'Seeded Nile Cardiac Center must exist.'
            $nileId = $nile.id
            $originalCongestion = [int]$nile.estimatedCongestion
            Register-HospitalCongestionBaseline -HospitalId $nileId -OriginalCongestion $originalCongestion -BaseUrl $BaseUrl

            $capUpdate = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$nileId/capacity" `
                -Body @{ estimatedCongestion = 90; sourceNote = 'T4-SCEN-01 cardiac bay surge' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $capUpdate.StatusCode -Expected 200 -Context 'SCEN-01 hospital congestion 90%'

            $erRecs = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$($inc.id)/recommendations" `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $erRecs.StatusCode -Expected 200 -Context 'SCEN-01 Smart ER'
            $nileRec = @($erRecs.Body) | Where-Object { $_.hospitalId -eq $nileId } | Select-Object -First 1
            Assert-That ($null -ne $nileRec) 'Nile Cardiac Center must appear in Smart ER recommendations.'
            Assert-That ([double]$nileRec.congestionScore -eq 10.0) "Expected congestionScore 10.0 at 90% congestion, got $($nileRec.congestionScore)."
            $selectedHospId = (@($erRecs.Body) | Select-Object -First 1).hospitalId

            # 11. EMS transitions: EMS_ASSIGNED -> AMBULANCE_ASSIGNED -> IN_TRANSIT -> HOSPITAL_SELECTED -> AT_HOSPITAL
            $eAssign = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $eAssign.StatusCode -Expected 200 -Context 'SCEN-01 EMS_ASSIGNED'

            foreach ($nextSt in @('AMBULANCE_ASSIGNED', 'IN_TRANSIT', 'HOSPITAL_SELECTED', 'AT_HOSPITAL')) {
                $step = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.id)/status" `
                    -Body @{ status = $nextSt; reason = "SCEN-01 progression to $nextSt" } `
                    -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
                Assert-StatusCode -Actual $step.StatusCode -Expected 200 -Context "SCEN-01 transition $nextSt"
            }

            # 12. Handover create + Hospital acknowledge + Resolved
            $handover = Invoke-SmartAidApi -Method 'POST' -Url '/api/handovers' -Body @{
                incidentId                = $inc.id
                receivingHospitalId       = $selectedHospId
                triageSummary             = 'ROSC achieved after bystander CPR and 1 AED shock'
                vitalSigns                = 'HR 94 bpm, BP 108/68 mmHg, SpO2 97%'
                interventionsAdministered = 'Bystander CPR, AED 1x200J, O2 NRB 15L/min'
                allergyAlerts             = 'Penicillin allergy'
                medicationNotes           = 'Daily Aspirin 81mg'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $handover.StatusCode -Expected 201 -Context 'SCEN-01 handover'

            $ack = Invoke-SmartAidApi -Method 'POST' -Url "/api/handovers/$($handover.Body.id)/acknowledge" `
                -Body @{ receivingStaffName = 'Dr. Salma Nabil' } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $ack.StatusCode -Expected 200 -Context 'SCEN-01 handover ack'
            Assert-JsonField -Body $ack.Body -Field 'handoverStatus' -ExpectedValue 'ACKNOWLEDGED' -Context 'SCEN-01 acknowledged'

            $resolved = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.id)/status" `
                -Body @{ status = 'RESOLVED'; reason = 'Patient admitted to Cath Lab' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $resolved.StatusCode -Expected 200 -Context 'SCEN-01 resolved'

            $finalDetail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $finalDetail.StatusCode -Expected 200 -Context 'SCEN-01 final timeline'
            $statuses = @($finalDetail.Body.timeline | ForEach-Object { $_.status })
            Assert-That ($statuses -contains 'RESOLVED' -and $statuses -contains 'AT_HOSPITAL' -and $statuses -contains 'RESPONDER_ASSIGNED') 'Timeline must preserve full operational lifecycle.'

            $audit = Invoke-SmartAidApi -Method 'GET' -Url '/api/admin/audit-logs' -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $audit.StatusCode -Expected 200 -Context 'SCEN-01 audit logs'
            Assert-That (@($audit.Body).Count -ge 1) 'Admin audit logs must record OHCA workflow events.'
        } finally {
            Close-IncidentSocket -Client $socket
            if (-not [string]::IsNullOrWhiteSpace($nileId) -and $null -ne $originalCongestion) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$nileId/capacity" `
                        -Body @{ estimatedCongestion = $originalCongestion; sourceNote = 'SCEN-01 restore' } `
                        -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v1.AccessToken
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v2.AccessToken
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v3.AccessToken
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $v4.AccessToken
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-02: Mass-Casualty Disaster Activation + START Triage Tags
#             + Spatial Map Filtering + STAT Blood Request
# Exercises: F01, F05, F06, F07
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F06-F05' -TestId 'T4-SCEN-02' `
    -TestName 'Mass-Casualty Disaster Mode, START Triage Queue, Spatial Map & STAT Blood Dispatch' `
    -Description 'Exercises F01,F05,F06,F07: EMS activates disaster mode -> 2 citizens submit ACCIDENT & TRAUMA -> START RED/YELLOW tagging -> disaster overview priority sorting -> map feed -> STAT O- blood dispatch -> deactivate.' `
    -Action {
        param($BaseUrl)
        $c1 = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen02a'
        $c2 = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen02b'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0450 -Longitude 31.2350 -Tag 'scen02v'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $blood = Get-UserSession -Role 'BLOOD_BANK_STAFF' -BaseUrl $BaseUrl

        $inc1 = $null
        $inc2 = $null
        $bankId = $null
        $oNegBefore = $null
        try {
            $act = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
                disasterType  = 'MULTI_VEHICLE_COLLISION'
                disasterLevel = 'LEVEL_3'
                affectedArea  = 'T4-SCEN-02 Ring Road Interchange'
                centerLat     = 30.0450
                centerLng     = 31.2350
                radiusKm      = 10.0
                notes         = 'Mass casualty simulation'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $act.StatusCode -Expected 200 -Context 'SCEN-02 activate disaster'
            Register-DisasterActivation
            Assert-JsonField -Body $act.Body -Field 'active' -ExpectedValue $true -Context 'SCEN-02 active'

            $inc1 = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $c1.AccessToken `
                -EmergencyType 'ACCIDENT' -Latitude 30.0452 -Longitude 31.2352 -TestId 'T4-SCEN-02-A' `
                -Triage @{ conscious = $true; breathing = $true; severeBleeding = $true; chestPain = $false; fallOccurred = $false; trafficAccident = $true }

            $inc2 = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $c2.AccessToken `
                -EmergencyType 'TRAUMA' -Latitude 30.0458 -Longitude 31.2358 -TestId 'T4-SCEN-02-B' `
                -Triage @{ conscious = $true; breathing = $true; severeBleeding = $false; chestPain = $false; fallOccurred = $true; trafficAccident = $false }

            $tagRed = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc1.id)/triage" `
                -Body @{ triageTag = 'RED'; notes = 'Arterial bleed tourniquet' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $tagRed.StatusCode -Expected 200 -Context 'SCEN-02 volunteer RED tag'

            $tagYellow = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc2.id)/triage" `
                -Body @{ triageTag = 'YELLOW'; notes = 'Closed extremity fracture' } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $tagYellow.StatusCode -Expected 200 -Context 'SCEN-02 EMS YELLOW tag'

            $overview = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/overview' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $overview.StatusCode -Expected 200 -Context 'SCEN-02 overview'
            Assert-That ([int]$overview.Body.redCount -ge 1 -and [int]$overview.Body.yellowCount -ge 1) 'Overview must count RED and YELLOW triage cases.'

            $queue = @($overview.Body.priorityQueue)
            $firstRedIdx = -1
            $firstYellowIdx = -1
            for ($i = 0; $i -lt $queue.Count; $i++) {
                if ($firstRedIdx -lt 0 -and $queue[$i].triageTag -eq 'RED') { $firstRedIdx = $i }
                if ($firstYellowIdx -lt 0 -and $queue[$i].triageTag -eq 'YELLOW') { $firstYellowIdx = $i }
            }
            Assert-That ($firstRedIdx -ge 0 -and $firstYellowIdx -gt $firstRedIdx) 'Priority queue must sort RED before YELLOW.'

            $mapFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?priority=CRITICAL&includeAmbulances=true&includeHospitals=true' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $mapFeed.StatusCode -Expected 200 -Context 'SCEN-02 CRITICAL map feed'
            Assert-That (@($mapFeed.Body.incidents | Where-Object { $_.id -eq $inc1.id }).Count -eq 1) 'Map feed must return CRITICAL incident.'
            Assert-That (@($mapFeed.Body.ambulances).Count -ge 1) 'Map feed must include ambulances.'
            Assert-That (@($mapFeed.Body.hospitals).Count -ge 1) 'Map feed must include hospitals.'

            $banks = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $banks.StatusCode -Expected 200 -Context 'SCEN-02 blood banks'
            $ownedBank = @($banks.Body) | Where-Object { $_.name -match 'National Central Blood Bank' } | Select-Object -First 1
            if ($null -eq $ownedBank) { $ownedBank = @($banks.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $ownedBank) 'Seeded blood bank must exist.'
            $bankId = $ownedBank.id

            $invBefore = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-banks/$bankId/inventory" -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $invBefore.StatusCode -Expected 200 -Context 'SCEN-02 blood inventory'
            $oNegRow = @($invBefore.Body) | Where-Object { $_.bloodGroup -eq 'O-' } | Select-Object -First 1
            if ($null -ne $oNegRow) {
                $oNegBefore = [int]$oNegRow.unitsAvailable
                if ($oNegBefore -lt 4) {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = 6 } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                }
            }

            $bloodReq = Invoke-SmartAidApi -Method 'POST' -Url '/api/blood-requests' -Body @{
                incidentId     = $inc1.id
                bloodGroup     = 'O-'
                unitsRequested = 4
                urgency        = 'STAT'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bloodReq.StatusCode -Expected 201 -Context 'SCEN-02 STAT O- request'

            $alloc = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$($bloodReq.Body.id)/status" `
                -Body @{ status = 'ALLOCATED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $alloc.StatusCode -Expected 200 -Context 'SCEN-02 blood allocated'
            Assert-JsonField -Body $alloc.Body -Field 'bloodBankId' -ExpectedValue $bankId -Context 'SCEN-02 resolved bloodBankId'
            Assert-JsonField -Body $alloc.Body -Field 'inventoryDeducted' -ExpectedValue $true -Context 'SCEN-02 inventoryDeducted'

            $disp = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$($bloodReq.Body.id)/status" `
                -Body @{ status = 'DISPATCHED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $disp.StatusCode -Expected 200 -Context 'SCEN-02 blood dispatched'

            $deact = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $deact.StatusCode -Expected 200 -Context 'SCEN-02 deactivate disaster'
            Assert-JsonField -Body $deact.Body -Field 'active' -ExpectedValue $false -Context 'SCEN-02 inactive'
        } finally {
            if ($null -ne $bankId -and $null -ne $oNegBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = $oNegBefore } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
            try {
                $st = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/status' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
                if ($st.StatusCode -eq 200 -and $st.Body.active -eq $true) {
                    [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
                }
            } catch {}
            if ($null -ne $inc1 -and $null -ne $inc1.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc1.id -ReporterToken $c1.AccessToken
            }
            if ($null -ne $inc2 -and $null -ne $inc2.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc2.id -ReporterToken $c2.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-03: Rural Intermittent Connectivity Offline SOS Queue Contract ->
#             Reconnect Sync -> Idempotent Replay & Cancel Guard
# Exercises: F07, F11
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F11-F07' -TestId 'T4-SCEN-03' `
    -TestName 'Offline SOS Queue Contract, Reconnect Idempotent Sync & Post-Dispatch Cancel Guard' `
    -Description 'Exercises F07,F11: Verifies mobile offline SOS service warns responders are NOT alerted until sync and EmergencyRepository avoids fake INC-OFFLINE IDs, then verifies live reconnect replay, 409 conflict, pre-dispatch cancel (200), and post-dispatch cancel block (409).' `
    -Action {
        param($BaseUrl)
        $root = Get-T4RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $offlineSvcPath = Join-Path $mobileDir 'lib\features\offline\offline_emergency_service.dart'
        $offlinePagePath = Join-Path $mobileDir 'lib\features\offline\offline_emergency_page.dart'
        $emgRepoPath = Join-Path $mobileDir 'lib\features\emergency\emergency_repository.dart'

        Assert-That (Test-Path -LiteralPath $offlineSvcPath) 'offline_emergency_service.dart must exist.'
        Assert-That (Test-Path -LiteralPath $offlinePagePath) 'offline_emergency_page.dart must exist.'
        Assert-That (Test-Path -LiteralPath $emgRepoPath) 'emergency_repository.dart must exist.'

        $emgRepo = Get-Content -LiteralPath $emgRepoPath -Raw
        Assert-That ($emgRepo -notmatch 'INC-OFFLINE-') 'EmergencyRepository must not fabricate fake INC-OFFLINE- incidents.'

        $offlineCombined = (Get-Content -LiteralPath $offlineSvcPath -Raw) + "`n" + (Get-Content -LiteralPath $offlinePagePath -Raw)
        Assert-That ($offlineCombined -match '(?i)(not\s+alerted|cannot\s+guarantee\s+live\s+ems)') 'Offline emergency UI/service must clearly warn responders are not alerted until sync.'

        if (-not $global:SkipModuleBuilds) {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            Push-Location $mobileDir
            try {
                $global:LASTEXITCODE = 0
                $flutterOut = & flutter test test/healthcare_and_offline_test.dart 2>&1
                Assert-That ($LASTEXITCODE -eq 0) "Mobile flutter test (healthcare_and_offline_test.dart) failed (exit=$LASTEXITCODE): $($flutterOut | Select-Object -Last 10 | Out-String)"
            } finally {
                Pop-Location
                $ErrorActionPreference = $prevEap
            }
        }

        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen03c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0448 -Longitude 31.2358 -Tag 'scen03v'

        $inc1 = $null
        $inc2 = $null
        $bankId = $null
        $oNegBefore = $null
        try {
            $syncKey = "e2e-$($global:E2ERunId)-scen03-queued"
            $triage = @{
                conscious       = $true
                breathing       = $true
                severeBleeding  = $false
                chestPain       = $false
                fallOccurred    = $true
                trafficAccident = $false
            }

            $inc1 = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0448 -Longitude 31.2358 `
                -TestId 'T4-SCEN-03-A' -Triage $triage -IdempotencyKey $syncKey

            $notes1 = "E2E_AUTOMATED_$($global:E2ERunId)_T4-SCEN-03-A"
            $replay = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
                emergencyType = 'MEDICAL'
                location      = @{ latitude = 30.0448; longitude = 31.2358 }
                notes         = $notes1
                triage        = $triage
            } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl -Headers @{ 'Idempotency-Key' = $syncKey }
            Assert-StatusCode -Actual $replay.StatusCode -Expected 201 -Context 'SCEN-03 reconnect replay'
            Assert-That ($replay.Body.id -eq $inc1.id) 'Reconnect replay must return identical incident ID.'

            $modified = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
                emergencyType = 'MEDICAL'
                location      = @{ latitude = 30.0550; longitude = 31.2450 }
                notes         = "$notes1-MOD"
                triage        = $triage
            } -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl -Headers @{ 'Idempotency-Key' = $syncKey }
            Assert-ApiErrorCode -Response $modified -ExpectedStatus 409 -ExpectedCode 'IDEMPOTENCY_KEY_REUSED' -Context 'SCEN-03 conflict'

            $cancelBefore = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc1.id)/status" `
                -Body @{ status = 'CANCELLED'; reason = 'Resolved locally before dispatch' } `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $cancelBefore.StatusCode -Expected 200 -Context 'SCEN-03 cancel before dispatch'
            Assert-JsonField -Body $cancelBefore.Body -Field 'status' -ExpectedValue 'CANCELLED' -Context 'SCEN-03 cancelled'

            $inc2 = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0449 -Longitude 31.2359 -TestId 'T4-SCEN-03-B'

            $accept = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc2.id)/accept" `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $accept.StatusCode -Expected 200 -Context 'SCEN-03 volunteer accept'
            Register-TrackedMission -MissionId $accept.Body.id -VolunteerToken $vol.AccessToken -IncidentId $inc2.id

            $cancelAfter = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc2.id)/status" `
                -Body @{ status = 'CANCELLED'; reason = 'Attempted citizen cancel after responder assigned' } `
                -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $cancelAfter -ExpectedStatus 409 -ExpectedCode 'INCIDENT_CANCELLATION_UNAVAILABLE' -Context 'SCEN-03 post-dispatch cancel guard'
        } finally {
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $vol.AccessToken
            if ($null -ne $inc1 -and $null -ne $inc1.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc1.id -ReporterToken $citizen.AccessToken
            }
            if ($null -ne $inc2 -and $null -ne $inc2.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc2.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-04: Connected Healthcare End-to-End Pipeline
#             (Telemedicine -> Lab PUT -> Rx Guard -> OTC Order -> Delivery Telemetry -> Blood Bank)
# Exercises: F07
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F07' -TestId 'T4-SCEN-04' `
    -TestName 'Connected Healthcare Pipeline: Telemedicine, Lab, Rx Guard, Delivery & Blood Bank' `
    -Description 'Exercises F07: Telemedicine DOCTOR consultation -> Lab Troponin PUT result & cross-tenant 403 -> Amoxicillin Rx 403 guard -> OTC Gauze order + stock decrement + SA-DEL telemetry -> Blood Bank request allocation.' `
    -Action {
        param($BaseUrl)
        $c1 = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen04a'
        $c2 = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen04b'
        $doc = Get-UserSession -Role 'DOCTOR' -BaseUrl $BaseUrl
        $labStaff = Get-UserSession -Role 'LAB_STAFF' -BaseUrl $BaseUrl
        $pharm = Get-UserSession -Role 'PHARMACIST' -BaseUrl $BaseUrl
        $blood = Get-UserSession -Role 'BLOOD_BANK_STAFF' -BaseUrl $BaseUrl

        $phId = $null
        $gauzeMedId = $null
        $stockBefore = $null
        $gauzePrice = $null
        $bankId = $null
        $oNegBefore = $null
        try {
            # 1. Telemedicine booking & confirmation (owned DEMO • Dr. Amina Hassan)
            $provs = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers?type=DOCTOR' -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $provs.StatusCode -Expected 200 -Context 'SCEN-04 providers'
            $teleDoc = @($provs.Body) | Where-Object { $_.name -match 'Amina Hassan' -and [bool]$_.telemedicineEnabled } | Select-Object -First 1
            if ($null -eq $teleDoc) { $teleDoc = @($provs.Body) | Where-Object { [bool]$_.telemedicineEnabled } | Select-Object -First 1 }
            Assert-That ($null -ne $teleDoc) 'Telemedicine doctor provider must exist.'

            $pAppt = Invoke-SmartAidApi -Method 'POST' -Url '/api/provider-appointments' -Body @{
                providerId      = $teleDoc.id
                scheduledAt     = [DateTime]::UtcNow.AddHours(2).ToString('o')
                appointmentType = 'TELEMEDICINE'
                chiefComplaint  = 'T4-SCEN-04 acute chest tightness and dizziness'
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $pAppt.StatusCode -Expected 201 -Context 'SCEN-04 telemedicine booking'

            $docConfirm = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/provider-appointments/$($pAppt.Body.id)/status" `
                -Body @{ status = 'CONFIRMED' } -AccessToken $doc.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $docConfirm.StatusCode -Expected 200 -Context 'SCEN-04 doctor confirm'
            Assert-JsonField -Body $docConfirm.Body -Field 'status' -ExpectedValue 'CONFIRMED' -Context 'SCEN-04 confirmed'

            # 2. Lab booking, IN_PROGRESS, PUT result, cross-tenant 403, citizen report (owned DEMO • Cairo Diagnostics)
            $labs = Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $labs.StatusCode -Expected 200 -Context 'SCEN-04 laboratories'
            $lab = @($labs.Body) | Where-Object { $_.name -match 'Cairo Diagnostics' } | Select-Object -First 1
            if ($null -eq $lab) { $lab = @($labs.Body) | Select-Object -First 1 }
            $svcs = Invoke-SmartAidApi -Method 'GET' -Url "/api/laboratories/$($lab.id)/services" -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $svcs.StatusCode -Expected 200 -Context 'SCEN-04 lab services'
            $troponin = @($svcs.Body) | Where-Object { $_.serviceName -match 'Troponin' } | Select-Object -First 1
            if ($null -eq $troponin) { $troponin = @($svcs.Body) | Select-Object -First 1 }

            $lAppt = Invoke-SmartAidApi -Method 'POST' -Url '/api/lab-appointments' -Body @{
                laboratoryId = $lab.id
                labServiceId = $troponin.id
                scheduledAt  = [DateTime]::UtcNow.AddHours(3).ToString('o')
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $lAppt.StatusCode -Expected 201 -Context 'SCEN-04 lab booking'

            $inProg = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/lab-appointments/$($lAppt.Body.id)/status" `
                -Body @{ status = 'IN_PROGRESS' } -AccessToken $labStaff.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $inProg.StatusCode -Expected 200 -Context 'SCEN-04 lab IN_PROGRESS'

            $summary = 'Troponin-I Rapid Panel: 0.01 ng/mL (Normal)'
            $putRes = Invoke-SmartAidApi -Method 'PUT' -Url "/api/lab-appointments/$($lAppt.Body.id)/result" `
                -Body @{ resultSummary = $summary } -AccessToken $labStaff.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $putRes.StatusCode -Expected 200 -Context 'SCEN-04 PUT lab result'

            $crossLab = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($lAppt.Body.id)" `
                -AccessToken $c2.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $crossLab -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'SCEN-04 cross-tenant lab guard'

            $unauthLabFile = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($lAppt.Body.id)/result-file" -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $unauthLabFile -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context 'SCEN-04 lab result-file unauth'

            $report = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($lAppt.Body.id)/report" `
                -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $report.StatusCode -Expected 200 -Context 'SCEN-04 lab report'
            Assert-JsonField -Body $report.Body -Field 'resultSummary' -ExpectedValue $summary -Context 'SCEN-04 report summary'

            # 3. Pharmacy Rx guard + Phase 7 RX_PENDING + Expired Donation block + Cross-Org 403 + OTC order + delivery telemetry
            $phs = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $phs.StatusCode -Expected 200 -Context 'SCEN-04 pharmacies'
            $ph = @($phs.Body) | Where-Object { $_.name -match 'Nile 24/7' } | Select-Object -First 1
            if ($null -eq $ph) { $ph = @($phs.Body) | Select-Object -First 1 }
            $phId = $ph.id

            $unownedPharm = @($phs.Body) | Where-Object { $_.id -ne $phId } | Select-Object -First 1
            if ($null -ne $unownedPharm) {
                $crossPharm = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$($unownedPharm.id)/orders" -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $crossPharm -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'SCEN-04 cross-pharmacy orders 403'
            }

            $inv = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$phId/inventory" -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $inv.StatusCode -Expected 200 -Context 'SCEN-04 inventory'
            $rxMed = @($inv.Body) | Where-Object { [bool]$_.prescriptionRequired } | Select-Object -First 1
            Assert-That ($null -ne $rxMed) 'Seeded prescription-only medicine must exist.'

            $rxBlocked = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId        = $phId
                medicineId        = $rxMed.medicineId
                quantity          = 1
                deliveryRequested = $false
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $rxBlocked -ExpectedStatus 403 -ExpectedCode 'PRESCRIPTION_REQUIRED' -Context 'SCEN-04 Rx guard'

            $rxPending = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId            = $phId
                medicineId            = $rxMed.medicineId
                quantity              = 1
                deliveryRequested     = $false
                prescriptionReference = "RX-SCEN04-$($global:E2ERunId)"
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $rxPending.StatusCode -Expected 201 -Context 'SCEN-04 RX_PENDING'
            Assert-JsonField -Body $rxPending.Body -Field 'orderStatus' -ExpectedValue 'RX_PENDING' -Context 'SCEN-04 RX_PENDING status'

            $rxReject = Invoke-SmartAidApi -Method 'POST' -Url "/api/pharmacies/orders/$($rxPending.Body.id)/verify-prescription" `
                -Body @{ approved = $false; reason = 'E2E prescription verification test' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $rxReject.StatusCode -Expected 200 -Context 'SCEN-04 Rx verify reject'
            Assert-JsonField -Body $rxReject.Body -Field 'orderStatus' -ExpectedValue 'REJECTED' -Context 'SCEN-04 Rx rejected'

            $expiredDonation = Invoke-SmartAidApi -Method 'POST' -Url '/api/medicine-donations' -Body @{
                pharmacyId               = $phId
                medicineName             = 'Expired Paracetamol E2E'
                quantity                 = 1
                expiryDate               = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
                sealedPackagingConfirmed = $true
                isPrescriptionMedicine   = $false
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $expiredDonation -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'SCEN-04 expired donation blocked'

            $gauze = @($inv.Body) | Where-Object { -not $_.prescriptionRequired -and $_.stockQuantity -ge 1 } | Select-Object -First 1
            Assert-That ($null -ne $gauze) 'Seeded OTC supply with stock >= 1 must exist.'
            $gauzeMedId = $gauze.medicineId
            $stockBefore = [int]$gauze.stockQuantity
            $gauzePrice = $gauze.unitPrice

            $order = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId        = $phId
                medicineId        = $gauzeMedId
                quantity          = 1
                deliveryRequested = $true
                deliveryAddress   = 'T4-SCEN-04 22 Zamalek St, Cairo'
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $order.StatusCode -Expected 201 -Context 'SCEN-04 OTC order'

            $delivs = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-deliveries' -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $delivs.StatusCode -Expected 200 -Context 'SCEN-04 deliveries'
            $deliv = @($delivs.Body) | Where-Object { $_.orderId -eq $order.Body.id } | Select-Object -First 1
            Assert-That ($null -ne $deliv -and $deliv.trackingCode -match '^SA-DEL-') 'Auto-created delivery tracking code must start with SA-DEL-.'

            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/pharmacies/orders/$($order.Body.id)/status" `
                -Body @{ status = 'CONFIRMED' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl)
            $dispensed = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/pharmacies/orders/$($order.Body.id)/status" `
                -Body @{ status = 'DISPENSED' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dispensed.StatusCode -Expected 200 -Context 'SCEN-04 order DISPENSED'

            $telem = Invoke-SmartAidApi -Method 'POST' -Url "/api/medical-deliveries/$($deliv.trackingCode)/telemetry" `
                -Body @{ etaMinutes = 8; deliveryStatus = 'IN_TRANSIT' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $telem.StatusCode -Expected 200 -Context 'SCEN-04 delivery telemetry'

            $track = Invoke-SmartAidApi -Method 'GET' -Url "/api/medical-deliveries/track/$($deliv.trackingCode)" `
                -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $track.StatusCode -Expected 200 -Context 'SCEN-04 citizen track'
            Assert-JsonField -Body $track.Body -Field 'deliveryStatus' -ExpectedValue 'IN_TRANSIT' -Context 'SCEN-04 IN_TRANSIT'
            Assert-JsonField -Body $track.Body -Field 'etaMinutes' -ExpectedValue 8 -Context 'SCEN-04 ETA 8'

            $delivDone = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/medical-deliveries/$($deliv.trackingCode)/status" `
                -Body @{ status = 'DELIVERED' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $delivDone.StatusCode -Expected 200 -Context 'SCEN-04 DELIVERED'

            # 4. Blood Bank inventory & request allocation (owned DEMO • National Central Blood Bank)
            $banks = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $banks.StatusCode -Expected 200 -Context 'SCEN-04 blood banks'
            $ownedBank = @($banks.Body) | Where-Object { $_.name -match 'National Central Blood Bank' } | Select-Object -First 1
            if ($null -eq $ownedBank) { $ownedBank = @($banks.Body) | Select-Object -First 1 }
            $bankId = $ownedBank.id
            $bankInv = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-banks/$bankId/inventory" -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            $oNegRow = @($bankInv.Body) | Where-Object { $_.bloodGroup -eq 'O-' } | Select-Object -First 1
            if ($null -ne $oNegRow) {
                $oNegBefore = [int]$oNegRow.unitsAvailable
                if ($oNegBefore -lt 1) {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = 2 } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                }
            }

            $bInv = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks/inventory?bloodGroup=O-' -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bInv.StatusCode -Expected 200 -Context 'SCEN-04 blood O- inventory'
            Assert-That (@($bInv.Body).Count -ge 1) 'O- blood inventory must be available.'

            $bReq = Invoke-SmartAidApi -Method 'POST' -Url '/api/blood-requests' -Body @{
                bloodGroup     = 'O-'
                unitsRequested = 1
                urgency        = 'URGENT'
            } -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bReq.StatusCode -Expected 201 -Context 'SCEN-04 blood request'

            $bAlloc = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$($bReq.Body.id)/status" `
                -Body @{ status = 'ALLOCATED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bAlloc.StatusCode -Expected 200 -Context 'SCEN-04 blood allocate'
            Assert-JsonField -Body $bAlloc.Body -Field 'status' -ExpectedValue 'ALLOCATED' -Context 'SCEN-04 ALLOCATED'
        } finally {
            if ($null -ne $bankId -and $null -ne $oNegBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = $oNegBefore } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
            if ($null -ne $phId -and $null -ne $gauzeMedId -and $null -ne $stockBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/pharmacies/$phId/inventory/$gauzeMedId" `
                        -Body @{ stockQuantity = $stockBefore; unitPrice = $gauzePrice } `
                        -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
        }
    }

# ==============================================================================
# T4-SCEN-05: Privacy, 9-Role RBAC Isolation, Map Privacy Scoping & R5 Safety Audit
# Exercises: F02, F05, F06, F07, F12, F13
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F02-F05' -TestId 'T4-SCEN-05' `
    -TestName '9-Role RBAC Isolation, Map & STOMP Privacy Scoping, and R5 Safety Framing Audit' `
    -Description 'Exercises F02,F05,F06,F07,F12,F13: Verifies standby volunteer privacy on USER map feed, 403 across all 8 non-ADMIN roles on /api/admin/overview, 401 unauth/tampered JWT, unauthorized STOMP rejection, privilege escalation block, and R5 prototype disclaimers.' `
    -Action {
        param($BaseUrl)
        $c1 = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen05c'
        $bystander = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0555 -Longitude 31.2455 -Tag 'scen05v'

        $inc = $null
        $unauthSocket = $null
        try {
            # (a) Standby volunteer must NOT leak to USER map feed
            $userMap = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed?includeResponders=true' `
                -AccessToken $c1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $userMap.StatusCode -Expected 200 -Context 'SCEN-05 USER map feed'
            Assert-That (@($userMap.Body.responders).Count -eq 0) 'USER map feed with no active incident must return 0 responders.'

            # (b) All 8 non-ADMIN roles blocked from /api/admin/overview
            foreach ($role in @('USER', 'VOLUNTEER', 'EMS', 'HOSPITAL', 'PHARMACIST', 'LAB_STAFF', 'BLOOD_BANK_STAFF', 'DOCTOR')) {
                $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
                $admRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/admin/overview' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $admRes -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "SCEN-05 admin block for $role"
            }

            # (c) Unauthenticated & tampered JWT -> 401 UNAUTHENTICATED
            foreach ($ep in @('/api/users/me', '/api/map/feed', '/api/ems/dashboard')) {
                $noAuth = Invoke-SmartAidApi -Method 'GET' -Url $ep -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $noAuth -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context "SCEN-05 unauth $ep"

                $tampered = Invoke-SmartAidApi -Method 'GET' -Url $ep -AccessToken 'eyJhbGciOiJIUzI1NiJ9.tampered.sig' -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $tampered -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context "SCEN-05 tampered $ep"
            }

            # (d) Unauthorized incident read & STOMP subscribe rejected
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $c1.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0445 -Longitude 31.2355 -TestId 'T4-SCEN-05'

            $otherDetail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" `
                -AccessToken $bystander.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $otherDetail -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'SCEN-05 cross-user incident detail'

            $stompBlocked = $false
            try {
                $unauthSocket = Open-IncidentSocket -AccessToken $bystander.AccessToken -IncidentId $inc.id -BaseUrl $BaseUrl
                [void](Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
                $frame = Receive-StompFrame -Client $unauthSocket -TimeoutSeconds 3
                if ($frame -match '^ERROR') {
                    $stompBlocked = $true
                } elseif ($frame -match '^MESSAGE') {
                    throw 'Security violation: unauthorized user received STOMP MESSAGE frame!'
                }
            } catch {
                if ($_.Exception.Message -match 'Security violation') {
                    throw
                }
                $stompBlocked = $true
            }
            Assert-That $stompBlocked 'Unauthorized user STOMP subscription must be rejected or receive zero MESSAGE frames.'

            # (e) Self-registration privilege escalation attempt with roles=['ADMIN'] ignored
            $escEmail = "e2e.esc.$($global:E2ERunId)@smartaid.local"
            $escReg = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/register' -Body @{
                email       = $escEmail
                displayName = 'Escalation Probe'
                password    = 'SmartAidE2E2026!'
                accountType = 'CITIZEN'
                roles       = @('ADMIN')
            } -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $escReg.StatusCode -Expected 201 -Context 'SCEN-05 register privilege probe'
            Assert-That (@($escReg.Body.user.roles) -notcontains 'ADMIN') 'Self-registration must never grant ADMIN role.'

            # (f) R5 Prototype & Sandbox framing across APIs
            Assert-That ([string]$userMap.Body.prototypeDisclaimer -match 'prototype' -and [string]$userMap.Body.prototypeDisclaimer -match 'not replace official emergency') 'MapFeedResponse must carry R5 prototypeDisclaimer.'

            $analytics = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/dashboard' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $analytics.StatusCode -Expected 200 -Context 'SCEN-05 analytics R5'
            Assert-That ([string]$analytics.Body.disclaimer -match 'prototype') 'Analytics dashboard must include R5 prototype disclaimer.'

            $research = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/research/smart-er-comparison' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $research.StatusCode -Expected 200 -Context 'SCEN-05 research R5'
            Assert-That ([string]$research.Body.disclaimer -match 'not live traffic') 'Smart ER comparison must disclose simulated heuristic framing.'

            $sandboxAdapters = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/sandbox-status' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $sandboxAdapters.StatusCode -Expected 200 -Context 'SCEN-05 sandbox adapters'
            Assert-That (@($sandboxAdapters.Body).Count -ge 1) 'Sandbox status endpoint must expose adapter descriptors.'
            foreach ($ad in @($sandboxAdapters.Body)) {
                Assert-JsonField -Body $ad -Field 'mode' -ExpectedValue 'LOCAL_SANDBOX' -Context 'SCEN-05 adapter mode'
            }

            $dStatus = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/status' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dStatus.StatusCode -Expected 200 -Context 'SCEN-05 disaster status R5'
            Assert-That ([string]$dStatus.Body.prototypeDisclaimer -match 'Prototype') 'Disaster status must include R5 prototypeDisclaimer.'

            $hospitals = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospitals.StatusCode -Expected 200 -Context 'SCEN-05 hospitals R5'
            $demoHosp = @($hospitals.Body) | Where-Object { $_.name -match '^DEMO' } | Select-Object -First 1
            Assert-That ($null -ne $demoHosp -and [bool]$demoHosp.sandboxData) 'Seeded DEMO hospitals must be marked sandboxData=true.'
        } finally {
            Close-IncidentSocket -Client $unauthSocket
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $c1.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-06: Hospital Partner Onboarding + Volunteer Onboarding/Training/Telemetry
#             + Admin Verification & DTO Hospital Creation
# Exercises: F02, F07, F09
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F02-F07' -TestId 'T4-SCEN-06' `
    -TestName 'Hospital Partner Onboarding, Volunteer Certification & Admin Verification Pipeline' `
    -Description 'Exercises F02,F07,F09: Register HOSPITAL partner (PENDING) -> Register VOLUNTEER -> onboard, pass CPR_AED quiz, update telemetry -> unverified accept blocked 409 VOLUNTEER_NOT_READY -> ADMIN verifies -> accept succeeds -> ADMIN creates hospital DTO -> audit logs.' `
    -Action {
        param($BaseUrl)
        $hospPartner = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'HOSPITAL' -Tag 'scen06h' -OrganizationName "E2E Clinic $($global:E2ERunId)"
        $vol = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'VOLUNTEER' -Tag 'scen06v'
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen06c'
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $hpStatus = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospital-partner/me' `
                -AccessToken $hospPartner.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hpStatus.StatusCode -Expected 200 -Context 'SCEN-06 hospital partner status'
            Assert-JsonField -Body $hpStatus.Body -Field 'status' -ExpectedValue 'PENDING' -Context 'SCEN-06 partner PENDING'

            $onboard = Invoke-SmartAidApi -Method 'POST' -Url '/api/volunteers/me/onboarding' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $onboard.StatusCode -Expected 200 -Context 'SCEN-06 volunteer onboarding'

            $courses = Invoke-SmartAidApi -Method 'GET' -Url '/api/training/courses' `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $courses.StatusCode -Expected 200 -Context 'SCEN-06 training courses'
            $cpr = @($courses.Body) | Where-Object { $_.title -match 'CPR' } | Select-Object -First 1
            Assert-That ($null -ne $cpr) 'CPR_AED course must exist.'

            $quiz = Invoke-SmartAidApi -Method 'POST' -Url "/api/training/courses/$($cpr.id)/quiz" `
                -Body @{ answers = @(1, 0, 2) } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $quiz.StatusCode -Expected 200 -Context 'SCEN-06 CPR_AED quiz'
            Assert-JsonField -Body $quiz.Body -Field 'passed' -ExpectedValue $true -Context 'SCEN-06 quiz passed'

            $loc = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
                -Body @{ latitude = 30.0470; longitude = 31.2370 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $loc.StatusCode -Expected 200 -Context 'SCEN-06 volunteer telemetry'

            $avail = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' `
                -Body @{ available = $true } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $avail.StatusCode -Expected 200 -Context 'SCEN-06 volunteer available'

            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'MEDICAL' -Latitude 30.0472 -Longitude 31.2372 -TestId 'T4-SCEN-06'

            $blockedAccept = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $blockedAccept -ExpectedStatus 409 -ExpectedCode 'VOLUNTEER_NOT_READY' -Context 'SCEN-06 unverified volunteer blocked'

            $verify = Invoke-SmartAidApi -Method 'POST' -Url "/api/admin/volunteers/$($vol.UserId)/verify" `
                -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $verify.StatusCode -Expected 200 -Context 'SCEN-06 admin verify volunteer'

            $accept = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" `
                -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $accept.StatusCode -Expected 200 -Context 'SCEN-06 verified volunteer accept'
            Register-TrackedMission -MissionId $accept.Body.id -VolunteerToken $vol.AccessToken -IncidentId $inc.id

            $hospName = "E2E Verified Hospital $($global:E2ERunId)"
            $createHosp = Invoke-SmartAidApi -Method 'POST' -Url '/api/admin/hospitals' -Body @{
                name                = $hospName
                latitude            = 30.0520
                longitude           = 31.2420
                estimatedCongestion = 35
                specialties         = @('EMERGENCY')
                resources           = @('RESUSCITATION')
            } -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $createHosp.StatusCode -Expected 201 -Context 'SCEN-06 admin create hospital DTO'
            Assert-JsonField -Body $createHosp.Body -Field 'name' -ExpectedValue $hospName -Context 'SCEN-06 hospital name'
            Assert-JsonField -Body $createHosp.Body -Field 'estimatedCongestion' -ExpectedValue 35 -Context 'SCEN-06 hospital congestion'
            Assert-JsonField -Body $createHosp.Body -Field 'verified' -ExpectedValue $true -Context 'SCEN-06 hospital verified'

            $logs = Invoke-SmartAidApi -Method 'GET' -Url '/api/admin/audit-logs' -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $logs.StatusCode -Expected 200 -Context 'SCEN-06 audit logs'
            $actions = @($logs.Body | ForEach-Object { $_.action })
            Assert-That ($actions -contains 'VOLUNTEER_VERIFIED' -and $actions -contains 'HOSPITAL_CREATED') 'Audit logs must capture VOLUNTEER_VERIFIED and HOSPITAL_CREATED.'
        } finally {
            Invoke-CancelScenarioMissionBestEffort -BaseUrl $BaseUrl -VolunteerToken $vol.AccessToken
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-07: Live Map Telemetry Stream & Multi-Layer Resource Filter Convergence
#             (Mobile & Web ECC API Contracts)
# Exercises: F04, F05, F09, F10, F12
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F05-F10' -TestId 'T4-SCEN-07' `
    -TestName 'Live Volunteer Telemetry Stream & Multi-Layer Spatial Map Filter Convergence' `
    -Description 'Exercises F04,F05,F09,F10,F12: Volunteer streams 3 sequential GPS updates moving toward incident -> EMS queries full 5-layer viewport feed -> toggles isolated layers and verifies marker coordinates & enriched hospital metadata.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'scen07c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0650 -Longitude 31.2550 -Tag 'scen07v'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $inc = $null
        try {
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken `
                -EmergencyType 'CARDIAC' -Latitude 30.0450 -Longitude 31.2360 -TestId 'T4-SCEN-07' `
                -Triage @{ conscious = $false; breathing = $true; severeBleeding = $false; chestPain = $true; fallOccurred = $false; trafficAccident = $false }

            $waypoints = @(
                @{ latitude = 30.0580; longitude = 31.2480 },
                @{ latitude = 30.0510; longitude = 31.2410 },
                @{ latitude = 30.0460; longitude = 31.2370 }
            )
            foreach ($wp in $waypoints) {
                $locRes = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
                    -Body $wp -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
                Assert-StatusCode -Actual $locRes.StatusCode -Expected 200 -Context 'SCEN-07 telemetry waypoint'
            }

            $fullFeed = Invoke-SmartAidApi -Method 'GET' `
                -Url '/api/map/feed?priority=CRITICAL&emergencyType=CARDIAC&includeIncidents=true&includeResponders=true&includeHospitals=true&includeAeds=true&includeAmbulances=true&lat=30.0450&lon=31.2360&radiusKm=5' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $fullFeed.StatusCode -Expected 200 -Context 'SCEN-07 5-layer viewport feed'

            $incMarker = @($fullFeed.Body.incidents) | Where-Object { $_.id -eq $inc.id } | Select-Object -First 1
            Assert-That ($null -ne $incMarker) 'Viewport CRITICAL+CARDIAC feed must contain target incident.'

            $volMarker = @($fullFeed.Body.responders) | Where-Object { $_.volunteerId -eq $vol.UserId } | Select-Object -First 1
            Assert-That ($null -ne $volMarker) 'Viewport feed must contain streaming responder marker.'
            Assert-That ([Math]::Abs([double]$volMarker.latitude - 30.0460) -lt 0.0001) 'Responder latitude must match final telemetry waypoint.'
            Assert-That ([Math]::Abs([double]$volMarker.longitude - 31.2370) -lt 0.0001) 'Responder longitude must match final telemetry waypoint.'
            Assert-That ($null -ne $volMarker.distanceKm -and [double]$volMarker.distanceKm -le 5.0) 'Responder distanceKm must be within 5km radius filter.'

            Assert-That (@($fullFeed.Body.hospitals).Count -ge 1) 'Viewport feed must include nearby hospitals.'
            $h0 = $fullFeed.Body.hospitals[0]
            Assert-That ($null -ne $h0.estimatedCongestion -and $null -ne $h0.specialties -and $null -ne $h0.resources) 'Hospital marker must include enriched metadata.'
            Assert-That (@($fullFeed.Body.aeds).Count -ge 1) 'Viewport feed must include nearby AEDs.'
            Assert-That (@($fullFeed.Body.ambulances).Count -ge 1) 'Viewport feed must include nearby ambulances.'

            # Toggle off incidents, responders, AEDs, ambulances -> hospitals-only layer
            $hospOnly = Invoke-SmartAidApi -Method 'GET' `
                -Url '/api/map/feed?includeIncidents=false&includeResponders=false&includeHospitals=true&includeAeds=false&includeAmbulances=false' `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $hospOnly.StatusCode -Expected 200 -Context 'SCEN-07 hospitals-only toggle'
            Assert-That (@($hospOnly.Body.incidents).Count -eq 0) 'includeIncidents=false must omit incidents.'
            Assert-That (@($hospOnly.Body.responders).Count -eq 0) 'includeResponders=false must omit responders.'
            Assert-That (@($hospOnly.Body.aeds).Count -eq 0) 'includeAeds=false must omit AEDs.'
            Assert-That (@($hospOnly.Body.ambulances).Count -eq 0) 'includeAmbulances=false must omit ambulances.'
            Assert-That (@($hospOnly.Body.hospitals).Count -ge 3) 'includeHospitals=true must return all verified hospitals.'
        } finally {
            if ($null -ne $inc -and $null -ne $inc.id) {
                Invoke-CancelScenarioIncidentBestEffort -BaseUrl $BaseUrl -IncidentId $inc.id -ReporterToken $citizen.AccessToken
            }
        }
    }

# ==============================================================================
# T4-SCEN-08: Full-Stack Acceptance Gate (Backend, Web, Mobile, Secret Hygiene,
#             PowerShell AST & Seeded Baseline Integrity)
# Exercises: F08, F10, F11, F12, F13, F14
# ==============================================================================
Register-TestCase -Tier 'Tier 4' -FeatureId 'F14' -TestId 'T4-SCEN-08' `
    -TestName 'Full-Stack Acceptance Gate: Static Hygiene, AST, Seed Integrity & Module Builds' `
    -Description 'Exercises F08,F10,F11,F12,F13,F14: Verifies bootstrap.sql, Google Maps Android key contract, zero hardcoded Google API key secrets in Git, PowerShell AST syntax, seeded demo fixtures integrity, and (unless -SkipModuleBuilds) mvn test, npm tsc/test/build, and flutter analyze/test/build apk.' `
    -Action {
        param($BaseUrl)

        $root = Get-T4RepoRoot
        # 1. Database bootstrap.sql syntax hygiene (F01)
        $bootstrapPath = Join-Path $root 'database\bootstrap.sql'
        Assert-That (Test-Path -LiteralPath $bootstrapPath) 'database/bootstrap.sql must exist.'
        $bootstrapSql = Get-Content -LiteralPath $bootstrapPath -Raw
        Assert-That ($bootstrapSql -notmatch '`') 'database/bootstrap.sql must contain zero stray backticks.'
        Assert-That ($bootstrapSql -match 'CREATE\s+ROLE' -and $bootstrapSql -match 'CREATE\s+EXTENSION') 'database/bootstrap.sql must contain CREATE ROLE and CREATE EXTENSION.'

        # 2. Mobile Google Maps R2 contract & zero hardcoded Google API key secrets (F08, F13)
        $pubspec = Get-Content -LiteralPath (Join-Path $root 'mobile\pubspec.yaml') -Raw
        $manifest = Get-Content -LiteralPath (Join-Path $root 'mobile\android\app\src\main\AndroidManifest.xml') -Raw
        $gradle = Get-Content -LiteralPath (Join-Path $root 'mobile\android\app\build.gradle.kts') -Raw
        Assert-That ($pubspec -match 'google_maps_flutter\s*:') 'mobile/pubspec.yaml must declare google_maps_flutter.'
        Assert-That ($manifest -match 'com\.google\.android\.geo\.API_KEY' -and $manifest -match '\$\{GOOGLE_MAPS_API_KEY\}') 'AndroidManifest.xml must bind ${GOOGLE_MAPS_API_KEY}.'
        Assert-That ($gradle -match 'GOOGLE_MAPS_API_KEY' -and $gradle -match 'manifestPlaceholders') 'build.gradle.kts must inject manifestPlaceholders[GOOGLE_MAPS_API_KEY].'

        $keyRegex = ('AI' + 'za') + '[0-9A-Za-z_-]{15,}'
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $grepOut = & git -C $root grep -n -E $keyRegex -- '*.dart' '*.kt' '*.kts' '*.xml' '*.ts' '*.html' '*.java' '*.ps1' '*.yml' '*.yaml' '*.md' 2>&1
            $grepExit = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        Assert-That ($grepExit -eq 1) "Zero hardcoded Google Maps API keys allowed in Git source/config/docs (exit=$grepExit): $grepOut"

        # 3. PowerShell AST validation across all scripts (F14)
        $psPaths = @(Get-ChildItem -Path (Join-Path $root 'scripts') -Recurse -Filter '*.ps1' -File | ForEach-Object { $_.FullName })
        $astResults = Test-PowerShellSyntax -Paths $psPaths
        Assert-That ($astResults.Count -ge 7) "Expected >= 7 PowerShell scripts validated by AST, found $($astResults.Count)."

        # 4. Live seeded demo fixture integrity check (F01, F14)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $hospitals = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $hospitals.StatusCode -Expected 200 -Context 'SCEN-08 seeded hospitals'
        Assert-That (@($hospitals.Body | Where-Object { $_.name -match '^DEMO' }).Count -ge 3) 'At least 3 DEMO hospitals must remain intact.'

        $aeds = Invoke-SmartAidApi -Method 'GET' -Url '/api/aed-devices' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $aeds.StatusCode -Expected 200 -Context 'SCEN-08 seeded AEDs'
        Assert-That (@($aeds.Body).Count -ge 3) 'At least 3 seeded AED devices must remain intact.'

        $ambs = Invoke-SmartAidApi -Method 'GET' -Url '/api/ambulances' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $ambs.StatusCode -Expected 200 -Context 'SCEN-08 seeded ambulances'
        Assert-That (@($ambs.Body).Count -ge 3) 'At least 3 seeded ambulances must remain intact.'

        $pharms = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $pharms.StatusCode -Expected 200 -Context 'SCEN-08 seeded pharmacies'
        Assert-That (@($pharms.Body).Count -ge 2) 'At least 2 seeded pharmacies must remain intact.'

        $banks = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $banks.StatusCode -Expected 200 -Context 'SCEN-08 seeded blood banks'
        Assert-That (@($banks.Body).Count -ge 1) 'At least 1 seeded blood bank must remain intact.'

        $labs = Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $labs.StatusCode -Expected 200 -Context 'SCEN-08 seeded labs'
        Assert-That (@($labs.Body).Count -ge 1) 'At least 1 seeded laboratory must remain intact.'

        $provs = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $provs.StatusCode -Expected 200 -Context 'SCEN-08 seeded providers'
        Assert-That (@($provs.Body).Count -ge 3) 'At least 3 seeded medical providers must remain intact.'

        # 5. Heavy full-stack builds & unit test suites (skipped only when -SkipModuleBuilds is set)
        if ($global:SkipModuleBuilds) {
            Write-Host '  [SKIP-BUILD] -SkipModuleBuilds set; skipping mvn test, npm tsc/test/build, and flutter analyze/test/build apk.' -ForegroundColor Yellow
            return
        }

        $javaSetup = Join-Path $root 'scripts\use-backend-java.ps1'
        if (Test-Path -LiteralPath $javaSetup) {
            . $javaSetup
        }

        $prevBuildEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            # Backend mvn test
            Push-Location (Join-Path $root 'backend')
            try {
                & mvn test -B
                Assert-That ($LASTEXITCODE -eq 0) "Backend mvn test -B failed with exit code $LASTEXITCODE."
            } finally {
                Pop-Location
            }

            # Web Dashboard tsc + vitest + ng build
            Push-Location (Join-Path $root 'web-dashboard')
            try {
                & npx tsc --noEmit
                Assert-That ($LASTEXITCODE -eq 0) "Web npx tsc --noEmit failed with exit code $LASTEXITCODE."

                & npm test -- --watch=false
                Assert-That ($LASTEXITCODE -eq 0) "Web npm test -- --watch=false failed with exit code $LASTEXITCODE."

                & npm run build
                Assert-That ($LASTEXITCODE -eq 0) "Web npm run build failed with exit code $LASTEXITCODE."
            } finally {
                Pop-Location
            }

            # Mobile flutter analyze + test + build apk
            Push-Location (Join-Path $root 'mobile')
            try {
                & flutter analyze
                Assert-That ($LASTEXITCODE -eq 0) "Mobile flutter analyze failed with exit code $LASTEXITCODE."

                & flutter test
                Assert-That ($LASTEXITCODE -eq 0) "Mobile flutter test failed with exit code $LASTEXITCODE."

                & flutter build apk --debug --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_E2E_PLACEHOLDER_KEY
                Assert-That ($LASTEXITCODE -eq 0) "Mobile flutter build apk failed with exit code $LASTEXITCODE."
            } finally {
                Pop-Location
            }
        } finally {
            $ErrorActionPreference = $prevBuildEap
        }
    }

# Execute tests if invoked directly
if (-not $global:TestRunnerActive) {
    $resolvedBaseUrl = if (-not [string]::IsNullOrWhiteSpace($TierBaseUrl)) { $TierBaseUrl } else { 'http://127.0.0.1:8080' }
    $dry = [bool]$TierDryRun -or [bool]$global:DryRunActive
    try {
        Execute-RegisteredTests -TierFilter '4' -DryRun:$dry -BaseUrl $resolvedBaseUrl
    } finally {
        if (-not $dry) {
            try { Invoke-E2EStateCleanup -BaseUrl $resolvedBaseUrl } catch { Write-Warning "Tier 4 cleanup warning: $($_.Exception.Message)" }
        }
    }
    Print-TestSummary
    $failed = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count
    if ($failed -gt 0) { exit 1 }
}
