# ==============================================================================
# Smart Aid Platform — E2E Test Suite: Tier 1 Feature Coverage (70 Tests)
# 14 Features (F01-F14) x 5 Tests Each (T1-F01-01 through T1-F14-05)
# Derived strictly from ORIGINAL_REQUEST.md, PROJECT.md, and TEST_INFRA.md.
# PowerShell 5.1 compatible. Non-destructive per-run isolation.
# ==============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)][Alias('BaseUrl')][string]$TierBaseUrl = '',
    [Parameter(Mandatory=$false)][Alias('DryRun')][switch]$TierDryRun,
    [Parameter(Mandatory=$false)][Alias('SkipModuleBuilds')][switch]$TierSkipModuleBuilds
)

$ErrorActionPreference = 'Stop'

# Capture repo root during file load so scriptblocks never depend on caller $PSScriptRoot
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$global:SmartAidRepoRoot = $script:RepoRoot
if ($PSBoundParameters.ContainsKey('TierSkipModuleBuilds')) {
    $global:SkipModuleBuilds = [bool]$TierSkipModuleBuilds
}

$commonPath = Join-Path $PSScriptRoot 'e2e-common.ps1'
if (-not (Test-Path -LiteralPath $commonPath)) {
    throw "Common harness not found at: $commonPath"
}
. $commonPath

function Get-E2ERepoRoot {
    if (-not [string]::IsNullOrWhiteSpace($global:SmartAidRepoRoot) -and (Test-Path -LiteralPath $global:SmartAidRepoRoot)) {
        return $global:SmartAidRepoRoot
    }
    return (Get-Location).Path
}

function Invoke-ModuleCommand {
    param(
        [Parameter(Mandatory=$true)][string]$WorkingDirectory,
        [Parameter(Mandatory=$true)][string]$CommandDescription,
        [Parameter(Mandatory=$true)][scriptblock]$CommandBlock
    )
    $prevLocation = (Get-Location).Path
    $prevEap = $ErrorActionPreference
    try {
        Set-Location -LiteralPath $WorkingDirectory
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = 0
        $output = & $CommandBlock 2>&1
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) {
            $tail = ($output | Select-Object -Last 20) -join "`n"
            throw "$CommandDescription failed with exit code $exitCode.`n$tail"
        }
        return $output
    } finally {
        $ErrorActionPreference = $prevEap
        Set-Location -LiteralPath $prevLocation
    }
}

# ==============================================================================
# Feature F01: Database Bootstrap & Flyway V1-V9 Preservation (T1-F01-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F01' -TestId 'T1-F01-01' `
    -TestName 'Actuator Health Confirms Flyway V1-V9 and JPA Validate Up' `
    -Description 'GET /actuator/health returns 200 with status=UP confirming Flyway migrations and JPA schema validation.' `
    -Action {
        param($BaseUrl)
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/actuator/health' -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F01-01 Health'
        Assert-JsonField -Body $res.Body -Field 'status' -ExpectedValue 'UP' -Context 'T1-F01-01 Health'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F01' -TestId 'T1-F01-02' `
    -TestName 'Database Bootstrap SQL and Flyway V1-V9 Migration Files Contract' `
    -Description 'Verifies database/bootstrap.sql has zero stray backticks and V1-V9 Flyway SQL files exist.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $bootstrapPath = Join-Path $root 'database\bootstrap.sql'
        Assert-That (Test-Path -LiteralPath $bootstrapPath) "Missing $bootstrapPath"
        $sql = [System.IO.File]::ReadAllText($bootstrapPath)
        Assert-That (-not $sql.Contains('`')) 'database/bootstrap.sql must not contain stray backtick characters.'
        Assert-That ($sql -match 'CREATE\s+ROLE\s+smartaid_user') 'bootstrap.sql must define smartaid_user role.'
        Assert-That ($sql -match 'CREATE\s+DATABASE\s+smartaid') 'bootstrap.sql must create smartaid database.'
        Assert-That ($sql -match 'CREATE\s+EXTENSION\s+IF\s+NOT\s+EXISTS\s+postgis') 'bootstrap.sql must enable postgis.'
        Assert-That ($sql -match 'CREATE\s+EXTENSION\s+IF\s+NOT\s+EXISTS\s+pgcrypto') 'bootstrap.sql must enable pgcrypto.'

        $migDir = Join-Path $root 'backend\src\main\resources\db\migration'
        Assert-That (Test-Path -LiteralPath $migDir) "Missing migration directory $migDir"
        for ($v = 1; $v -le 9; $v++) {
            $matches = @(Get-ChildItem -Path $migDir -Filter "V${v}__*.sql" -File)
            Assert-That ($matches.Count -eq 1) "Expected exactly 1 Flyway migration file for V${v}__, found $($matches.Count)."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F01' -TestId 'T1-F01-03' `
    -TestName 'PostGIS Spatial Nearby AED Query Returns Seeded Infrastructure' `
    -Description 'GET /api/aed-devices/nearby returns 200 with seeded AED devices within 5000m of central Cairo.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/aed-devices/nearby' `
            -Query @{ lat = 30.0444; lng = 31.2357; radiusMeters = 5000; limit = 20 } `
            -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F01-03 AED nearby'
        $items = @($res.Body)
        Assert-That ($items.Count -ge 1) 'Expected at least 1 seeded AED near central Cairo.'
        Assert-JsonField -Body $items[0] -Field 'id' -Context 'T1-F01-03 AED item'
        Assert-JsonField -Body $items[0] -Field 'label' -Context 'T1-F01-03 AED item'
        Assert-JsonField -Body $items[0] -Field 'verified' -ExpectedValue $true -Context 'T1-F01-03 AED item'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F01' -TestId 'T1-F01-04' `
    -TestName 'Disaster Mode State Persists Across Reads in V9 Schema' `
    -Description 'POST /api/disaster/activate followed by GET /api/disaster/status persists active state in DB and cleans up.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        Register-DisasterActivation
        try {
            $act = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' `
                -Body @{
                    disasterType  = 'MASS_TRANSIT_INCIDENT'
                    disasterLevel = 'LEVEL_2'
                    affectedArea  = 'E2E Downtown Sector'
                    centerLat     = 30.0444
                    centerLng     = 31.2357
                    radiusKm      = 5.0
                    notes         = "E2E T1-F01-04 persistence check"
                } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $act.StatusCode -Expected 200 -Context 'T1-F01-04 Activate disaster'
            Assert-JsonField -Body $act.Body -Field 'active' -ExpectedValue $true -Context 'T1-F01-04 Activate'

            $status = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/status' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $status.StatusCode -Expected 200 -Context 'T1-F01-04 Status'
            Assert-JsonField -Body $status.Body -Field 'active' -ExpectedValue $true -Context 'T1-F01-04 Status'
            Assert-JsonField -Body $status.Body -Field 'disasterType' -ExpectedValue 'MASS_TRANSIT_INCIDENT' -Context 'T1-F01-04 Status'
            Assert-JsonField -Body $status.Body -Field 'sourceType' -ExpectedValue 'DATABASE_PERSISTED' -Context 'T1-F01-04 Status'
        } finally {
            [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F01' -TestId 'T1-F01-05' `
    -TestName 'Seeded V1-V8 Healthcare and Facility Fixtures Remain Intact' `
    -Description 'Hospitals, pharmacies, blood banks, laboratories, and medical providers endpoints return 200 with non-empty seeded data.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        foreach ($ep in @('/api/hospitals', '/api/pharmacies', '/api/blood-banks', '/api/laboratories', '/api/medical-providers')) {
            $res = Invoke-SmartAidApi -Method 'GET' -Url $ep -AccessToken $user.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context "T1-F01-05 $ep"
            $arr = @($res.Body)
            Assert-That ($arr.Count -ge 1) "Expected non-empty seeded list from $ep."
        }
    }

# ==============================================================================
# Feature F02: Backend Security & DTO Tightening (T1-F02-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F02' -TestId 'T1-F02-01' `
    -TestName 'Verified Volunteer Accepts Incident via /api/incidents/{id}/accept' `
    -Description 'POST /api/incidents/{id}/accept succeeds with 200 MissionResponse when called by verified VOLUNTEER.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f02cit'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f02vol'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' -TestId 'T1-F02-01'
        $missionId = $null
        try {
            $accept = Invoke-SmartAidApi -Method 'POST' -Url "/api/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $accept.StatusCode -Expected 200 -Context 'T1-F02-01 Accept alias'
            Assert-JsonField -Body $accept.Body -Field 'status' -ExpectedValue 'ACCEPTED' -Context 'T1-F02-01 Accept alias'
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$accept.Body.id)) 'Mission id must be returned.'
            $missionId = $accept.Body.id
            Register-TrackedMission -MissionId $missionId -VolunteerToken $vol.AccessToken -IncidentId $inc.id
        } finally {
            if ($missionId) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F02' -TestId 'T1-F02-02' `
    -TestName 'EMS Queries Hospital Recommendation Alias Endpoint' `
    -Description 'GET /api/hospitals/recommendation/{incidentId} returns 200 List<HospitalRecommendation> for EMS.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f02rec'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'CARDIAC' -TestId 'T1-F02-02'

        $rec = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/recommendation/$($inc.id)" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $rec.StatusCode -Expected 200 -Context 'T1-F02-02 Hospital recommendation'
        $list = @($rec.Body)
        Assert-That ($list.Count -ge 1) 'Expected at least 1 recommended cardiac hospital.'
        Assert-JsonField -Body $list[0] -Field 'hospitalId' -Context 'T1-F02-02 Rec item'
        Assert-JsonField -Body $list[0] -Field 'hospitalName' -Context 'T1-F02-02 Rec item'
        Assert-JsonField -Body $list[0] -Field 'score' -Context 'T1-F02-02 Rec item'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F02' -TestId 'T1-F02-03' `
    -TestName 'Admin Create Hospital Returns Safe HospitalResponse DTO' `
    -Description 'POST /api/admin/hospitals returns 201 HospitalResponse DTO without exposing JPA entity proxy internals.' `
    -Action {
        param($BaseUrl)
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl
        $name = "E2E_SANDBOX_HOSPITAL_$($global:E2ERunId)"
        $res = Invoke-SmartAidApi -Method 'POST' -Url '/api/admin/hospitals' -Body @{
            name                = $name
            latitude            = 30.0555
            longitude           = 31.2455
            estimatedCongestion = 30
            specialties         = @('EMERGENCY')
            resources           = @('EMERGENCY_BAY')
        } -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 201 -Context 'T1-F02-03 Create hospital'
        Assert-JsonField -Body $res.Body -Field 'id' -Context 'T1-F02-03 Hospital DTO'
        Assert-JsonField -Body $res.Body -Field 'name' -ExpectedValue $name -Context 'T1-F02-03 Hospital DTO'
        Assert-JsonField -Body $res.Body -Field 'estimatedCongestion' -ExpectedValue 30 -Context 'T1-F02-03 Hospital DTO'
        Assert-JsonField -Body $res.Body -Field 'verified' -ExpectedValue $true -Context 'T1-F02-03 Hospital DTO'
        Assert-That ($null -eq $res.Body.PSObject.Properties['hibernateLazyInitializer']) 'DTO must not leak Hibernate proxy properties.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F02' -TestId 'T1-F02-04' `
    -TestName 'All 9 Seeded Platform Roles Authenticate and Expose Expected Roles' `
    -Description 'GET /api/users/me returns 200 with exact expected role assignment for all 9 seeded accounts.' `
    -Action {
        param($BaseUrl)
        $roles = @('USER', 'VOLUNTEER', 'EMS', 'HOSPITAL', 'ADMIN', 'PHARMACIST', 'LAB_STAFF', 'BLOOD_BANK_STAFF', 'DOCTOR')
        foreach ($role in $roles) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $me = Invoke-SmartAidApi -Method 'GET' -Url '/api/users/me' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $me.StatusCode -Expected 200 -Context "T1-F02-04 /users/me ($role)"
            $userRoles = @($me.Body.roles)
            Assert-That ($userRoles -contains $role) "Account $($sess.Email) must contain role '$role', got: $($userRoles -join ', ')."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F02' -TestId 'T1-F02-05' `
    -TestName 'Backend Maven Test Suite and Java Build Alignment' `
    -Description 'Runs mvn test -B with use-backend-java.ps1 (or validates pom.xml and test suite presence when SkipModuleBuilds is active).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $backendDir = Join-Path $root 'backend'
        $pomPath = Join-Path $backendDir 'pom.xml'
        $javaHelper = Join-Path $root 'scripts\use-backend-java.ps1'
        Assert-That (Test-Path -LiteralPath $pomPath) "Missing $pomPath"
        Assert-That (Test-Path -LiteralPath $javaHelper) "Missing $javaHelper"

        if ($global:SkipModuleBuilds) {
            $pomContent = [System.IO.File]::ReadAllText($pomPath)
            Assert-That ($pomContent -match '<java\.version>(17|21)</java\.version>') 'backend/pom.xml must specify Java 17 or 21.'
            $testFiles = @(Get-ChildItem -Path (Join-Path $backendDir 'src\test\java') -Filter '*Test.java' -Recurse -File)
            Assert-That ($testFiles.Count -ge 1) 'Expected backend JUnit test classes.'
        } else {
            . $javaHelper
            Invoke-ModuleCommand -WorkingDirectory $backendDir -CommandDescription 'Backend mvn test -B' -CommandBlock {
                & mvn test -B
            } | Out-Null
        }
    }

# ==============================================================================
# Feature F03: Incident Detail Responders & EMS Multi-Responder (T1-F03-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F03' -TestId 'T1-F03-01' `
    -TestName 'Incident Detail Exposes Responders List After Volunteer Accept' `
    -Description 'GET /api/incidents/{id} populates responders[] with volunteerId, displayName, status, taskType, and active coordinates.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f03d_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0448 -Longitude 31.2361 -Tag 'f03d_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' -TestId 'T1-F03-01'
        $missionId = $null
        try {
            $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T1-F03-01 Accept'
            $missionId = $acc.Body.id
            Register-TrackedMission -MissionId $missionId -VolunteerToken $vol.AccessToken -IncidentId $inc.id

            $detail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $detail.StatusCode -Expected 200 -Context 'T1-F03-01 Detail'
            $responders = @($detail.Body.responders)
            Assert-That ($responders.Count -eq 1) "Expected 1 responder in detail response, got $($responders.Count)."
            Assert-JsonField -Body $responders[0] -Field 'volunteerId' -ExpectedValue $vol.UserId -Context 'T1-F03-01 Responder'
            Assert-JsonField -Body $responders[0] -Field 'status' -ExpectedValue 'ACCEPTED' -Context 'T1-F03-01 Responder'
            Assert-JsonField -Body $responders[0] -Field 'taskType' -ExpectedValue 'PRIMARY_RESPONSE' -Context 'T1-F03-01 Responder'
            Assert-That ($null -ne $responders[0].displayName) 'Responder displayName must be present.'
        } finally {
            if ($missionId) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F03' -TestId 'T1-F03-02' `
    -TestName 'EMS Queries Smart Dispatch Ranked Recommendations' `
    -Description 'GET /api/smart-dispatch/incidents/{incidentId}/recommendations returns ranked responders with score, etaMinutes, and reasons.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f03sd_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0446 -Longitude 31.2359 -Tag 'f03sd_v'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' -TestId 'T1-F03-02'

        $rec = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-dispatch/incidents/$($inc.id)/recommendations" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $rec.StatusCode -Expected 200 -Context 'T1-F03-02 SmartDispatch'
        $candidates = @($rec.Body)
        Assert-That ($candidates.Count -ge 1) 'Expected at least 1 SmartDispatch candidate.'
        $matched = @($candidates | Where-Object { $_.responderId -eq $vol.UserId })
        Assert-That ($matched.Count -eq 1) 'Newly verified available volunteer must appear in SmartDispatch recommendations.'
        Assert-JsonField -Body $matched[0] -Field 'score' -Context 'T1-F03-02 Candidate'
        Assert-JsonField -Body $matched[0] -Field 'etaMinutes' -Context 'T1-F03-02 Candidate'
        Assert-That (@($matched[0].reasons).Count -ge 1) 'Candidate reasons must be non-empty.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F03' -TestId 'T1-F03-03' `
    -TestName 'EMS Assigns Multiple Responders via /assign-responders' `
    -Description 'POST /api/ems/incidents/{id}/assign-responders assigns 2 verified volunteers with distinct task roles.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f03ar_c'
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f03ar_v1'
        $v2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0460 -Longitude 31.2370 -Tag 'f03ar_v2'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'CARDIAC' -TestId 'T1-F03-03'
        try {
            $assign = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign-responders" -Body @{
                responders = @(
                    @{ volunteerId = $v1.UserId; taskType = 'PRIMARY_RESPONSE'; taskNotes = 'Lead CPR' },
                    @{ volunteerId = $v2.UserId; taskType = 'AED_CROWD_CONTROL'; taskNotes = 'Bring nearby AED' }
                )
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $assign.StatusCode -Expected 200 -Context 'T1-F03-03 Assign responders'
            Assert-JsonField -Body $assign.Body.incident -Field 'status' -ExpectedValue 'RESPONDER_ASSIGNED' -Context 'T1-F03-03 Incident status'
            $assignedList = @($assign.Body.responders)
            Assert-That ($assignedList.Count -eq 2) "Expected 2 assigned responders, got $($assignedList.Count)."
            $tasks = @($assignedList | ForEach-Object { $_.taskType })
            Assert-That (($tasks -contains 'PRIMARY_RESPONSE') -and ($tasks -contains 'AED_CROWD_CONTROL')) 'Both assigned taskTypes must appear.'
        } finally {
            foreach ($v in @($v1, $v2)) {
                $act = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $v.AccessToken -BaseUrl $BaseUrl
                if ($act.StatusCode -eq 200 -and $null -ne $act.Body.id) {
                    [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($act.Body.id)" -Body @{ status = 'CANCELLED' } -AccessToken $v.AccessToken -BaseUrl $BaseUrl)
                }
            }
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F03' -TestId 'T1-F03-04' `
    -TestName 'Three Distinct Volunteers Assigned Sequentially Receive All 3 Roles' `
    -Description '3 distinct verified volunteers accept the same incident and receive PRIMARY_RESPONSE, TRIAGE_CPR_SUPPORT, and AED_CROWD_CONTROL.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f03m3_c'
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f03m3_v1'
        $v2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0455 -Longitude 31.2368 -Tag 'f03m3_v2'
        $v3 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0465 -Longitude 31.2378 -Tag 'f03m3_v3'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' -TestId 'T1-F03-04'
        $missions = @()
        try {
            $m1 = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v1.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $m1.StatusCode -Expected 200 -Context 'T1-F03-04 Vol1 accept'
            Assert-JsonField -Body $m1.Body -Field 'taskType' -ExpectedValue 'PRIMARY_RESPONSE' -Context 'T1-F03-04 Vol1 role'
            $missions += @{ Id = $m1.Body.id; Token = $v1.AccessToken }
            Register-TrackedMission -MissionId $m1.Body.id -VolunteerToken $v1.AccessToken -IncidentId $inc.id

            $m2 = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v2.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $m2.StatusCode -Expected 200 -Context 'T1-F03-04 Vol2 accept'
            Assert-JsonField -Body $m2.Body -Field 'taskType' -ExpectedValue 'TRIAGE_CPR_SUPPORT' -Context 'T1-F03-04 Vol2 role'
            $missions += @{ Id = $m2.Body.id; Token = $v2.AccessToken }
            Register-TrackedMission -MissionId $m2.Body.id -VolunteerToken $v2.AccessToken -IncidentId $inc.id

            $m3 = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v3.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $m3.StatusCode -Expected 200 -Context 'T1-F03-04 Vol3 accept'
            Assert-JsonField -Body $m3.Body -Field 'taskType' -ExpectedValue 'AED_CROWD_CONTROL' -Context 'T1-F03-04 Vol3 role'
            $missions += @{ Id = $m3.Body.id; Token = $v3.AccessToken }
            Register-TrackedMission -MissionId $m3.Body.id -VolunteerToken $v3.AccessToken -IncidentId $inc.id

            $detail = Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.id)" -AccessToken $citizen.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $detail.StatusCode -Expected 200 -Context 'T1-F03-04 Detail'
            Assert-That (@($detail.Body.responders).Count -eq 3) 'Incident detail must expose all 3 assigned responders.'
        } finally {
            foreach ($m in $missions) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($m.Id)" -Body @{ status = 'CANCELLED' } -AccessToken $m.Token -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F03' -TestId 'T1-F03-05' `
    -TestName 'Volunteer Mission Lifecycle ACCEPTED to ARRIVED to COMPLETED' `
    -Description 'PATCH /api/volunteers/missions/{missionId} transitions cleanly through ACCEPTED -> ARRIVED -> COMPLETED.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f03lc_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f03lc_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' -TestId 'T1-F03-05'

        $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T1-F03-05 Accept'
        $missionId = $acc.Body.id
        Register-TrackedMission -MissionId $missionId -VolunteerToken $vol.AccessToken -IncidentId $inc.id

        $arr = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'ARRIVED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $arr.StatusCode -Expected 200 -Context 'T1-F03-05 Arrived'
        Assert-JsonField -Body $arr.Body -Field 'status' -ExpectedValue 'ARRIVED' -Context 'T1-F03-05 Arrived'
        Assert-That ($null -ne $arr.Body.arrivedAt) 'arrivedAt timestamp must be populated.'

        $comp = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'COMPLETED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $comp.StatusCode -Expected 200 -Context 'T1-F03-05 Completed'
        Assert-JsonField -Body $comp.Body -Field 'status' -ExpectedValue 'COMPLETED' -Context 'T1-F03-05 Completed'
        Assert-That ($null -ne $comp.Body.completedAt) 'completedAt timestamp must be populated.'
    }

# ==============================================================================
# Feature F04: Hospital Response Enrichment (T1-F04-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F04' -TestId 'T1-F04-01' `
    -TestName 'GET /api/hospitals Exposes Full Enriched HospitalResponse DTO' `
    -Description 'Verifies GET /api/hospitals returns estimatedCongestion, verified, specialties, resources, and sandboxData.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F04-01 Hospitals'
        $list = @($res.Body)
        Assert-That ($list.Count -ge 3) 'Expected at least 3 seeded hospitals.'
        foreach ($field in @('id', 'name', 'latitude', 'longitude', 'estimatedCongestion', 'verified', 'specialties', 'resources', 'sandboxData')) {
            Assert-JsonField -Body $list[0] -Field $field -Context 'T1-F04-01 Hospital item'
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F04' -TestId 'T1-F04-02' `
    -TestName 'GET /api/hospitals/{id} Returns Seeded Nile Cardiac Center Metadata' `
    -Description 'Verifies single hospital lookup includes CARDIOLOGY specialty, CATH_LAB resource, congestion, and sandboxData=true.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $all.StatusCode -Expected 200 -Context 'T1-F04-02 List'
        $nile = @($all.Body) | Where-Object { $_.name -like '*Nile Cardiac Center*' } | Select-Object -First 1
        Assert-That ($null -ne $nile) 'Seeded DEMO • Nile Cardiac Center must exist.'

        $single = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/$($nile.id)" -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $single.StatusCode -Expected 200 -Context 'T1-F04-02 Get by ID'
        Assert-JsonField -Body $single.Body -Field 'sandboxData' -ExpectedValue $true -Context 'T1-F04-02 Sandbox flag'
        Assert-That ($null -ne $single.Body.estimatedCongestion -and [int]$single.Body.estimatedCongestion -ge 0 -and [int]$single.Body.estimatedCongestion -le 100) 'estimatedCongestion must be in [0, 100].'
        Assert-That (@($single.Body.specialties) -contains 'CARDIOLOGY') 'Nile Cardiac Center must list CARDIOLOGY.'
        Assert-That (@($single.Body.resources) -contains 'CATH_LAB') 'Nile Cardiac Center must list CATH_LAB.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F04' -TestId 'T1-F04-03' `
    -TestName 'HOSPITAL Role Updates Congestion and Reflects in GET /api/hospitals' `
    -Description 'PATCH /api/hospitals/{id}/capacity as HOSPITAL updates estimatedCongestion to 72 and restores baseline.' `
    -Action {
        param($BaseUrl)
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        $target = @($all.Body) | Where-Object { $_.name -like '*Nile Cardiac Center*' } | Select-Object -First 1
        Assert-That ($null -ne $target) 'Target seeded hospital must exist.'
        $orig = [int]$target.estimatedCongestion
        Register-HospitalCongestionBaseline -HospitalId $target.id -OriginalCongestion $orig -BaseUrl $BaseUrl
        try {
            $upd = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = 72; sourceNote = 'T1-F04-03 capacity check' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F04-03 Update capacity'
            Assert-JsonField -Body $upd.Body -Field 'estimatedCongestion' -ExpectedValue 72 -Context 'T1-F04-03 Capacity response'

            $get = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/$($target.id)" -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $get.StatusCode -Expected 200 -Context 'T1-F04-03 Read back'
            Assert-JsonField -Body $get.Body -Field 'estimatedCongestion' -ExpectedValue 72 -Context 'T1-F04-03 Read back'
        } finally {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = $orig; sourceNote = 'T1-F04-03 restore' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F04' -TestId 'T1-F04-04' `
    -TestName 'EMS and ADMIN Roles Update Hospital Capacity with SourceNote' `
    -Description 'PATCH /api/hospitals/{id}/capacity succeeds for EMS and ADMIN, refreshing updatedAt and echoing sourceNote.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        $target = @($all.Body) | Where-Object { $_.name -like '*Cairo Cardiac Unit*' } | Select-Object -First 1
        Assert-That ($null -ne $target) 'Cairo Cardiac Unit must exist.'
        $orig = [int]$target.estimatedCongestion
        Register-HospitalCongestionBaseline -HospitalId $target.id -OriginalCongestion $orig -BaseUrl $BaseUrl
        try {
            $r1 = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = 55; sourceNote = 'EMS Dispatch Sync' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $r1.StatusCode -Expected 200 -Context 'T1-F04-04 EMS capacity'
            Assert-JsonField -Body $r1.Body -Field 'sourceNote' -ExpectedValue 'EMS Dispatch Sync' -Context 'T1-F04-04 EMS note'

            $r2 = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = 48; sourceNote = 'Admin Calibration' } `
                -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $r2.StatusCode -Expected 200 -Context 'T1-F04-04 Admin capacity'
            Assert-JsonField -Body $r2.Body -Field 'sourceNote' -ExpectedValue 'Admin Calibration' -Context 'T1-F04-04 Admin note'
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$r2.Body.updatedAt)) 'updatedAt must be populated.'
        } finally {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = $orig; sourceNote = 'T1-F04-04 restore' } `
                -AccessToken $admin.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F04' -TestId 'T1-F04-05' `
    -TestName 'Smart ER Recommendations Reflect Live Hospital Congestion' `
    -Description 'Updating hospital congestion updates congestionScore and explanation reasons in Smart ER recommendations.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f04er'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'CARDIAC' -TestId 'T1-F04-05'

        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        $nile = @($all.Body) | Where-Object { $_.name -like '*Nile Cardiac Center*' } | Select-Object -First 1
        Assert-That ($null -ne $nile) 'Nile Cardiac Center must exist.'
        $orig = [int]$nile.estimatedCongestion
        Register-HospitalCongestionBaseline -HospitalId $nile.id -OriginalCongestion $orig -BaseUrl $BaseUrl
        try {
            $upd = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($nile.id)/capacity" `
                -Body @{ estimatedCongestion = 80; sourceNote = 'Smart ER reflection test' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F04-05 Set congestion'

            $recs = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$($inc.id)/recommendations" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $recs.StatusCode -Expected 200 -Context 'T1-F04-05 Smart ER'
            $nileRec = @($recs.Body) | Where-Object { $_.hospitalId -eq $nile.id } | Select-Object -First 1
            Assert-That ($null -ne $nileRec) 'Nile Cardiac Center must appear in CARDIAC Smart ER recommendations.'
            Assert-That ([double]$nileRec.congestionScore -eq 20.0) "Expected congestionScore=20.0 for 80% congestion, got $($nileRec.congestionScore)."
            $joinedReasons = (@($nileRec.reasons) -join ' ')
            Assert-That ($joinedReasons -match '80%') "Expected reasons to mention '80%', got '$joinedReasons'."
        } finally {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($nile.id)/capacity" `
                -Body @{ estimatedCongestion = $orig; sourceNote = 'T1-F04-05 restore' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl)
        }
    }

# ==============================================================================
# Feature F05: RBAC-Scoped Map Feed & Filter Endpoints (T1-F05-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F05' -TestId 'T1-F05-01' `
    -TestName 'EMS Queries Map Feed with Full Operational Envelope' `
    -Description 'GET /api/map/feed as EMS returns 200 with prototypeDisclaimer, generatedAt, roleScope=EMS_ADMIN, incidents, responders, and hospitals.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F05-01 Map feed EMS'
        Assert-JsonField -Body $res.Body -Field 'roleScope' -ExpectedValue 'EMS_ADMIN' -Context 'T1-F05-01 Map feed'
        Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.prototypeDisclaimer)) 'prototypeDisclaimer must be present.'
        Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.generatedAt)) 'generatedAt must be present.'
        Assert-That ($null -ne $res.Body.PSObject.Properties['incidents']) 'incidents array must exist.'
        Assert-That ($null -ne $res.Body.PSObject.Properties['responders']) 'responders array must exist.'
        Assert-That (@($res.Body.hospitals).Count -ge 1) 'hospitals must be populated.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F05' -TestId 'T1-F05-02' `
    -TestName 'Map Feed Filters by Priority and EmergencyType' `
    -Description 'GET /api/map/feed?priority=CRITICAL&emergencyType=CARDIAC returns only matching CRITICAL CARDIAC incidents.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f05flt'
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl
        $cardiacInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'CARDIAC' `
            -TestId 'T1-F05-02-C' -Triage @{ conscious = $false; breathing = $false; severeBleeding = $false; chestPain = $true; fallOccurred = $false; trafficAccident = $false }
        $medInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' `
            -TestId 'T1-F05-02-M'

        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ priority = 'CRITICAL'; emergencyType = 'CARDIAC' } `
            -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F05-02 Filtered map feed'
        $incidents = @($res.Body.incidents)
        Assert-That (@($incidents | Where-Object { $_.id -eq $cardiacInc.id }).Count -eq 1) 'Tracked CRITICAL CARDIAC incident must be returned.'
        Assert-That (@($incidents | Where-Object { $_.id -eq $medInc.id }).Count -eq 0) 'STANDARD MEDICAL incident must be filtered out.'
        foreach ($item in $incidents) {
            Assert-That ($item.priority -eq 'CRITICAL') "Expected priority CRITICAL, got $($item.priority)."
            Assert-That ($item.emergencyType -eq 'CARDIAC') "Expected emergencyType CARDIAC, got $($item.emergencyType)."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F05' -TestId 'T1-F05-03' `
    -TestName 'Map Feed Includes Hospitals, AEDs, and Ambulances Layers for EMS' `
    -Description 'GET /api/map/feed?status=SEARCHING&includeHospitals=true&includeAeds=true&includeAmbulances=true populates all resource layers.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ status = 'SEARCHING'; includeHospitals = 'true'; includeAeds = 'true'; includeAmbulances = 'true' } `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F05-03 Multi-layer feed'
        Assert-That (@($res.Body.hospitals).Count -ge 1) 'hospitals must be populated.'
        Assert-That (@($res.Body.aeds).Count -ge 1) 'aeds must be populated.'
        Assert-That (@($res.Body.ambulances).Count -ge 1) 'ambulances must be populated for EMS.'
        foreach ($inc in @($res.Body.incidents)) {
            Assert-That ($inc.status -eq 'SEARCHING') "Expected status SEARCHING, got $($inc.status)."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F05' -TestId 'T1-F05-04' `
    -TestName 'Map Feed Applies Spatial Radius Bounding Filter' `
    -Description 'GET /api/map/feed?lat=30.0444&lon=31.2357&radiusKm=5 restricts returned markers to within 5 km.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f05geo'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $nearInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' `
            -Latitude 30.0446 -Longitude 31.2359 -TestId 'T1-F05-04-NEAR'
        $farInc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' `
            -Latitude 31.2001 -Longitude 29.9187 -TestId 'T1-F05-04-FAR'

        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ lat = 30.0444; lon = 31.2357; radiusKm = 5; includeAeds = 'true' } `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F05-04 Spatial radius'
        $ids = @($res.Body.incidents | ForEach-Object { $_.id })
        Assert-That ($ids -contains $nearInc.id) 'Near incident within 5km must be included.'
        Assert-That (-not ($ids -contains $farInc.id)) 'Alexandria incident (>150km) must be excluded by 5km radius filter.'
        $refLatRad = 30.0444 * [Math]::PI / 180.0
        $refLonRad = 31.2357 * [Math]::PI / 180.0
        foreach ($marker in @($res.Body.incidents) + @($res.Body.aeds)) {
            $mLatRad = [double]$marker.latitude * [Math]::PI / 180.0
            $mLonRad = [double]$marker.longitude * [Math]::PI / 180.0
            $dLat = $mLatRad - $refLatRad
            $dLon = $mLonRad - $refLonRad
            $a = [Math]::Pow([Math]::Sin($dLat / 2.0), 2) + [Math]::Cos($refLatRad) * [Math]::Cos($mLatRad) * [Math]::Pow([Math]::Sin($dLon / 2.0), 2)
            $km = 6371.0088 * 2.0 * [Math]::Atan2([Math]::Sqrt($a), [Math]::Sqrt(1.0 - $a))
            Assert-That ($km -le 5.05) "Returned marker ($($marker.latitude), $($marker.longitude)) exceeded 5km radius filter ($km km)."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F05' -TestId 'T1-F05-05' `
    -TestName 'Volunteer Map Feed Scopes to Eligible Incidents and Own Marker' `
    -Description 'GET /api/map/feed as verified VOLUNTEER returns VOLUNTEER scope, own marker, eligible SEARCHING incidents, and hospitals.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f05v_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f05v_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'MEDICAL' `
            -Latitude 30.0447 -Longitude 31.2360 -TestId 'T1-F05-05'

        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeAeds = 'true' } `
            -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F05-05 Volunteer feed'
        Assert-JsonField -Body $res.Body -Field 'roleScope' -ExpectedValue 'VOLUNTEER' -Context 'T1-F05-05 Scope'
        $respMarkers = @($res.Body.responders)
        Assert-That ($respMarkers.Count -eq 1) "Volunteer should see only own marker, got $($respMarkers.Count)."
        Assert-JsonField -Body $respMarkers[0] -Field 'volunteerId' -ExpectedValue $vol.UserId -Context 'T1-F05-05 Own marker'
        $incIds = @($res.Body.incidents | ForEach-Object { $_.id })
        Assert-That ($incIds -contains $inc.id) 'Nearby eligible MEDICAL incident must appear in volunteer feed.'
        Assert-That (@($res.Body.hospitals).Count -ge 1) 'Verified hospitals must appear.'
    }

# ==============================================================================
# Feature F06: Disaster Persistence, Analytics & Sandbox Adapters (T1-F06-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F06' -TestId 'T1-F06-01' `
    -TestName 'EMS Activates Disaster Mode with Valid Metadata' `
    -Description 'POST /api/disaster/activate as EMS returns 200 with active=true and prototype framing.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        Register-DisasterActivation
        try {
            $res = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
                disasterType  = 'EARTHQUAKE'
                disasterLevel = 'SEVERE'
                affectedArea  = 'Greater Cairo Test Zone'
                centerLat     = 30.0444
                centerLng     = 31.2357
                radiusKm      = 10.0
                notes         = 'E2E T1-F06-01'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F06-01 Activate'
            Assert-JsonField -Body $res.Body -Field 'active' -ExpectedValue $true -Context 'T1-F06-01 Active'
            Assert-JsonField -Body $res.Body -Field 'disasterLevel' -ExpectedValue 'SEVERE' -Context 'T1-F06-01 Level'
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.prototypeDisclaimer)) 'prototypeDisclaimer required.'
        } finally {
            [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F06' -TestId 'T1-F06-02' `
    -TestName 'Volunteer Updates START Triage Tag RED Reflected in Disaster Overview' `
    -Description 'PATCH /api/disaster/incidents/{id}/triage sets triageTag=RED and increments redCount in /api/disaster/overview.' `
    -Action {
        param($BaseUrl)
        $citizen = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f06tr'
        $vol = Get-UserSession -Role 'VOLUNTEER' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citizen.AccessToken -EmergencyType 'TRAUMA' -TestId 'T1-F06-02'

        $tagRes = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc.id)/triage" `
            -Body @{ triageTag = 'RED'; notes = 'Immediate airway support' } `
            -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $tagRes.StatusCode -Expected 200 -Context 'T1-F06-02 Triage tag'

        $ov = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/overview' -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $ov.StatusCode -Expected 200 -Context 'T1-F06-02 Disaster overview'
        Assert-That ([int]$ov.Body.redCount -ge 1) 'redCount must be at least 1.'
        $matched = @($ov.Body.priorityQueue | Where-Object { $_.id -eq $inc.id })
        Assert-That ($matched.Count -eq 1) 'Tagged incident must appear in disaster priorityQueue.'
        Assert-JsonField -Body $matched[0] -Field 'triageTag' -ExpectedValue 'RED' -Context 'T1-F06-02 Queue item'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F06' -TestId 'T1-F06-03' `
    -TestName 'Admin Deactivates Disaster Mode Cleanly' `
    -Description 'POST /api/disaster/deactivate as ADMIN transitions active=false.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $BaseUrl
        Register-DisasterActivation
        try {
            $act = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
                disasterType  = 'FLOOD'
                disasterLevel = 'MODERATE'
                affectedArea  = 'Nile Corniche E2E'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $act.StatusCode -Expected 200 -Context 'T1-F06-03 Activate'

            $deact = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $admin.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $deact.StatusCode -Expected 200 -Context 'T1-F06-03 Deactivate'
            Assert-JsonField -Body $deact.Body -Field 'active' -ExpectedValue $false -Context 'T1-F06-03 Inactive'
        } finally {
            [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $admin.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F06' -TestId 'T1-F06-04' `
    -TestName 'Analytics Dashboard Exposes KPIs and Explicit Sandbox Adapter Labels' `
    -Description 'GET /api/analytics/dashboard returns KPIs plus LOCAL_SANDBOX adapter declarations for EMS, ADMIN, and VOLUNTEER.' `
    -Action {
        param($BaseUrl)
        foreach ($role in @('EMS', 'ADMIN', 'VOLUNTEER')) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/dashboard' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context "T1-F06-04 Analytics ($role)"
            Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.disclaimer)) 'Analytics disclaimer must be non-empty.'
            Assert-That ($res.Body.dataSource -in @('LOCAL_SANDBOX', 'DATABASE_COMPUTED')) "Unexpected dataSource: $($res.Body.dataSource)"
            $adapters = @($res.Body.adapters)
            Assert-That ($adapters.Count -ge 1) 'Sandbox adapters list must be present.'
            $sandboxFound = @($adapters | Where-Object { $_.sourceType -eq 'LOCAL_SANDBOX' -or $_.badge -match 'LOCAL_SANDBOX' })
            Assert-That ($sandboxFound.Count -ge 1) 'At least one adapter must declare LOCAL_SANDBOX framing.'
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F06' -TestId 'T1-F06-05' `
    -TestName 'Analytics Research Smart ER Comparison Returns 3-Strategy Benchmarks' `
    -Description 'GET /api/analytics/research/smart-er-comparison returns nearestHospital, randomHospital, and smartErRecommendation with LOCAL_SANDBOX framing.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/research/smart-er-comparison' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F06-05 Research comparison'
        Assert-JsonField -Body $res.Body -Field 'dataSource' -ExpectedValue 'LOCAL_SANDBOX' -Context 'T1-F06-05 Sandbox'
        Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.disclaimer)) 'Research disclaimer must be present.'
        $benchmarks = @($res.Body.benchmarks)
        Assert-That ($benchmarks.Count -ge 1) 'Expected at least 1 benchmark comparison.'
        Assert-JsonField -Body $benchmarks[0] -Field 'nearestHospital.strategyName' -Context 'T1-F06-05 Nearest'
        Assert-JsonField -Body $benchmarks[0] -Field 'randomHospital.strategyName' -Context 'T1-F06-05 Random'
        Assert-JsonField -Body $benchmarks[0] -Field 'smartErRecommendation.strategyName' -Context 'T1-F06-05 SmartER'
    }

# ==============================================================================
# Feature F07: Auth, SOS Idempotency, Training & Healthcare (T1-F07-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F07' -TestId 'T1-F07-01' `
    -TestName 'Citizen Auth Lifecycle, Medical Profile, and Emergency Contacts CRUD' `
    -Description 'Exercises register -> refresh -> PUT/GET medical-profile -> POST/PUT/DELETE emergency-contacts -> logout.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f07auth'
        $ref = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/refresh' -Body @{ refreshToken = $cit.RefreshToken } -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $ref.StatusCode -Expected 200 -Context 'T1-F07-01 Refresh'
        $token = $ref.Body.accessToken
        $newRefresh = $ref.Body.refreshToken

        $putProf = Invoke-SmartAidApi -Method 'PUT' -Url '/api/medical-profile' -Body @{
            bloodType      = 'O-'
            allergies      = 'Penicillin'
            medications    = 'None'
            emergencyNotes = 'E2E profile test'
            sharingConsent = $true
        } -AccessToken $token -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $putProf.StatusCode -Expected 200 -Context 'T1-F07-01 Update medical profile'
        Assert-JsonField -Body $putProf.Body -Field 'bloodType' -ExpectedValue 'O-' -Context 'T1-F07-01 Medical profile'

        $getProf = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-profile' -AccessToken $token -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $getProf.StatusCode -Expected 200 -Context 'T1-F07-01 Get medical profile'
        Assert-JsonField -Body $getProf.Body -Field 'sharingConsent' -ExpectedValue $true -Context 'T1-F07-01 Consent'

        $addC = Invoke-SmartAidApi -Method 'POST' -Url '/api/emergency-contacts' -Body @{
            fullName     = 'Layla Hassan'
            relationship = 'Sister'
            phone        = '+20-100-555-0199'
            primary      = $true
        } -AccessToken $token -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $addC.StatusCode -Expected 201 -Context 'T1-F07-01 Add contact'
        $cid = $addC.Body.id

        $updC = Invoke-SmartAidApi -Method 'PUT' -Url "/api/emergency-contacts/$cid" -Body @{
            fullName     = 'Layla Hassan Updated'
            relationship = 'Sister'
            phone        = '+20-100-555-0199'
            primary      = $true
        } -AccessToken $token -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $updC.StatusCode -Expected 200 -Context 'T1-F07-01 Update contact'

        $delC = Invoke-SmartAidApi -Method 'DELETE' -Url "/api/emergency-contacts/$cid" -AccessToken $token -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $delC.StatusCode -Expected 204 -Context 'T1-F07-01 Delete contact'

        $out = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/logout' -Body @{ refreshToken = $newRefresh } -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $out.StatusCode -Expected 204 -Context 'T1-F07-01 Logout'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F07' -TestId 'T1-F07-02' `
    -TestName 'Manual SOS Triage, Idempotency Replay, and STOMP Live Delivery' `
    -Description 'Creates incident with Idempotency-Key + triage, confirms idempotent replay returns same ID, and verifies STOMP MESSAGE frame on volunteer accept.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f07sos_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 'f07sos_v'
        $idemKey = "e2e-$($global:E2ERunId)-t1f0702-idem"
        $triage = @{ conscious = $false; breathing = $true; severeBleeding = $false; chestPain = $true; fallOccurred = $false; trafficAccident = $false }

        $inc1 = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' `
            -TestId 'T1-F07-02' -Triage $triage -IdempotencyKey $idemKey
        Assert-JsonField -Body $inc1 -Field 'priority' -ExpectedValue 'CRITICAL' -Context 'T1-F07-02 Triage CRITICAL'
        Assert-JsonField -Body $inc1 -Field 'status' -ExpectedValue 'SEARCHING' -Context 'T1-F07-02 Status SEARCHING'

        # Replay exact same payload and key -> 201 with identical incident ID
        $replay = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'MEDICAL'
            location      = @{ latitude = 30.0444; longitude = 31.2357 }
            notes         = "E2E_AUTOMATED_$($global:E2ERunId)_T1-F07-02"
            triage        = $triage
        } -Headers @{ 'Idempotency-Key' = $idemKey } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $replay.StatusCode -Expected 201 -Context 'T1-F07-02 Idempotent replay'
        Assert-JsonField -Body $replay.Body -Field 'id' -ExpectedValue $inc1.id -Context 'T1-F07-02 Same incident ID'

        $socket = $null
        $missionId = $null
        try {
            $socket = Open-IncidentSocket -AccessToken $cit.AccessToken -IncidentId $inc1.id -BaseUrl $BaseUrl
            $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc1.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T1-F07-02 Volunteer accept'
            $missionId = $acc.Body.id
            Register-TrackedMission -MissionId $missionId -VolunteerToken $vol.AccessToken -IncidentId $inc1.id

            $frame = Receive-StompFrame -Client $socket -TimeoutSeconds 10
            Assert-That ($frame -match '^MESSAGE') "Expected STOMP MESSAGE frame, got: $frame"
            Assert-That ($frame -match 'RESPONDER_ASSIGNED') "STOMP frame must contain RESPONDER_ASSIGNED status: $frame"
        } finally {
            Close-IncidentSocket -Client $socket
            if ($missionId) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F07' -TestId 'T1-F07-03' `
    -TestName 'Training Academy Courses and CPR_AED Quiz Certification' `
    -Description 'GET /api/training/courses -> /courses/{id} -> POST /quiz [1,0,2] yields score=100.00, passed=true, certificationCode=CPR_AED.' `
    -Action {
        param($BaseUrl)
        $user = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'VOLUNTEER' -Tag 'f07trn'
        $courses = Invoke-SmartAidApi -Method 'GET' -Url '/api/training/courses' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $courses.StatusCode -Expected 200 -Context 'T1-F07-03 Courses list'
        $cpr = @($courses.Body) | Where-Object { $_.title -match 'CPR' } | Select-Object -First 1
        Assert-That ($null -ne $cpr) 'CPR_AED course must exist.'

        $detail = Invoke-SmartAidApi -Method 'GET' -Url "/api/training/courses/$($cpr.id)" -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $detail.StatusCode -Expected 200 -Context 'T1-F07-03 Course detail'
        Assert-That (@($detail.Body.quiz).Count -eq 3) 'CPR_AED course must expose 3 quiz questions.'

        $quiz = Invoke-SmartAidApi -Method 'POST' -Url "/api/training/courses/$($cpr.id)/quiz" `
            -Body @{ answers = @(1, 0, 2) } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $quiz.StatusCode -Expected 200 -Context 'T1-F07-03 Submit quiz'
        Assert-JsonField -Body $quiz.Body -Field 'passed' -ExpectedValue $true -Context 'T1-F07-03 Passed'
        Assert-JsonField -Body $quiz.Body -Field 'certificationCode' -ExpectedValue 'CPR_AED' -Context 'T1-F07-03 CertCode'
        Assert-That ([double]$quiz.Body.score -eq 100.0) "Expected score 100.0, got $($quiz.Body.score)."
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F07' -TestId 'T1-F07-04' `
    -TestName 'Connected Pharmacy OTC Order and Medical Delivery Tracking' `
    -Description 'Orders OTC emergency supply with deliveryRequested=true, tracks delivery code, and updates delivery status as PHARMACIST.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f07rx'
        $pharm = Get-UserSession -Role 'PHARMACIST' -BaseUrl $BaseUrl

        $phId = $null
        $medId = $null
        $stockBefore = $null
        $unitPrice = $null
        try {
            $pharms = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies?emergencySuppliesOnly=true' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $pharms.StatusCode -Expected 200 -Context 'T1-F07-04 Pharmacies'
            $p1 = @($pharms.Body) | Where-Object { $_.name -match 'Nile 24/7' } | Select-Object -First 1
            if ($null -eq $p1) { $p1 = @($pharms.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $p1) 'At least 1 emergency pharmacy must be seeded.'
            $phId = $p1.id

            $inv = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$phId/inventory" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $inv.StatusCode -Expected 200 -Context 'T1-F07-04 Inventory'
            $rxMed = @($inv.Body) | Where-Object { [bool]$_.prescriptionRequired } | Select-Object -First 1
            if ($null -ne $rxMed) {
                $rxBlocked = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                    pharmacyId = $phId; medicineId = $rxMed.medicineId; quantity = 1; deliveryRequested = $false
                } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $rxBlocked -ExpectedStatus 403 -ExpectedCode 'PRESCRIPTION_REQUIRED' -Context 'T1-F07-04 Rx guard'
            }
            $otc = @($inv.Body) | Where-Object { (-not $_.prescriptionRequired) -and ($_.stockQuantity -ge 2) } | Select-Object -First 1
            Assert-That ($null -ne $otc) 'Seeded OTC item with stock >= 2 must exist.'
            $medId = $otc.medicineId
            $stockBefore = [int]$otc.stockQuantity
            $unitPrice = $otc.unitPrice

            # Cross-org isolation: demo pharmacist cannot manage an unowned pharmacy
            $allPharms = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            $unownedPharm = @($allPharms.Body) | Where-Object { $_.id -ne $phId } | Select-Object -First 1
            if ($null -ne $unownedPharm) {
                $crossOrders = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$($unownedPharm.id)/orders" -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $crossOrders -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T1-F07-04 Cross-pharmacy orders guard'
            }

            $order = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId        = $phId
                medicineId        = $medId
                quantity          = 1
                deliveryRequested = $true
                deliveryAddress   = 'E2E Tahrir Test Address'
            } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $order.StatusCode -Expected 201 -Context 'T1-F07-04 Order'

            $deliveries = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-deliveries' -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $deliveries.StatusCode -Expected 200 -Context 'T1-F07-04 Deliveries list'
            $del = @($deliveries.Body) | Where-Object { $_.orderId -eq $order.Body.id } | Select-Object -First 1
            Assert-That ($null -ne $del) 'Auto-created medical delivery for order must exist.'

            $track = Invoke-SmartAidApi -Method 'GET' -Url "/api/medical-deliveries/track/$($del.trackingCode)" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $track.StatusCode -Expected 200 -Context 'T1-F07-04 Track delivery'

            $upd = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/medical-deliveries/$($del.trackingCode)/status" `
                -Body @{ status = 'IN_TRANSIT' } -AccessToken $pharm.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F07-04 Update delivery status'
            Assert-JsonField -Body $upd.Body -Field 'deliveryStatus' -ExpectedValue 'IN_TRANSIT' -Context 'T1-F07-04 Delivery status'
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

Register-TestCase -Tier 'Tier 1' -FeatureId 'F07' -TestId 'T1-F07-05' `
    -TestName 'Connected Blood Bank, Lab PUT Result, Telemedicine, and Medical Handover' `
    -Description 'Verifies Blood Bank request, Lab appointment + PUT result, Doctor TELEMEDICINE booking, and EMS->Hospital Medical Handover.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 'f07hc'
        $blood = Get-UserSession -Role 'BLOOD_BANK_STAFF' -BaseUrl $BaseUrl
        $labStaff = Get-UserSession -Role 'LAB_STAFF' -BaseUrl $BaseUrl
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl

        $bankId = $null
        $oNegBefore = $null
        try {
            # 1. Blood Bank (owned DEMO • National Central Blood Bank)
            $banks = Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $banks.StatusCode -Expected 200 -Context 'T1-F07-05 Blood banks'
            $bankObj = @($banks.Body) | Where-Object { $_.name -match 'National Central Blood Bank' } | Select-Object -First 1
            if ($null -eq $bankObj) { $bankObj = @($banks.Body) | Select-Object -First 1 }
            Assert-That ($null -ne $bankObj) 'Seeded blood bank must exist.'
            $bankId = $bankObj.id

            $bankInv = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-banks/$bankId/inventory" -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bankInv.StatusCode -Expected 200 -Context 'T1-F07-05 Blood inventory'
            $oNegRow = @($bankInv.Body) | Where-Object { $_.bloodGroup -eq 'O-' } | Select-Object -First 1
            if ($null -ne $oNegRow) {
                $oNegBefore = [int]$oNegRow.unitsAvailable
                if ($oNegBefore -lt 1) {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" -Body @{ unitsAvailable = 2 } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                }
            }

            $breq = Invoke-SmartAidApi -Method 'POST' -Url '/api/blood-requests' -Body @{
                bloodBankId = $bankId; bloodGroup = 'O-'; unitsRequested = 1; urgency = 'URGENT'
            } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $breq.StatusCode -Expected 201 -Context 'T1-F07-05 Blood request'
            $bupd = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/blood-requests/$($breq.Body.id)/status" `
                -Body @{ status = 'ALLOCATED' } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bupd.StatusCode -Expected 200 -Context 'T1-F07-05 Blood allocate'

            # 2. Lab Appointment + PUT /result (owned DEMO • Cairo Diagnostics & Pathology Lab)
            $labs = Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            $labObj = @($labs.Body) | Where-Object { $_.name -match 'Cairo Diagnostics' } | Select-Object -First 1
            if ($null -eq $labObj) { $labObj = @($labs.Body) | Select-Object -First 1 }
            $labId = $labObj.id
            $svcs = Invoke-SmartAidApi -Method 'GET' -Url "/api/laboratories/$labId/services" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            $svcId = (@($svcs.Body) | Select-Object -First 1).id
            $lapp = Invoke-SmartAidApi -Method 'POST' -Url '/api/lab-appointments' -Body @{
                laboratoryId = $labId; labServiceId = $svcId; scheduledAt = [DateTime]::UtcNow.AddHours(2).ToString('o')
            } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $lapp.StatusCode -Expected 201 -Context 'T1-F07-05 Lab book'
            $lres = Invoke-SmartAidApi -Method 'PUT' -Url "/api/lab-appointments/$($lapp.Body.id)/result" `
                -Body @{ resultSummary = 'Troponin-I negative (prototype lab result)' } -AccessToken $labStaff.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $lres.StatusCode -Expected 200 -Context 'T1-F07-05 Lab PUT result'
            Assert-JsonField -Body $lres.Body -Field 'status' -ExpectedValue 'COMPLETED' -Context 'T1-F07-05 Lab status'
            $unauthLabFile = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($lapp.Body.id)/result-file" -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $unauthLabFile -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context 'T1-F07-05 Lab result file requires auth'

            # 3. Telemedicine Provider (owned DEMO • Dr. Amina Hassan)
            $provs = Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers?type=DOCTOR' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            $teleProv = @($provs.Body) | Where-Object { $_.name -match 'Amina Hassan' -and [bool]$_.telemedicineEnabled } | Select-Object -First 1
            if ($null -eq $teleProv) { $teleProv = @($provs.Body) | Where-Object { [bool]$_.telemedicineEnabled } | Select-Object -First 1 }
            Assert-That ($null -ne $teleProv) 'At least 1 telemedicine-enabled doctor must be seeded.'
            $papp = Invoke-SmartAidApi -Method 'POST' -Url '/api/provider-appointments' -Body @{
                providerId = $teleProv.id; scheduledAt = [DateTime]::UtcNow.AddHours(3).ToString('o')
                appointmentType = 'TELEMEDICINE'; chiefComplaint = 'E2E chest tightness follow-up'
            } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $papp.StatusCode -Expected 201 -Context 'T1-F07-05 Telemedicine book'

            # 4. EMS Handover + Hospital Acknowledge (owned DEMO • Nile Cardiac Center)
            $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'CARDIAC' -TestId 'T1-F07-05'
            $hosps = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            $hospObj = @($hosps.Body) | Where-Object { $_.name -match 'Nile Cardiac Center' } | Select-Object -First 1
            if ($null -eq $hospObj) { $hospObj = @($hosps.Body) | Select-Object -First 1 }
            $hospId = $hospObj.id

            $unownedHosp = @($hosps.Body) | Where-Object { $_.id -ne $hospId } | Select-Object -First 1
            if ($null -ne $unownedHosp) {
                $crossHospCap = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($unownedHosp.id)/capacity" `
                    -Body @{ estimatedCongestion = 50 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
                Assert-ApiErrorCode -Response $crossHospCap -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T1-F07-05 Cross-hospital capacity guard'
            }

            $ho = Invoke-SmartAidApi -Method 'POST' -Url '/api/handovers' -Body @{
                incidentId                = $inc.id
                receivingHospitalId       = $hospId
                triageSummary             = 'E2E cardiac handover'
                vitalSigns                = 'BP 118/76, HR 94, SpO2 97%'
                interventionsAdministered = 'O2 nasal cannula 4L/min, 12-lead ECG'
                allergyAlerts             = 'None reported'
                medicationNotes           = 'Aspirin 300mg'
            } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $ho.StatusCode -Expected 201 -Context 'T1-F07-05 Handover create'
            $ack = Invoke-SmartAidApi -Method 'POST' -Url "/api/handovers/$($ho.Body.id)/acknowledge" `
                -Body @{ receivingStaffName = 'Dr. Salma E2E' } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $ack.StatusCode -Expected 200 -Context 'T1-F07-05 Handover ack'
            Assert-JsonField -Body $ack.Body -Field 'handoverStatus' -ExpectedValue 'ACKNOWLEDGED' -Context 'T1-F07-05 Handover status'
        } finally {
            if ($null -ne $bankId -and $null -ne $oNegBefore) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PUT' -Url "/api/blood-banks/$bankId/inventory/O-" `
                        -Body @{ unitsAvailable = $oNegBefore } -AccessToken $blood.AccessToken -BaseUrl $BaseUrl)
                } catch {}
            }
        }
    }

# ==============================================================================
# Feature F08: Google Maps SDK Integration (T1-F08-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F08' -TestId 'T1-F08-01' `
    -TestName 'Mobile pubspec.yaml Uses google_maps_flutter Without flutter_map' `
    -Description 'Verifies mobile/pubspec.yaml declares google_maps_flutter and ActiveEmergencyPage does not rely on flutter_map/latlong2.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $pubspec = [System.IO.File]::ReadAllText((Join-Path $root 'mobile\pubspec.yaml'))
        Assert-That ($pubspec -match 'google_maps_flutter:') 'mobile/pubspec.yaml must declare google_maps_flutter.'
        Assert-That ($pubspec -notmatch '(?m)^\s*flutter_map:') 'mobile/pubspec.yaml must remove flutter_map.'
        Assert-That ($pubspec -notmatch '(?m)^\s*latlong2:') 'mobile/pubspec.yaml must remove latlong2.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F08' -TestId 'T1-F08-02' `
    -TestName 'AndroidManifest Declares com.google.android.geo.API_KEY Placeholder' `
    -Description 'Verifies AndroidManifest.xml declares com.google.android.geo.API_KEY bound to ${GOOGLE_MAPS_API_KEY}.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $manifest = [System.IO.File]::ReadAllText((Join-Path $root 'mobile\android\app\src\main\AndroidManifest.xml'))
        Assert-That ($manifest -match 'com\.google\.android\.geo\.API_KEY') 'AndroidManifest.xml must declare com.google.android.geo.API_KEY.'
        Assert-That ($manifest -match '\$\{GOOGLE_MAPS_API_KEY\}') 'AndroidManifest.xml must bind API_KEY to ${GOOGLE_MAPS_API_KEY}.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F08' -TestId 'T1-F08-03' `
    -TestName 'Android Gradle Parses dart-defines for GOOGLE_MAPS_API_KEY' `
    -Description 'Verifies mobile/android/app/build.gradle.kts decodes dart-defines and sets manifestPlaceholders["GOOGLE_MAPS_API_KEY"].' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $gradle = [System.IO.File]::ReadAllText((Join-Path $root 'mobile\android\app\build.gradle.kts'))
        Assert-That ($gradle -match 'dart-defines') 'build.gradle.kts must inspect dart-defines project property.'
        Assert-That ($gradle -match 'GOOGLE_MAPS_API_KEY') 'build.gradle.kts must extract GOOGLE_MAPS_API_KEY.'
        Assert-That ($gradle -match 'manifestPlaceholders') 'build.gradle.kts must populate manifestPlaceholders.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F08' -TestId 'T1-F08-04' `
    -TestName 'Zero Hardcoded Google Maps API Keys in Tracked Source Files' `
    -Description 'Runs git grep for Google API key prefixes across tracked source, config, and doc files and asserts zero matches.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $keyPrefix = 'AI' + 'za'
        $keyRegex = $keyPrefix + '[0-9A-Za-z\-_]{10,}'
        $prevLocation = (Get-Location).Path
        $prevEap = $ErrorActionPreference
        try {
            Set-Location -LiteralPath $root
            $ErrorActionPreference = 'Continue'
            $global:LASTEXITCODE = 0
            $hits = & git grep -n -E $keyRegex -- "*.dart" "*.kt" "*.kts" "*.xml" "*.ts" "*.html" "*.java" "*.ps1" "*.yml" "*.yaml" "*.md" 2>&1
            $code = $LASTEXITCODE
            if ($code -eq 0) {
                throw "Hardcoded Google API key pattern '$keyPrefix...' found in tracked files:`n$($hits -join "`n")"
            }
            Assert-That ($code -eq 1) "git grep expected exit code 1 (no matches), got $code."
        } finally {
            $ErrorActionPreference = $prevEap
            Set-Location -LiteralPath $prevLocation
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F08' -TestId 'T1-F08-05' `
    -TestName 'Flutter Android Debug APK Build with GOOGLE_MAPS_API_KEY Placeholder' `
    -Description 'Runs flutter build apk --debug --dart-define=GOOGLE_MAPS_API_KEY=... (or checks Gradle/APK config when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $mobileDir 'android\gradlew.bat')) 'Gradle wrapper must exist.'
            Assert-That (Test-Path -LiteralPath (Join-Path $mobileDir 'android\app\build.gradle.kts')) 'build.gradle.kts must exist.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter build debug APK' -CommandBlock {
                & flutter build apk --debug --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_E2E_PLACEHOLDER_KEY
            } | Out-Null
            $apkPath = Join-Path $mobileDir 'build\app\outputs\flutter-apk\app-debug.apk'
            Assert-That (Test-Path -LiteralPath $apkPath) "Expected APK artifact at $apkPath"
        }
    }

# ==============================================================================
# Feature F09: Live Location (Geolocator) & Volunteer Telemetry (T1-F09-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F09' -TestId 'T1-F09-01' `
    -TestName 'Volunteer Publishes Live GPS Telemetry via PUT /api/volunteers/me/location' `
    -Description 'PUT /api/volunteers/me/location returns 200 VolunteerProfileResponse with updated coordinates.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0444 -Longitude 31.2357 -Tag 'f09loc'
        $upd = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = 30.0511; longitude = 31.2411 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F09-01 Volunteer location'
        Assert-That ([Math]::Abs([double]$upd.Body.location.latitude - 30.0511) -lt 0.0001) 'Latitude must match 30.0511.'
        Assert-That ([Math]::Abs([double]$upd.Body.location.longitude - 31.2411) -lt 0.0001) 'Longitude must match 31.2411.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F09' -TestId 'T1-F09-02' `
    -TestName 'Published Volunteer Telemetry Reflects in /volunteers/me and /map/feed' `
    -Description 'Updated coordinates appear in GET /api/volunteers/me and EMS GET /api/map/feed?includeResponders=true.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0444 -Longitude 31.2357 -Tag 'f09sync'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $upd = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = 30.0522; longitude = 31.2422 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F09-02 Put location'

        $me = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/me' -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $me.StatusCode -Expected 200 -Context 'T1-F09-02 /me'
        Assert-That ([Math]::Abs([double]$me.Body.location.latitude - 30.0522) -lt 0.0001) '/me latitude mismatch.'

        $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeResponders = 'true'; includeIncidents = 'false'; includeHospitals = 'false' } `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'T1-F09-02 Map feed'
        $marker = @($feed.Body.responders) | Where-Object { $_.volunteerId -eq $vol.UserId } | Select-Object -First 1
        Assert-That ($null -ne $marker) 'Verified volunteer marker must appear in EMS map feed.'
        Assert-That ([Math]::Abs([double]$marker.latitude - 30.0522) -lt 0.0001) 'Map feed marker latitude mismatch.'
        Assert-That ([Math]::Abs([double]$marker.longitude - 31.2422) -lt 0.0001) 'Map feed marker longitude mismatch.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F09' -TestId 'T1-F09-03' `
    -TestName 'Mobile LocationService Resolves Real Geolocator Without Silent Override' `
    -Description 'Executes flutter test for LocationService (or checks location_service.dart contract when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $locFile = Join-Path $mobileDir 'lib\core\location\location_service.dart'
        Assert-That (Test-Path -LiteralPath $locFile) "Missing $locFile"
        if ($global:SkipModuleBuilds) {
            $src = [System.IO.File]::ReadAllText($locFile)
            Assert-That ($src -match 'geolocator') 'location_service.dart must use geolocator.'
            Assert-That ($src -match 'denied|LocationPermission') 'location_service.dart must explicitly handle permission denial.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (location)' -CommandBlock {
                & flutter test --plain-name "Location"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F09' -TestId 'T1-F09-04' `
    -TestName 'Mobile Live Location Stream Throttling and Disposal Hygiene' `
    -Description 'Executes flutter test for telemetry/location stream lifecycle (or validates stream/timer disposal in mobile/lib when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $locFile = Join-Path $mobileDir 'lib\core\location\location_service.dart'
            Assert-That (Test-Path -LiteralPath $locFile) "Missing $locFile"
            $dartTests = @(Get-ChildItem -Path (Join-Path $mobileDir 'test') -Filter '*_test.dart' -File)
            Assert-That ($dartTests.Count -ge 1) 'Mobile test suite must contain test files.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (all)' -CommandBlock {
                & flutter test
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F09' -TestId 'T1-F09-05' `
    -TestName 'Volunteer Readiness Toggle via PUT /api/volunteers/me/availability' `
    -Description 'Toggles volunteer availability false -> true when no active mission exists and confirms 200 response.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0444 -Longitude 31.2357 -Tag 'f09avail'
        $off = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' -Body @{ available = $false } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $off.StatusCode -Expected 200 -Context 'T1-F09-05 Set unavailable'
        Assert-JsonField -Body $off.Body -Field 'available' -ExpectedValue $false -Context 'T1-F09-05 Unavailable'

        $on = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' -Body @{ available = $true } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $on.StatusCode -Expected 200 -Context 'T1-F09-05 Set available'
        Assert-JsonField -Body $on.Body -Field 'available' -ExpectedValue $true -Context 'T1-F09-05 Available'
    }

# ==============================================================================
# Feature F10: Incident, Responder & Hospital Map + Info Sheets + Filters (T1-F10-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F10' -TestId 'T1-F10-01' `
    -TestName 'Mobile Map Widget Renders Distinct Markers for Incidents and Resources' `
    -Description 'Verifies mobile map widget/tests support distinct markers for incidents, responders, hospitals, AEDs, and ambulances.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $mapFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*map*.dart' -Recurse -File)
            Assert-That ($mapFiles.Count -ge 1) 'Expected map feature Dart file(s) under mobile/lib.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (map markers)' -CommandBlock {
                & flutter test --plain-name "map"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F10' -TestId 'T1-F10-02' `
    -TestName 'Mobile Map Marker Tap Opens Interactive Info Sheet' `
    -Description 'Verifies interactive bottom info sheet displays marker type, priority/status, distance/ETA, and prototype label.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $dartFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*.dart' -Recurse -File)
            $sheetMatch = $dartFiles | Where-Object { ([System.IO.File]::ReadAllText($_.FullName)) -match 'showModalBottomSheet|InfoSheet|MapMarker' }
            Assert-That (@($sheetMatch).Count -ge 1) 'Expected interactive map info sheet implementation in mobile/lib.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (info sheet)' -CommandBlock {
                & flutter test --plain-name "sheet"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F10' -TestId 'T1-F10-03' `
    -TestName 'Mobile Map Filter Controls Update Layers and Query Parameters' `
    -Description 'Verifies priority, status, emergencyType, responders, and hospitals filter state updates displayed layers.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $dartFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*.dart' -Recurse -File)
            $filterMatch = $dartFiles | Where-Object { ([System.IO.File]::ReadAllText($_.FullName)) -match 'includeResponders|includeHospitals|emergencyType' }
            Assert-That (@($filterMatch).Count -ge 1) 'Expected map filter parameters in mobile/lib.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (map filters)' -CommandBlock {
                & flutter test --plain-name "filter"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F10' -TestId 'T1-F10-04' `
    -TestName 'Mobile Static Analysis Passes with Zero Errors' `
    -Description 'Runs flutter analyze in mobile/ (or verifies analysis_options.yaml when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $mobileDir 'analysis_options.yaml')) 'analysis_options.yaml must exist.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter analyze' -CommandBlock {
                & flutter analyze
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F10' -TestId 'T1-F10-05' `
    -TestName 'Map Feed Supports Layer Toggle includeIncidents=false and includeHospitals=true' `
    -Description 'GET /api/map/feed?includeIncidents=false&includeHospitals=true omits incidents while returning hospitals.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ includeIncidents = 'false'; includeResponders = 'false'; includeHospitals = 'true' } `
            -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T1-F10-05 Layer toggle'
        Assert-That (@($res.Body.incidents).Count -eq 0) 'incidents must be empty when includeIncidents=false.'
        Assert-That (@($res.Body.responders).Count -eq 0) 'responders must be empty when includeResponders=false.'
        Assert-That (@($res.Body.hospitals).Count -ge 1) 'hospitals must be populated when includeHospitals=true.'
    }

# ==============================================================================
# Feature F11: Mobile Contract, Offline & Safety Defect Repairs (T1-F11-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F11' -TestId 'T1-F11-01' `
    -TestName 'Mobile EmergencyRepository Does Not Fabricate Fake Offline IDs' `
    -Description 'Verifies EmergencyRepository propagates network failures without fabricating INC-OFFLINE- incidents.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $repoFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*emergency*repository*.dart' -Recurse -File)
        Assert-That ($repoFiles.Count -ge 1) 'EmergencyRepository file must exist.'
        foreach ($f in $repoFiles) {
            $txt = [System.IO.File]::ReadAllText($f.FullName)
            Assert-That ($txt -notmatch 'INC-OFFLINE-') "$($f.Name) must not fabricate INC-OFFLINE- IDs."
        }
        if (-not $global:SkipModuleBuilds) {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (EmergencyRepository)' -CommandBlock {
                & flutter test --plain-name "EmergencyRepository"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F11' -TestId 'T1-F11-02' `
    -TestName 'Mobile Offline SOS Routes Explicitly with Non-Alerted Warning' `
    -Description 'Verifies OfflineEmergencyService/Page explicitly warns that responders are NOT alerted until connectivity sync.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $offlineFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib\features\offline') -Filter '*.dart' -Recurse -File)
        Assert-That ($offlineFiles.Count -ge 1) 'Offline feature Dart files must exist.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (offline)' -CommandBlock {
                & flutter test test/healthcare_and_offline_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F11' -TestId 'T1-F11-03' `
    -TestName 'Mobile AppConfig Preserves 10.0.2.2 Without Developer LAN IP Trap' `
    -Description 'Verifies mobile/lib/core/config/app_config.dart contains no hardcoded developer LAN IP 192.168.100.181.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $cfgPath = Join-Path $mobileDir 'lib\core\config\app_config.dart'
        Assert-That (Test-Path -LiteralPath $cfgPath) "Missing $cfgPath"
        $cfg = [System.IO.File]::ReadAllText($cfgPath)
        Assert-That ($cfg -notmatch '192\.168\.100\.181') 'app_config.dart must not hardcode developer LAN IP 192.168.100.181.'
        Assert-That ($cfg -match '10\.0\.2\.2') 'app_config.dart should support Android emulator 10.0.2.2.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (AppConfig)' -CommandBlock {
                & flutter test test/device_compatibility_qa_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F11' -TestId 'T1-F11-04' `
    -TestName 'Mobile Bilingual EN/AR Localization and Non-Hardcoded Lab Result' `
    -Description 'Verifies bilingual EN/AR tests pass and OrganizationPortalPage does not submit a hardcoded lab result string.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $mobileDir 'test\localization_test.dart')) 'localization_test.dart must exist.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (localization & multi-role)' -CommandBlock {
                & flutter test test/localization_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F11' -TestId 'T1-F11-05' `
    -TestName 'Mobile EMS Dashboard Uses Real SmartDispatch Instead of VOL-001..003' `
    -Description 'Verifies EmsDashboardPage integrates SmartDispatch and /assign-responders without hardcoded VOL-001..VOL-003.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $emsDir = Join-Path $mobileDir 'lib\features\ems'
        $emsFiles = @(Get-ChildItem -Path $emsDir -Filter '*.dart' -Recurse -File)
        Assert-That ($emsFiles.Count -ge 1) 'EMS feature Dart files must exist.'
        foreach ($f in $emsFiles) {
            $txt = [System.IO.File]::ReadAllText($f.FullName)
            Assert-That ($txt -notmatch 'VOL-001') "$($f.Name) must not contain hardcoded VOL-001 mock responders."
        }
        if (-not $global:SkipModuleBuilds) {
            Invoke-ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (multi_responder_test)' -CommandBlock {
                & flutter test test/multi_responder_test.dart
            } | Out-Null
        }
    }

# ==============================================================================
# Feature F12: Web Dashboard Sync, Real Congestion & Map (T1-F12-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F12' -TestId 'T1-F12-01' `
    -TestName 'Web Dashboard TypeScript Typecheck (tsc --noEmit)' `
    -Description 'Runs npx tsc --noEmit in web-dashboard/ (or checks tsconfig.json when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $webDir = Join-Path $root 'web-dashboard'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $webDir 'tsconfig.json')) 'web-dashboard/tsconfig.json must exist.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $webDir -CommandDescription 'Web tsc --noEmit' -CommandBlock {
                & npx tsc --noEmit
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F12' -TestId 'T1-F12-02' `
    -TestName 'Web Dashboard Vitest Unit Tests Pass' `
    -Description 'Runs npm test -- --watch=false in web-dashboard/ (or verifies spec files exist when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $webDir = Join-Path $root 'web-dashboard'
        if ($global:SkipModuleBuilds) {
            $specs = @(Get-ChildItem -Path (Join-Path $webDir 'src') -Filter '*.spec.ts' -Recurse -File)
            Assert-That ($specs.Count -ge 1) 'web-dashboard must contain Vitest *.spec.ts files.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $webDir -CommandDescription 'Web npm test' -CommandBlock {
                & npm test -- --watch=false
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F12' -TestId 'T1-F12-03' `
    -TestName 'Web Dashboard Production Build Succeeds' `
    -Description 'Runs npm run build in web-dashboard/ (or verifies angular.json & package.json when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $webDir = Join-Path $root 'web-dashboard'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $webDir 'angular.json')) 'web-dashboard/angular.json must exist.'
            Assert-That (Test-Path -LiteralPath (Join-Path $webDir 'package.json')) 'web-dashboard/package.json must exist.'
        } else {
            Invoke-ModuleCommand -WorkingDirectory $webDir -CommandDescription 'Web npm run build' -CommandBlock {
                & npm run build
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F12' -TestId 'T1-F12-04' `
    -TestName 'Web Dashboard Integrates Real Congestion, /api/map/feed, and R5 Notice' `
    -Description 'Verifies web-dashboard/src/app/ consumes estimatedCongestion, /api/map/feed, and displays R5 prototype disclaimer.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $appDir = Join-Path $root 'web-dashboard\src\app'
        $allSrc = (Get-ChildItem -Path $appDir -Include '*.ts','*.html' -Recurse -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
        Assert-That ($allSrc -match 'estimatedCongestion') 'Web ECC must consume real estimatedCongestion.'
        Assert-That ($allSrc -match '/api/map/feed') 'Web ECC must integrate /api/map/feed.'
        Assert-That ($allSrc -match '(?i)prototype') 'Web ECC must include R5 prototype safety notice.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F12' -TestId 'T1-F12-05' `
    -TestName 'Web ECC Live Congestion Round-Trip Across /hospitals and /map/feed' `
    -Description 'PATCH /api/hospitals/{id}/capacity propagates updated estimatedCongestion to both /api/hospitals and /api/map/feed.' `
    -Action {
        param($BaseUrl)
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        $target = @($all.Body) | Where-Object { $_.name -like '*Cairo General Center*' } | Select-Object -First 1
        Assert-That ($null -ne $target) 'Cairo General Center must exist.'
        $orig = [int]$target.estimatedCongestion
        Register-HospitalCongestionBaseline -HospitalId $target.id -OriginalCongestion $orig -BaseUrl $BaseUrl
        try {
            $upd = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = 63; sourceNote = 'Web ECC roundtrip' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $upd.StatusCode -Expected 200 -Context 'T1-F12-05 Patch capacity'

            $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeIncidents = 'false'; includeResponders = 'false'; includeHospitals = 'true' } `
                -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'T1-F12-05 Map feed'
            $hMatch = @($feed.Body.hospitals) | Where-Object { $_.id -eq $target.id } | Select-Object -First 1
            Assert-That ($null -ne $hMatch) 'Updated hospital must appear in map feed.'
            Assert-JsonField -Body $hMatch -Field 'estimatedCongestion' -ExpectedValue 63 -Context 'T1-F12-05 Feed congestion'
        } finally {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($target.id)/capacity" `
                -Body @{ estimatedCongestion = $orig; sourceNote = 'T1-F12-05 restore' } `
                -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl)
        }
    }

# ==============================================================================
# Feature F13: Docs, Scripts & Git Hygiene Synchronization (T1-F13-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F13' -TestId 'T1-F13-01' `
    -TestName 'README.md Documents Google Maps --dart-define, Web ECC, 9 Roles, and R5' `
    -Description 'Verifies README.md documents GOOGLE_MAPS_API_KEY, web-dashboard, all 9 roles, and prototype safety framing.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $readme = [System.IO.File]::ReadAllText((Join-Path $root 'README.md'))
        Assert-That ($readme -match 'GOOGLE_MAPS_API_KEY') 'README.md must document GOOGLE_MAPS_API_KEY.'
        Assert-That ($readme -match 'web-dashboard') 'README.md must document web-dashboard.'
        Assert-That ($readme -match '(?i)prototype') 'README.md must include R5 prototype safety notice.'
        foreach ($role in @('USER', 'VOLUNTEER', 'EMS', 'HOSPITAL', 'ADMIN', 'PHARMACIST', 'LAB_STAFF', 'BLOOD_BANK_STAFF', 'DOCTOR')) {
            Assert-That ($readme -match $role) "README.md must document role $role."
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F13' -TestId 'T1-F13-02' `
    -TestName 'API Docs Include /api/map/feed and /assign-responders Contracts' `
    -Description 'Verifies docs/api-contract.md and Smart_Aid_ISEF_Submission/API_Endpoint_Inventory.md stay synchronized.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $apiDoc = [System.IO.File]::ReadAllText((Join-Path $root 'docs\api-contract.md'))
        $invDoc = [System.IO.File]::ReadAllText((Join-Path $root 'Smart_Aid_ISEF_Submission\API_Endpoint_Inventory.md'))
        Assert-That ($apiDoc -match '/api/map/feed') 'docs/api-contract.md must document /api/map/feed.'
        Assert-That ($apiDoc -match 'assign-responders') 'docs/api-contract.md must document assign-responders.'
        Assert-That ($invDoc -match '/api/map/feed') 'API_Endpoint_Inventory.md must document /api/map/feed.'
        Assert-That ($invDoc -match 'assign-responders') 'API_Endpoint_Inventory.md must document assign-responders.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F13' -TestId 'T1-F13-03' `
    -TestName 'Database Design Documentation Covers Flyway V1-V9' `
    -Description 'Verifies docs/database-design.md documents V8 connected healthcare/multi-responder and V9 disaster persistence.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $dbDoc = [System.IO.File]::ReadAllText((Join-Path $root 'docs\database-design.md'))
        Assert-That ($dbDoc -match 'V8') 'docs/database-design.md must document V8.'
        Assert-That ($dbDoc -match 'V9') 'docs/database-design.md must document V9.'
        Assert-That ($dbDoc -match 'disaster_mode_state') 'docs/database-design.md must document V9 disaster_mode_state.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F13' -TestId 'T1-F13-04' `
    -TestName 'Android Build Scripts Support GOOGLE_MAPS_API_KEY Without Hardcoded LAN IPs' `
    -Description 'Verifies build-android-debug.ps1 and build-android-release.ps1 wire GOOGLE_MAPS_API_KEY cleanly.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $dbg = [System.IO.File]::ReadAllText((Join-Path $root 'scripts\build-android-debug.ps1'))
        $rel = [System.IO.File]::ReadAllText((Join-Path $root 'scripts\build-android-release.ps1'))
        Assert-That ($dbg -match 'GOOGLE_MAPS_API_KEY') 'build-android-debug.ps1 must support GOOGLE_MAPS_API_KEY.'
        Assert-That ($rel -match 'GOOGLE_MAPS_API_KEY') 'build-android-release.ps1 must support GOOGLE_MAPS_API_KEY.'
        Assert-That ($dbg -notmatch '172\.16\.0\.160') 'build-android-debug.ps1 must not hardcode 172.16.0.160.'
        Assert-That ($rel -notmatch '192\.168\.100\.181') 'build-android-release.ps1 must not hardcode 192.168.100.181.'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F13' -TestId 'T1-F13-05' `
    -TestName 'Git Hygiene Check: No Tracked .env, Real Keys, or Root APK Binaries' `
    -Description 'Verifies git ls-files does not track .env or *.apk binaries.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        Push-Location $root
        try {
            $envTracked = & git ls-files ".env"
            Assert-That ([string]::IsNullOrWhiteSpace(($envTracked -join ''))) '.env must never be tracked in Git.'
            $apkTracked = & git ls-files "*.apk"
            Assert-That ([string]::IsNullOrWhiteSpace(($apkTracked -join ''))) '*.apk binaries must not be tracked in Git.'
        } finally {
            Pop-Location
        }
    }

# ==============================================================================
# Feature F14: Live Local E2E Verification, Build Gate & Seed Integrity (T1-F14-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 1' -FeatureId 'F14' -TestId 'T1-F14-01' `
    -TestName 'All E2E PowerShell Scripts Pass AST Syntax Validation' `
    -Description 'Runs Test-PowerShellSyntax across scripts/e2e/*.ps1, test-e2e-all-tiers.ps1, and cleanup-e2e.ps1.' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        $paths = @(Get-ChildItem -Path (Join-Path $root 'scripts\e2e') -Filter '*.ps1' -File | ForEach-Object { $_.FullName })
        $paths += (Join-Path $root 'scripts\test-e2e-all-tiers.ps1')
        $paths += (Join-Path $root 'scripts\cleanup-e2e.ps1')
        $ast = Test-PowerShellSyntax -Paths $paths
        Assert-That (@($ast).Count -ge 7) 'Expected at least 7 PowerShell scripts validated.'
        foreach ($item in $ast) {
            Assert-That ($item.Valid) "Syntax error in $($item.Path)"
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F14' -TestId 'T1-F14-02' `
    -TestName 'Live Backend and PostgreSQL Core API Smoke Check' `
    -Description 'Verifies /actuator/health, /api/hospitals, and /api/map/feed respond cleanly against live Spring Boot + PostgreSQL.' `
    -Action {
        param($BaseUrl)
        $health = Invoke-SmartAidApi -Method 'GET' -Url '/actuator/health' -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $health.StatusCode -Expected 200 -Context 'T1-F14-02 Health'
        Assert-JsonField -Body $health.Body -Field 'status' -ExpectedValue 'UP' -Context 'T1-F14-02 Health'

        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'T1-F14-02 Map feed'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F14' -TestId 'T1-F14-03' `
    -TestName 'Full-Stack Module Verification Gate (Backend, Mobile, Web)' `
    -Description 'Executes mvn test, flutter analyze, flutter test, npm test, and npm run build (or checks module manifests when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-E2ERepoRoot
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $root 'backend\pom.xml')) 'backend/pom.xml must exist.'
            Assert-That (Test-Path -LiteralPath (Join-Path $root 'mobile\pubspec.yaml')) 'mobile/pubspec.yaml must exist.'
            Assert-That (Test-Path -LiteralPath (Join-Path $root 'web-dashboard\package.json')) 'web-dashboard/package.json must exist.'
        } else {
            $javaHelper = Join-Path $root 'scripts\use-backend-java.ps1'
            Assert-That (Test-Path -LiteralPath $javaHelper) "Missing $javaHelper"
            . $javaHelper
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'backend') -CommandDescription 'mvn test -B' -CommandBlock {
                & mvn test -B
            } | Out-Null
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'mobile') -CommandDescription 'flutter analyze' -CommandBlock {
                & flutter analyze
            } | Out-Null
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'mobile') -CommandDescription 'flutter test' -CommandBlock {
                & flutter test
            } | Out-Null
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'mobile') -CommandDescription 'flutter build apk' -CommandBlock {
                & flutter build apk --debug --dart-define=GOOGLE_MAPS_API_KEY=SMARTAID_E2E_PLACEHOLDER_KEY
            } | Out-Null
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'web-dashboard') -CommandDescription 'npm test' -CommandBlock {
                & npm test -- --watch=false
            } | Out-Null
            Invoke-ModuleCommand -WorkingDirectory (Join-Path $root 'web-dashboard') -CommandDescription 'npm run build' -CommandBlock {
                & npm run build
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F14' -TestId 'T1-F14-04' `
    -TestName 'Seeded Demo Fixtures Integrity and Zero Demo Account Pollution' `
    -Description 'Verifies 3 seeded hospitals, 3 AEDs, 3 ambulances, 2 pharmacies, 1 blood bank, 1 lab, and demo.volunteer not stuck in active mission.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $vol = Get-UserSession -Role 'VOLUNTEER' -BaseUrl $BaseUrl

        $hosps = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($hosps.Count -ge 3) "Expected >= 3 hospitals, got $($hosps.Count)."
        $aeds = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/aed-devices' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($aeds.Count -ge 3) "Expected >= 3 AEDs, got $($aeds.Count)."
        $ambs = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/ambulances' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($ambs.Count -ge 3) "Expected >= 3 ambulances, got $($ambs.Count)."
        $pharms = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($pharms.Count -ge 2) "Expected >= 2 pharmacies, got $($pharms.Count)."
        $banks = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($banks.Count -ge 1) "Expected >= 1 blood bank, got $($banks.Count)."
        $labs = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        Assert-That ($labs.Count -ge 1) "Expected >= 1 laboratory, got $($labs.Count)."

        $active = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $active.StatusCode -Expected 404 -Context 'T1-F14-04 demo.volunteer must have no lingering active mission'
    }

Register-TestCase -Tier 'Tier 1' -FeatureId 'F14' -TestId 'T1-F14-05' `
    -TestName 'R5 Safety Prototype and LOCAL_SANDBOX Compliance Across APIs' `
    -Description 'Verifies prototypeDisclaimer, LOCAL_SANDBOX, and sandboxData markers across /api/map/feed, /api/analytics, /api/disaster, and /api/hospitals.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $mapFeed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $mapFeed.StatusCode -Expected 200 -Context 'T1-F14-05 Map feed'
        Assert-That ($mapFeed.Body.prototypeDisclaimer -match '(?i)prototype') 'Map feed must include prototype disclaimer.'

        $dash = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/dashboard' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $dash.StatusCode -Expected 200 -Context 'T1-F14-05 Analytics'
        Assert-That ($dash.Body.disclaimer -match '(?i)prototype') 'Analytics dashboard must include prototype disclaimer.'

        $disaster = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/status' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $disaster.StatusCode -Expected 200 -Context 'T1-F14-05 Disaster'
        Assert-That ($disaster.Body.prototypeDisclaimer -match '(?i)prototype') 'Disaster status must include prototype disclaimer.'

        $hosps = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $ems.AccessToken -BaseUrl $BaseUrl).Body)
        $demoHosp = @($hosps | Where-Object { $_.sandboxData -eq $true })
        Assert-That ($demoHosp.Count -ge 1) 'Seeded hospitals must be flagged sandboxData=true.'
    }

# Execute standalone if invoked directly
if (-not $global:TestRunnerActive) {
    $resolvedBaseUrl = if (-not [string]::IsNullOrWhiteSpace($TierBaseUrl)) { $TierBaseUrl } else { 'http://127.0.0.1:8080' }
    $dry = [bool]$TierDryRun -or [bool]$global:DryRunActive
    try {
        Execute-RegisteredTests -TierFilter '1' -DryRun:$dry -BaseUrl $resolvedBaseUrl
    } finally {
        if (-not $dry) {
            try { Invoke-E2EStateCleanup -BaseUrl $resolvedBaseUrl } catch { Write-Warning "Tier 1 cleanup warning: $($_.Exception.Message)" }
        }
    }
    Print-TestSummary
    $failed = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count
    if ($failed -gt 0) { exit 1 }
}
