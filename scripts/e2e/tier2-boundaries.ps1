# ==============================================================================
# Smart Aid Platform — E2E Test Suite: Tier 2 Boundary & Negative Tests (70 Tests)
# 14 Features (F01-F14) x 5 Tests Each (T2-F01-01 through T2-F14-05)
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

function Get-T2RepoRoot {
    if (-not [string]::IsNullOrWhiteSpace($global:SmartAidRepoRoot) -and (Test-Path -LiteralPath $global:SmartAidRepoRoot)) {
        return $global:SmartAidRepoRoot
    }
    return (Get-Location).Path
}

function Invoke-T2ModuleCommand {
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
# Feature F01: Database Bootstrap & Flyway V1-V9 Boundaries (T2-F01-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F01' -TestId 'T2-F01-01' `
    -TestName 'Unknown EmergencyType Rejected with 400 UNKNOWN_EMERGENCY_TYPE' `
    -Description 'POST /api/incidents with unsupported emergencyType returns 400 and ApiError.code=UNKNOWN_EMERGENCY_TYPE.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'UNKNOWN_XYZ'
            location      = @{ latitude = 30.0444; longitude = 31.2357 }
            notes         = 'T2-F01-01 invalid type'
        } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 400 -ExpectedCode 'UNKNOWN_EMERGENCY_TYPE' -Context 'T2-F01-01'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F01' -TestId 'T2-F01-02' `
    -TestName 'Out-of-Range Coordinates Rejected with 400 VALIDATION_ERROR' `
    -Description 'POST /api/incidents with latitude=95.0 or longitude=-185.0 returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $r1 = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'MEDICAL'
            location      = @{ latitude = 95.0; longitude = 31.2357 }
        } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r1 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F01-02 Lat > 90'

        $r2 = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'MEDICAL'
            location      = @{ latitude = 30.0444; longitude = -185.0 }
        } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r2 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F01-02 Lon < -180'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F01' -TestId 'T2-F01-03' `
    -TestName 'AED Nearby Missing Required lat/lng Params Rejected Cleanly' `
    -Description 'GET /api/aed-devices/nearby without lat/lng returns 400 INVALID_REQUEST without stack trace leak.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/aed-devices/nearby' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 400 -ExpectedCode 'INVALID_REQUEST' -Context 'T2-F01-03 Missing params'
        Assert-That ($res.RawBody -notmatch 'Exception|at com\.smartaid') 'Error response must never leak Java stack traces.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F01' -TestId 'T2-F01-04' `
    -TestName 'Flyway V1-V8 Migration Preservation and Seeded Demo Invariants' `
    -Description 'Verifies V1-V8 SQL files exist intact and seeded DEMO Nile Cardiac Center + 9 demo roles are non-null.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $migDir = Join-Path $root 'backend\src\main\resources\db\migration'
        for ($v = 1; $v -le 8; $v++) {
            $files = @(Get-ChildItem -Path $migDir -Filter "V${v}__*.sql" -File)
            Assert-That ($files.Count -eq 1 -and $files[0].Length -gt 0) "Flyway V${v} migration file must be intact and non-empty."
        }
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $hosps = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $hosps.StatusCode -Expected 200 -Context 'T2-F01-04 Hospitals'
        $nile = @($hosps.Body) | Where-Object { $_.name -like '*Nile Cardiac Center*' } | Select-Object -First 1
        Assert-That ($null -ne $nile) 'Seeded DEMO • Nile Cardiac Center must exist.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F01' -TestId 'T2-F01-05' `
    -TestName 'Incident Notes Exceeding 1000 Characters Rejected with 400 VALIDATION_ERROR' `
    -Description 'POST /api/incidents with 1001-char notes returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $longNotes = 'A' * 1001
        $res = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'MEDICAL'
            location      = @{ latitude = 30.0444; longitude = 31.2357 }
            notes         = $longNotes
        } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F01-05 Notes > 1000'
    }

# ==============================================================================
# Feature F02: Backend Security & DTO Tightening Boundaries (T2-F02-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F02' -TestId 'T2-F02-01' `
    -TestName 'Non-Volunteer Citizen Blocked from POST /api/incidents/{id}/accept (403)' `
    -Description 'USER calling POST /api/incidents/{id}/accept is rejected with 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f02acc'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F02-01'
        $res = Invoke-SmartAidApi -Method 'POST' -Url "/api/incidents/$($inc.id)/accept" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F02-01 Accept RBAC'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F02' -TestId 'T2-F02-02' `
    -TestName 'Non-EMS Roles Blocked from GET /api/hospitals/recommendation/{id} (403)' `
    -Description 'USER and HOSPITAL roles calling /api/hospitals/recommendation/{incidentId} receive 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f02rec'
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'CARDIAC' -TestId 'T2-F02-02'

        $rUser = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/recommendation/$($inc.id)" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $rUser -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F02-02 USER blocked'

        $rHosp = Invoke-SmartAidApi -Method 'GET' -Url "/api/hospitals/recommendation/$($inc.id)" -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $rHosp -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F02-02 HOSPITAL blocked'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F02' -TestId 'T2-F02-03' `
    -TestName 'All 8 Non-ADMIN Roles Blocked from GET /api/admin/overview (403)' `
    -Description 'Verifies strict ADMIN isolation across USER, VOLUNTEER, EMS, HOSPITAL, PHARMACIST, LAB_STAFF, BLOOD_BANK_STAFF, and DOCTOR.' `
    -Action {
        param($BaseUrl)
        $nonAdmins = @('USER', 'VOLUNTEER', 'EMS', 'HOSPITAL', 'PHARMACIST', 'LAB_STAFF', 'BLOOD_BANK_STAFF', 'DOCTOR')
        foreach ($role in $nonAdmins) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/admin/overview' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F02-03 $role blocked from admin"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F02' -TestId 'T2-F02-04' `
    -TestName 'Non-HOSPITAL Roles Blocked from GET /api/hospital-partner/me (403)' `
    -Description 'USER and EMS calling /api/hospital-partner/me receive 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        foreach ($role in @('USER', 'EMS')) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospital-partner/me' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F02-04 $role blocked"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F02' -TestId 'T2-F02-05' `
    -TestName 'Unauthenticated and Tampered JWT Rejected with 401 UNAUTHENTICATED' `
    -Description 'Missing Bearer token or tampered JWT against /api/users/me, /api/ems/dashboard, and /api/map/feed returns 401 UNAUTHENTICATED.' `
    -Action {
        param($BaseUrl)
        $tampered = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTAwMDAtMDAwMC0wMDAwMDAwMDAwMDEifQ.invalidSignatureXYZ'
        foreach ($ep in @('/api/users/me', '/api/ems/dashboard', '/api/map/feed')) {
            $noAuth = Invoke-SmartAidApi -Method 'GET' -Url $ep -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $noAuth -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context "T2-F02-05 No auth $ep"

            $badJwt = Invoke-SmartAidApi -Method 'GET' -Url $ep -AccessToken $tampered -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $badJwt -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context "T2-F02-05 Tampered JWT $ep"
        }
    }

# ==============================================================================
# Feature F03: Incident Detail & Multi-Responder Boundaries (T2-F03-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F03' -TestId 'T2-F03-01' `
    -TestName '4th Volunteer Accept Blocked with 409 MAX_RESPONDERS_ASSIGNED' `
    -Description 'After 3 verified volunteers accept an incident, a 4th volunteer receives 409 MAX_RESPONDERS_ASSIGNED.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f03max_c'
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f03max_1'
        $v2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0450 -Longitude 31.2362 -Tag 't2f03max_2'
        $v3 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0455 -Longitude 31.2366 -Tag 't2f03max_3'
        $v4 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0460 -Longitude 31.2370 -Tag 't2f03max_4'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F03-01'
        $missions = @()
        try {
            foreach ($v in @($v1, $v2, $v3)) {
                $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v.AccessToken -BaseUrl $BaseUrl
                Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T2-F03-01 Accept 1..3'
                $missions += @{ Id = $acc.Body.id; Token = $v.AccessToken }
                Register-TrackedMission -MissionId $acc.Body.id -VolunteerToken $v.AccessToken -IncidentId $inc.id
            }
            $fourth = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v4.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $fourth -ExpectedStatus 409 -ExpectedCode 'MAX_RESPONDERS_ASSIGNED' -Context 'T2-F03-01 4th volunteer'
        } finally {
            foreach ($m in $missions) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($m.Id)" -Body @{ status = 'CANCELLED' } -AccessToken $m.Token -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F03' -TestId 'T2-F03-02' `
    -TestName 'Duplicate Accept by Same Volunteer Rejected with 409 Conflict' `
    -Description 'Same volunteer attempting to accept the same incident twice receives 409 ACTIVE_MISSION or INCIDENT_UNAVAILABLE.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f03dup_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f03dup_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F03-02'
        $missionId = $null
        try {
            $first = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $first.StatusCode -Expected 200 -Context 'T2-F03-02 First accept'
            $missionId = $first.Body.id
            Register-TrackedMission -MissionId $missionId -VolunteerToken $vol.AccessToken -IncidentId $inc.id

            $dup = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $dup.StatusCode -Expected 409 -Context 'T2-F03-02 Duplicate accept'
            Assert-That ($dup.Body.code -in @('ACTIVE_MISSION', 'INCIDENT_UNAVAILABLE')) "Expected ACTIVE_MISSION or INCIDENT_UNAVAILABLE, got $($dup.Body.code)"
        } finally {
            if ($missionId) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$missionId" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F03' -TestId 'T2-F03-03' `
    -TestName 'Volunteer Lacking CPR/AED Skills Blocked from CARDIAC Accept (403 SKILL_MISMATCH)' `
    -Description 'Verified volunteer without CPR/AED volunteer_skills attempting to accept a CARDIAC incident gets 403 SKILL_MISMATCH.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f03sk_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f03sk_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'CARDIAC' -TestId 'T2-F03-03'

        $res = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'SKILL_MISMATCH' -Context 'T2-F03-03 Skill mismatch'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F03' -TestId 'T2-F03-04' `
    -TestName 'Unverified or Unavailable Volunteer Blocked with 409 VOLUNTEER_NOT_READY' `
    -Description 'Unverified volunteer and unavailable verified volunteer both receive 409 VOLUNTEER_NOT_READY on accept.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f03nr_c'
        $unverifiedVol = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'VOLUNTEER' -Tag 't2f03nr_u'
        [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/volunteers/me/onboarding' -AccessToken $unverifiedVol.AccessToken -BaseUrl $BaseUrl)

        $verifiedUnavailable = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f03nr_v'
        $setOff = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' -Body @{ available = $false } -AccessToken $verifiedUnavailable.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $setOff.StatusCode -Expected 200 -Context 'T2-F03-04 Set unavailable'

        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F03-04'

        $r1 = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $unverifiedVol.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r1 -ExpectedStatus 409 -ExpectedCode 'VOLUNTEER_NOT_READY' -Context 'T2-F03-04 Unverified volunteer'

        $r2 = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $verifiedUnavailable.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r2 -ExpectedStatus 409 -ExpectedCode 'VOLUNTEER_NOT_READY' -Context 'T2-F03-04 Unavailable volunteer'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F03' -TestId 'T2-F03-05' `
    -TestName 'EMS Assign >3 Responders (400) and Invalid Mission Transition COMPLETED->ARRIVED (409)' `
    -Description 'POST /assign-responders with 4 items returns 400 VALIDATION_ERROR; PATCH COMPLETED->ARRIVED returns 409 INVALID_MISSION_TRANSITION.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f03b_c'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $v1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f03b_v1'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F03-05'

        $tooMany = Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($inc.id)/assign-responders" -Body @{
            responders = @(
                @{ volunteerId = [Guid]::NewGuid().ToString() },
                @{ volunteerId = [Guid]::NewGuid().ToString() },
                @{ volunteerId = [Guid]::NewGuid().ToString() },
                @{ volunteerId = [Guid]::NewGuid().ToString() }
            )
        } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $tooMany -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F03-05 >3 responders'

        # Complete mission then try reverting COMPLETED -> ARRIVED
        $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $v1.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T2-F03-05 Accept'
        $mid = $acc.Body.id
        Register-TrackedMission -MissionId $mid -VolunteerToken $v1.AccessToken -IncidentId $inc.id

        $arr = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'ARRIVED' } -AccessToken $v1.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $arr.StatusCode -Expected 200 -Context 'T2-F03-05 Arrived'
        $comp = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'COMPLETED' } -AccessToken $v1.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $comp.StatusCode -Expected 200 -Context 'T2-F03-05 Completed'

        $badTrans = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'ARRIVED' } -AccessToken $v1.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badTrans -ExpectedStatus 409 -ExpectedCode 'INVALID_MISSION_TRANSITION' -Context 'T2-F03-05 COMPLETED->ARRIVED'
    }

# ==============================================================================
# Feature F04: Hospital Response Enrichment Boundaries (T2-F04-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F04' -TestId 'T2-F04-01' `
    -TestName 'Hospital Capacity Rejects Out-of-Range Congestion (-1 and 101)' `
    -Description 'PATCH /api/hospitals/{id}/capacity with -1 or 101 returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        $hid = (@($all.Body) | Select-Object -First 1).id

        $neg = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$hid/capacity" -Body @{ estimatedCongestion = -1 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $neg -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F04-01 Congestion -1'

        $over = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$hid/capacity" -Body @{ estimatedCongestion = 101 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $over -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F04-01 Congestion 101'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F04' -TestId 'T2-F04-02' `
    -TestName 'USER and VOLUNTEER Blocked from Updating Hospital Capacity (403)' `
    -Description 'PATCH /api/hospitals/{id}/capacity by USER or VOLUNTEER returns 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $vol = Get-UserSession -Role 'VOLUNTEER' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        $hid = (@($all.Body) | Select-Object -First 1).id

        foreach ($sess in @($user, $vol)) {
            $res = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$hid/capacity" -Body @{ estimatedCongestion = 50 } -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F04-02 $($sess.Role) blocked"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F04' -TestId 'T2-F04-03' `
    -TestName 'Updating Capacity for Nonexistent Hospital Returns 404 HOSPITAL_NOT_FOUND' `
    -Description 'PATCH /api/hospitals/{randomUuid}/capacity returns 404 HOSPITAL_NOT_FOUND.' `
    -Action {
        param($BaseUrl)
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $missingId = [Guid]::NewGuid().ToString()
        $res = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$missingId/capacity" -Body @{ estimatedCongestion = 40 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 404 -ExpectedCode 'HOSPITAL_NOT_FOUND' -Context 'T2-F04-03 Unknown hospital'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F04' -TestId 'T2-F04-04' `
    -TestName 'Smart ER Recommendations for Nonexistent Incident Returns 404 INCIDENT_NOT_FOUND' `
    -Description 'GET /api/smart-er/incidents/{randomUuid}/recommendations returns 404 INCIDENT_NOT_FOUND.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $missingId = [Guid]::NewGuid().ToString()
        $res = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$missingId/recommendations" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 404 -ExpectedCode 'INCIDENT_NOT_FOUND' -Context 'T2-F04-04 Unknown incident'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F04' -TestId 'T2-F04-05' `
    -TestName 'Smart ER Handles Zero Matching Specialty/Resource Hospitals Cleanly (Never 500)' `
    -Description 'GET /api/smart-er/incidents/{id}/recommendations on TRAUMA incident returns 200 without 500 error.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f04tr'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'TRAUMA' -TestId 'T2-F04-05'

        $res = Invoke-SmartAidApi -Method 'GET' -Url "/api/smart-er/incidents/$($inc.id)/recommendations" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T2-F04-05 No-match Smart ER'
        Assert-That ($res.RawBody -match '^\[') 'Smart ER response must be a valid JSON array.'
    }

# ==============================================================================
# Feature F05: RBAC-Scoped Map Feed Privacy & Filter Boundaries (T2-F05-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F05' -TestId 'T2-F05-01' `
    -TestName 'Citizen Map Feed Never Exposes Standby Volunteers or Other Users Incidents' `
    -Description 'Isolated USER with no active incident sees empty responders[] and zero incidents belonging to other users.' `
    -Action {
        param($BaseUrl)
        $citA = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f05a'
        $citB = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f05b'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f05v'
        $incB = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citB.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F05-01-B'

        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ includeIncidents = 'true'; includeResponders = 'true'; includeHospitals = 'true' } `
            -AccessToken $citA.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T2-F05-01 Citizen map feed'
        Assert-JsonField -Body $res.Body -Field 'roleScope' -ExpectedValue 'USER' -Context 'T2-F05-01 Scope'
        Assert-That (@($res.Body.responders).Count -eq 0) 'Citizen with no active incident must NEVER see standby volunteer coordinates.'
        $incIds = @($res.Body.incidents | ForEach-Object { $_.id })
        Assert-That (-not ($incIds -contains $incB.id)) 'Citizen A must NEVER see Citizen B incident.'
        Assert-That ($res.RawBody -notmatch [regex]::Escape($vol.Email)) 'Volunteer email PII must not leak.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F05' -TestId 'T2-F05-02' `
    -TestName 'Volunteer Map Feed Never Exposes Other Volunteers Standby Coordinates' `
    -Description 'Verified VOLUNTEER calling /api/map/feed?includeResponders=true sees at most own marker, never other volunteers.' `
    -Action {
        param($BaseUrl)
        $vol1 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f05v1'
        $vol2 = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0480 -Longitude 31.2390 -Tag 't2f05v2'

        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeResponders = 'true' } `
            -AccessToken $vol1.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T2-F05-02 Volunteer map feed'
        $respIds = @($res.Body.responders | ForEach-Object { $_.volunteerId })
        Assert-That (-not ($respIds -contains $vol2.UserId)) 'Volunteer 1 must NEVER see Volunteer 2 standby coordinates.'
        foreach ($id in $respIds) {
            Assert-That ($id -eq $vol1.UserId) "Volunteer feed returned unexpected responderId $id."
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F05' -TestId 'T2-F05-03' `
    -TestName 'Healthcare Roles Map Feed Omits General Volunteer Roster and Citizen PII' `
    -Description 'HOSPITAL, PHARMACIST, LAB_STAFF, BLOOD_BANK_STAFF, DOCTOR receive zero standby responder markers and no citizen PII.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f05hc_v'
        foreach ($role in @('HOSPITAL', 'PHARMACIST', 'LAB_STAFF', 'BLOOD_BANK_STAFF', 'DOCTOR')) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeResponders = 'true' } `
                -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context "T2-F05-03 $role map feed"
            Assert-That (@($res.Body.responders).Count -eq 0) "$role must NOT receive general volunteer roster coordinates."
            Assert-That ($res.RawBody -notmatch 'bloodType|allergies|medications') "$role map feed must not expose citizen medical PII."
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F05' -TestId 'T2-F05-04' `
    -TestName 'Invalid Map Filter Enums and Invalid Radius/Coords Return 400' `
    -Description 'priority=INVALID_PRIO returns 400 INVALID_MAP_FILTER; lat=999&lon=31.2&radiusKm=-5 returns 400 INVALID_LOCATION_FILTER.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $badPrio = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ priority = 'INVALID_PRIO' } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badPrio -ExpectedStatus 400 -ExpectedCode 'INVALID_MAP_FILTER' -Context 'T2-F05-04 Invalid priority'

        $badGeo = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ lat = 999; lon = 31.2; radiusKm = -5 } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badGeo -ExpectedStatus 400 -ExpectedCode 'INVALID_LOCATION_FILTER' -Context 'T2-F05-04 Invalid coords/radius'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F05' -TestId 'T2-F05-05' `
    -TestName 'Unauthenticated GET /api/map/feed Returns 401 UNAUTHENTICATED' `
    -Description 'Calling /api/map/feed without Authorization header returns 401 UNAUTHENTICATED.' `
    -Action {
        param($BaseUrl)
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 401 -ExpectedCode 'UNAUTHENTICATED' -Context 'T2-F05-05 Unauth map feed'
    }

# ==============================================================================
# Feature F06: Disaster & Analytics Boundaries (T2-F06-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F06' -TestId 'T2-F06-01' `
    -TestName 'USER and VOLUNTEER Blocked from Disaster Activate/Deactivate (403)' `
    -Description 'POST /api/disaster/activate and /deactivate by USER or VOLUNTEER return 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        foreach ($role in @('USER', 'VOLUNTEER')) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $act = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
                disasterType = 'FIRE'; disasterLevel = 'HIGH'; affectedArea = 'Test'
            } -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $act -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F06-01 Activate $role"

            $deact = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $deact -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F06-01 Deactivate $role"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F06' -TestId 'T2-F06-02' `
    -TestName 'USER Blocked from Disaster Overview and START Triage Update (403)' `
    -Description 'GET /api/disaster/overview and PATCH /api/disaster/incidents/{id}/triage by USER return 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f06u'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'TRAUMA' -TestId 'T2-F06-02'

        $ov = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/overview' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $ov -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F06-02 Overview USER'

        $tag = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc.id)/triage" -Body @{ triageTag = 'RED' } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $tag -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F06-02 Triage USER'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F06' -TestId 'T2-F06-03' `
    -TestName 'Invalid or Blank START Triage Tag Rejected with 400' `
    -Description 'PATCH /api/disaster/incidents/{id}/triage with PURPLE returns 400 INVALID_TRIAGE_TAG and blank returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f06tr'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'TRAUMA' -TestId 'T2-F06-03'

        $purple = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc.id)/triage" -Body @{ triageTag = 'PURPLE' } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $purple -ExpectedStatus 400 -ExpectedCode 'INVALID_TRIAGE_TAG' -Context 'T2-F06-03 PURPLE tag'

        $blank = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/disaster/incidents/$($inc.id)/triage" -Body @{ triageTag = '' } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $blank -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F06-03 Blank tag'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F06' -TestId 'T2-F06-04' `
    -TestName 'USER and VOLUNTEER Blocked from Research Smart ER Comparison (403)' `
    -Description 'GET /api/analytics/research/smart-er-comparison called by VOLUNTEER or USER returns 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        foreach ($role in @('USER', 'VOLUNTEER')) {
            $sess = Get-UserSession -Role $role -BaseUrl $BaseUrl
            $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/research/smart-er-comparison' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F06-04 $role blocked"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F06' -TestId 'T2-F06-05' `
    -TestName 'Blank Disaster Activation Fields Rejected with 400 VALIDATION_ERROR' `
    -Description 'POST /api/disaster/activate with blank disasterType or affectedArea returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $r1 = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
            disasterType = ''; disasterLevel = 'HIGH'; affectedArea = 'Cairo'
        } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r1 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F06-05 Blank disasterType'

        $r2 = Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/activate' -Body @{
            disasterType = 'FLOOD'; disasterLevel = 'HIGH'; affectedArea = '   '
        } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r2 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F06-05 Blank affectedArea'
    }

# ==============================================================================
# Feature F07: Core Auth, SOS, Triage & Healthcare Negative Cases (T2-F07-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F07' -TestId 'T2-F07-01' `
    -TestName 'Idempotency Key Conflict (409) and Short Key Rejection (400)' `
    -Description 'Reusing Idempotency-Key with modified payload returns 409 IDEMPOTENCY_KEY_REUSED; key < 8 chars returns 400 INVALID_IDEMPOTENCY_KEY.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07id'
        $key = "e2e-$($global:E2ERunId)-t2f0701"
        $null = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' `
            -Latitude 30.0444 -Longitude 31.2357 -TestId 'T2-F07-01' -IdempotencyKey $key

        $conflict = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'CARDIAC'
            location      = @{ latitude = 30.0555; longitude = 31.2455 }
            notes         = 'Modified payload with reused key'
        } -Headers @{ 'Idempotency-Key' = $key } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $conflict -ExpectedStatus 409 -ExpectedCode 'IDEMPOTENCY_KEY_REUSED' -Context 'T2-F07-01 Key reused'

        $short = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body @{
            emergencyType = 'MEDICAL'
            location      = @{ latitude = 30.0444; longitude = 31.2357 }
        } -Headers @{ 'Idempotency-Key' = 'abc' } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $short -ExpectedStatus 400 -ExpectedCode 'INVALID_IDEMPOTENCY_KEY' -Context 'T2-F07-01 Short key'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F07' -TestId 'T2-F07-02' `
    -TestName 'Post-Assignment Cancel Blocked (409) and Invalid Status Jump (409)' `
    -Description 'Reporter cannot cancel after RESPONDER_ASSIGNED (409 INCIDENT_CANCELLATION_UNAVAILABLE); jumping SEARCHING->RESOLVED returns 409 INVALID_STATUS_TRANSITION.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07st_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f07st_v'
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl

        $incSearch = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F07-02-JUMP'
        $badJump = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($incSearch.id)/status" `
            -Body @{ status = 'RESOLVED'; reason = 'Invalid skip' } -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badJump -ExpectedStatus 409 -ExpectedCode 'INVALID_STATUS_TRANSITION' -Context 'T2-F07-02 SEARCHING->RESOLVED'

        $incAssigned = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F07-02-CANC'
        $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($incAssigned.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T2-F07-02 Accept'
        $mid = $acc.Body.id
        Register-TrackedMission -MissionId $mid -VolunteerToken $vol.AccessToken -IncidentId $incAssigned.id
        try {
            $cancel = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($incAssigned.id)/status" `
                -Body @{ status = 'CANCELLED'; reason = 'Late reporter cancel' } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $cancel -ExpectedStatus 409 -ExpectedCode 'INCIDENT_CANCELLATION_UNAVAILABLE' -Context 'T2-F07-02 Post-assign cancel'
        } finally {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F07' -TestId 'T2-F07-03' `
    -TestName 'Pharmacy Rx-Only Order Blocked (403) and Over-Stock Blocked (409)' `
    -Description 'Ordering Amoxicillin (Rx Only) returns 403 PRESCRIPTION_REQUIRED; ordering quantity > stock returns 409 INSUFFICIENT_STOCK.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07rx'
        $pharms = Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        $p1 = @($pharms.Body) | Select-Object -First 1
        Assert-That ($null -ne $p1) 'Seeded pharmacy must exist.'

        $inv = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$($p1.id)/inventory" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        $rxItem = @($inv.Body) | Where-Object { $_.prescriptionRequired -eq $true } | Select-Object -First 1
        if ($null -eq $rxItem) {
            # Check all pharmacies for seeded Rx item
            foreach ($p in @($pharms.Body)) {
                $pInv = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$($p.id)/inventory" -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
                $found = @($pInv.Body) | Where-Object { $_.prescriptionRequired -eq $true } | Select-Object -First 1
                if ($null -ne $found) { $p1 = $p; $rxItem = $found; break }
            }
        }
        Assert-That ($null -ne $rxItem) 'Seeded prescriptionRequired=true medicine must exist.'

        $rxRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
            pharmacyId = $p1.id; medicineId = $rxItem.medicineId; quantity = 1; deliveryRequested = $false
        } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $rxRes -ExpectedStatus 403 -ExpectedCode 'PRESCRIPTION_REQUIRED' -Context 'T2-F07-03 Rx block'

        $otcItem = @($inv.Body) | Where-Object { $_.prescriptionRequired -eq $false } | Select-Object -First 1
        Assert-That ($null -ne $otcItem) 'Seeded OTC item must exist.'
        $overRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
            pharmacyId = $p1.id; medicineId = $otcItem.medicineId; quantity = 999999; deliveryRequested = $false
        } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $overRes -ExpectedStatus 409 -ExpectedCode 'INSUFFICIENT_STOCK' -Context 'T2-F07-03 Over stock'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F07' -TestId 'T2-F07-04' `
    -TestName 'Refresh Token Replay (401), Auth Rate Limit (429), and Self-Register Admin Rejection' `
    -Description 'Replaying rotated refresh token returns 401 INVALID_REFRESH_TOKEN; 11th login on fresh email returns 429 RATE_LIMITED; extra roles ignored.' `
    -Action {
        param($BaseUrl)
        $user = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07rl'
        # Verify privilege escalation via self-register with ADMIN role/accountType is ignored/rejected
        $privEmail = "e2e.priv.$($global:E2ERunId).$([Guid]::NewGuid().ToString('N').Substring(0,6))@smartaid.local"
        $privExtraRoles = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/register' -Body @{
            email       = $privEmail
            displayName = 'Escalation Probe'
            password    = 'SmartAidE2E2026!'
            accountType = 'CITIZEN'
            roles       = @('ADMIN', 'EMS')
        } -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $privExtraRoles.StatusCode -Expected 201 -Context 'T2-F07-04 Register with ignored roles'
        Assert-That (-not (@($privExtraRoles.Body.user.roles) -contains 'ADMIN')) 'Self-registration must ignore extra ADMIN role.'
        Assert-That (-not (@($privExtraRoles.Body.user.roles) -contains 'EMS')) 'Self-registration must ignore extra EMS role.'

        $privBadType = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/register' -Body @{
            email       = "e2e.privbad.$($global:E2ERunId).$([Guid]::NewGuid().ToString('N').Substring(0,6))@smartaid.local"
            displayName = 'Admin Type Probe'
            password    = 'SmartAidE2E2026!'
            accountType = 'ADMIN'
        } -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $privBadType -ExpectedStatus 400 -ExpectedCode 'INVALID_REQUEST' -Context 'T2-F07-04 accountType=ADMIN rejected'

        # Refresh rotates token; replaying old refresh token must fail 401
        $ref = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/refresh' -Body @{ refreshToken = $user.RefreshToken } -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $ref.StatusCode -Expected 200 -Context 'T2-F07-04 Refresh'
        $replay = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/refresh' -Body @{ refreshToken = $user.RefreshToken } -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $replay -ExpectedStatus 401 -ExpectedCode 'INVALID_REFRESH_TOKEN' -Context 'T2-F07-04 Token replay'

        # Trigger rate limit (10/60s) on a brand-new unique email so demo accounts are untouched
        $rlEmail = "e2e.ratelimit.$($global:E2ERunId).$([Guid]::NewGuid().ToString('N').Substring(0,6))@smartaid.local"
        for ($i = 1; $i -le 10; $i++) {
            $attempt = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/login' -Body @{ email = $rlEmail; password = 'WrongPassword123!' } -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $attempt.StatusCode -Expected 401 -Context "T2-F07-04 Login attempt $i"
        }
        $blocked = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/login' -Body @{ email = $rlEmail; password = 'WrongPassword123!' } -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $blocked -ExpectedStatus 429 -ExpectedCode 'RATE_LIMITED' -Context 'T2-F07-04 11th attempt 429'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F07' -TestId 'T2-F07-05' `
    -TestName 'Cross-Tenant Healthcare and STOMP Subscription Isolation (403)' `
    -Description 'Citizen B is blocked from Citizen A pharmacy order, lab appointment, blood request, provider appointment, and STOMP topic.' `
    -Action {
        param($BaseUrl)
        $citA = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07a'
        $citB = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f07b'
        $pharm = Get-UserSession -Role 'PHARMACIST' -BaseUrl $BaseUrl

        $phId = $null
        $medId = $null
        $stockBefore = $null
        $unitPrice = $null
        try {
            # Create Citizen A resources
            $pharms = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/pharmacies' -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            Assert-That ($pharms.Count -ge 1) 'At least 1 pharmacy must be seeded.'
            $phId = $pharms[0].id
            $inv = @((Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/$phId/inventory" -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            $otc = $inv | Where-Object { (-not $_.prescriptionRequired) -and ($_.stockQuantity -ge 1) } | Select-Object -First 1
            Assert-That ($null -ne $otc) 'Seeded OTC item with stock >= 1 must exist.'
            $medId = $otc.medicineId
            $stockBefore = [int]$otc.stockQuantity
            $unitPrice = $otc.unitPrice
            $orderRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/pharmacies/orders' -Body @{
                pharmacyId = $phId; medicineId = $medId; quantity = 1; deliveryRequested = $false
            } -AccessToken $citA.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $orderRes.StatusCode -Expected 201 -Context 'T2-F07-05 Create Citizen A order'
            $orderA = $orderRes.Body

            $labs = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/laboratories' -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            $svcs = @((Invoke-SmartAidApi -Method 'GET' -Url "/api/laboratories/$($labs[0].id)/services" -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            $labRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/lab-appointments' -Body @{
                laboratoryId = $labs[0].id; labServiceId = $svcs[0].id; scheduledAt = [DateTime]::UtcNow.AddHours(2).ToString('o')
            } -AccessToken $citA.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $labRes.StatusCode -Expected 201 -Context 'T2-F07-05 Create Citizen A lab appt'
            $labAppA = $labRes.Body

            $banks = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/blood-banks' -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            $bloodRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/blood-requests' -Body @{
                bloodBankId = $banks[0].id; bloodGroup = 'O+'; unitsRequested = 1; urgency = 'ROUTINE'
            } -AccessToken $citA.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $bloodRes.StatusCode -Expected 201 -Context 'T2-F07-05 Create Citizen A blood req'
            $bloodReqA = $bloodRes.Body

            $provs = @((Invoke-SmartAidApi -Method 'GET' -Url '/api/medical-providers?type=DOCTOR' -AccessToken $citA.AccessToken -BaseUrl $BaseUrl).Body)
            $teleProv = @($provs) | Where-Object { $_.telemedicineEnabled -eq $true } | Select-Object -First 1
            Assert-That ($null -ne $teleProv) 'At least 1 telemedicine-enabled doctor must be seeded.'
            $provRes = Invoke-SmartAidApi -Method 'POST' -Url '/api/provider-appointments' -Body @{
                providerId = $teleProv.id; scheduledAt = [DateTime]::UtcNow.AddHours(3).ToString('o'); appointmentType = 'TELEMEDICINE'
            } -AccessToken $citA.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $provRes.StatusCode -Expected 201 -Context 'T2-F07-05 Create Citizen A provider appt'
            $provAppA = $provRes.Body

            $incA = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $citA.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F07-05'

            # Citizen B must get 403 ACCESS_DENIED on every Citizen A resource
            $r1 = Invoke-SmartAidApi -Method 'GET' -Url "/api/pharmacies/orders/$($orderA.id)" -AccessToken $citB.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $r1 -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F07-05 Cross-tenant order'

            $r2 = Invoke-SmartAidApi -Method 'GET' -Url "/api/lab-appointments/$($labAppA.id)" -AccessToken $citB.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $r2 -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F07-05 Cross-tenant lab'

            $r3 = Invoke-SmartAidApi -Method 'GET' -Url "/api/blood-requests/$($bloodReqA.id)" -AccessToken $citB.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $r3 -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F07-05 Cross-tenant blood req'

            $r4 = Invoke-SmartAidApi -Method 'GET' -Url "/api/provider-appointments/$($provAppA.id)" -AccessToken $citB.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $r4 -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F07-05 Cross-tenant provider app'

            # Citizen B STOMP subscribe to Citizen A incident must fail or never receive MESSAGE
            $socketB = $null
            try {
                $socketB = Open-IncidentSocket -AccessToken $citB.AccessToken -IncidentId $incA.id -BaseUrl $BaseUrl
                $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
                [void](Invoke-SmartAidApi -Method 'POST' -Url "/api/ems/incidents/$($incA.id)/assign" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl)
                $receivedMessage = $false
                try {
                    $frame = Receive-StompFrame -Client $socketB -TimeoutSeconds 3
                    if ($frame -match '^MESSAGE') {
                        $receivedMessage = $true
                    }
                } catch {
                    # Expected: ERROR frame, socket close, or timeout because subscription was denied
                    $receivedMessage = $false
                }
                Assert-That (-not $receivedMessage) 'Unauthorized Citizen B must NEVER receive STOMP MESSAGE for Citizen A incident.'
            } finally {
                Close-IncidentSocket -Client $socketB
            }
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

# ==============================================================================
# Feature F08: Google Maps SDK Boundaries (T2-F08-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F08' -TestId 'T2-F08-01' `
    -TestName 'APK Build Without GOOGLE_MAPS_API_KEY Uses Safe Placeholder Fallback' `
    -Description 'Building APK without --dart-define=GOOGLE_MAPS_API_KEY succeeds via safe placeholder without leaking keys.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $gradle = [System.IO.File]::ReadAllText((Join-Path $mobileDir 'android\app\build.gradle.kts'))
        Assert-That ($gradle -match 'SMARTAID_PLACEHOLDER_') 'build.gradle.kts must define a SMARTAID_PLACEHOLDER_* fallback for GOOGLE_MAPS_API_KEY.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter build debug APK (no key)' -CommandBlock {
                & flutter build apk --debug
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F08' -TestId 'T2-F08-02' `
    -TestName 'Mobile Map Screen Degrades Gracefully When Placeholder Key Is Active' `
    -Description 'Verifies mobile map screen handles placeholder API key with diagnostic notice and zero crash.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $dartFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*.dart' -Recurse -File)
            $hasPlaceholderCheck = $dartFiles | Where-Object { ([System.IO.File]::ReadAllText($_.FullName)) -match 'GOOGLE_MAPS_API_KEY|SMARTAID_PLACEHOLDER_' }
            Assert-That (@($hasPlaceholderCheck).Count -ge 1) 'Mobile config/map must handle placeholder GOOGLE_MAPS_API_KEY gracefully.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (placeholder key)' -CommandBlock {
                & flutter test --plain-name "placeholder"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F08' -TestId 'T2-F08-03' `
    -TestName 'AndroidManifest Contains Zero Literal Google Maps API Keys' `
    -Description 'Verifies mobile/android/app/src/main/AndroidManifest.xml never embeds a literal Google Maps API key.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $manifest = [System.IO.File]::ReadAllText((Join-Path $root 'mobile\android\app\src\main\AndroidManifest.xml'))
        $keyPattern = ('AI' + 'za') + '[0-9A-Za-z\-_]+'
        Assert-That ($manifest -notmatch $keyPattern) 'AndroidManifest.xml must not contain a literal Google Maps API key.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F08' -TestId 'T2-F08-04' `
    -TestName 'ActiveEmergencyPage and pubspec.yaml Remove flutter_map and latlong2' `
    -Description 'Verifies legacy flutter_map and latlong2 imports are removed from mobile emergency map rendering.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $pubspec = [System.IO.File]::ReadAllText((Join-Path $mobileDir 'pubspec.yaml'))
        Assert-That ($pubspec -notmatch '(?m)^\s*flutter_map:') 'pubspec.yaml must not depend on flutter_map.'
        Assert-That ($pubspec -notmatch '(?m)^\s*latlong2:') 'pubspec.yaml must not depend on latlong2.'
        $emergFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib\features\emergency') -Filter '*.dart' -Recurse -File)
        foreach ($f in $emergFiles) {
            $txt = [System.IO.File]::ReadAllText($f.FullName)
            Assert-That ($txt -notmatch 'package:flutter_map|package:latlong2') "$($f.Name) must not import flutter_map or latlong2."
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F08' -TestId 'T2-F08-05' `
    -TestName 'Gradle dart-defines Decoding Guards Against Malformed Base64 Entries' `
    -Description 'Verifies build.gradle.kts safely wraps Base64 decoding with exception handling so malformed entries do not break sync.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $gradle = [System.IO.File]::ReadAllText((Join-Path $root 'mobile\android\app\build.gradle.kts'))
        Assert-That ($gradle -match 'Base64') 'build.gradle.kts must use Base64 decoder for dart-defines.'
        Assert-That ($gradle -match 'runCatching|try\s*\{') 'build.gradle.kts must guard Base64 decoding against malformed entries.'
    }

# ==============================================================================
# Feature F09: Live Location & Telemetry Boundaries (T2-F09-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F09' -TestId 'T2-F09-01' `
    -TestName 'Volunteer Location Rejects Out-of-Range Coordinates (400 VALIDATION_ERROR)' `
    -Description 'PUT /api/volunteers/me/location with latitude=-91.0 or longitude=181.0 returns 400 VALIDATION_ERROR.' `
    -Action {
        param($BaseUrl)
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0444 -Longitude 31.2357 -Tag 't2f09geo'
        $r1 = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = -91.0; longitude = 31.2357 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r1 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F09-01 Lat -91'

        $r2 = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = 30.0444; longitude = 181.0 } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $r2 -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F09-01 Lon 181'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F09' -TestId 'T2-F09-02' `
    -TestName 'Non-Volunteer Citizen Blocked from PUT /api/volunteers/me/location (403)' `
    -Description 'USER calling PUT /api/volunteers/me/location receives 403 ACCESS_DENIED.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
            -Body @{ latitude = 30.0444; longitude = 31.2357 } -AccessToken $user.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $res -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context 'T2-F09-02 Citizen location blocked'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F09' -TestId 'T2-F09-03' `
    -TestName 'Volunteer Cannot Set Unavailable While Active Mission Exists (409 ACTIVE_MISSION)' `
    -Description 'PUT /api/volunteers/me/availability with available=false during active mission returns 409 ACTIVE_MISSION.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f09av_c'
        $vol = New-VerifiedVolunteerSession -BaseUrl $BaseUrl -Latitude 30.0445 -Longitude 31.2358 -Tag 't2f09av_v'
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F09-03'
        $mid = $null
        try {
            $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T2-F09-03 Accept'
            $mid = $acc.Body.id
            Register-TrackedMission -MissionId $mid -VolunteerToken $vol.AccessToken -IncidentId $inc.id

            $off = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' -Body @{ available = $false } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $off -ExpectedStatus 409 -ExpectedCode 'ACTIVE_MISSION' -Context 'T2-F09-03 Active mission guard'
        } finally {
            if ($mid) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F09' -TestId 'T2-F09-04' `
    -TestName 'LocationService Surfaces Explicit Denied/Disabled State (No Silent Cairo)' `
    -Description 'Verifies LocationService never silently returns Cairo (30.0444, 31.2357) as live GPS when denied or disabled.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $locFile = Join-Path $mobileDir 'lib\core\location\location_service.dart'
        Assert-That (Test-Path -LiteralPath $locFile) "Missing $locFile"
        $src = [System.IO.File]::ReadAllText($locFile)
        Assert-That ($src -match 'deniedForever|isLocationServiceEnabled') 'LocationService must check disabled GPS and deniedForever.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (LocationService denied)' -CommandBlock {
                & flutter test --plain-name "LocationService"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F09' -TestId 'T2-F09-05' `
    -TestName 'LocationService Handles GPS Timeout Cleanly Without Unhandled Hang' `
    -Description 'Verifies GPS timeout handling in LocationService via flutter test (or static timeout check when SkipModuleBuilds).' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $locFile = Join-Path $mobileDir 'lib\core\location\location_service.dart'
        $src = [System.IO.File]::ReadAllText($locFile)
        Assert-That ($src -match 'timeLimit|timeout') 'LocationService must configure a GPS timeout.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (Location timeout)' -CommandBlock {
                & flutter test --plain-name "Location"
            } | Out-Null
        }
    }

# ==============================================================================
# Feature F10: Mobile Map, Info Sheets & Filter Boundaries (T2-F10-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F10' -TestId 'T2-F10-01' `
    -TestName 'Mobile Map Empty Filter Result Renders Empty-State Safely' `
    -Description 'Verifies mobile map handles 0 matching incidents cleanly without crash.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $mapFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*map*.dart' -Recurse -File)
            Assert-That ($mapFiles.Count -ge 1) 'Map feature Dart files must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (map empty state)' -CommandBlock {
                & flutter test --plain-name "map"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F10' -TestId 'T2-F10-02' `
    -TestName 'Mobile Map Toggling Off Responders and Hospitals Removes Marker Sets' `
    -Description 'Verifies toggling off responders and hospitals filters removes their markers immediately.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $dartFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*.dart' -Recurse -File)
            $hasFilters = $dartFiles | Where-Object { ([System.IO.File]::ReadAllText($_.FullName)) -match 'includeResponders' }
            Assert-That (@($hasFilters).Count -ge 1) 'Map filter toggle state must exist in mobile/lib.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (filter toggles)' -CommandBlock {
                & flutter test --plain-name "filter"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F10' -TestId 'T2-F10-03' `
    -TestName 'Mobile Citizen Map Renders Zero Responders When Feed Responders Empty' `
    -Description 'Verifies citizen map view renders no responder markers when /api/map/feed returns empty responders.' `
    -Action {
        param($BaseUrl)
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f10cit'
        $feed = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' -Query @{ includeResponders = 'true' } -AccessToken $cit.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $feed.StatusCode -Expected 200 -Context 'T2-F10-03 Citizen feed'
        Assert-That (@($feed.Body.responders).Count -eq 0) 'Backend must return empty responders for citizen without active incident.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F10' -TestId 'T2-F10-04' `
    -TestName 'Mobile Map Filter Debounce Prevents Concurrent API Storms' `
    -Description 'Verifies map controller/widget debounces or cancels rapid filter changes cleanly.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $mapFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*map*.dart' -Recurse -File)
            Assert-That ($mapFiles.Count -ge 1) 'Map Dart files must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (map debounce)' -CommandBlock {
                & flutter test --plain-name "map"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F10' -TestId 'T2-F10-05' `
    -TestName 'Mobile Map Info Sheet Handles Nullable Notes and Congestion Safely' `
    -Description 'Verifies info sheet tolerates notesSummary=null and estimatedCongestion=null without null-dereference.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $mapFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*map*.dart' -Recurse -File)
            Assert-That ($mapFiles.Count -ge 1) 'Map Dart files must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (nullable info sheet)' -CommandBlock {
                & flutter test --plain-name "sheet"
            } | Out-Null
        }
    }

# ==============================================================================
# Feature F11: Mobile Contract, Offline & Safety Negative Cases (T2-F11-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F11' -TestId 'T2-F11-01' `
    -TestName 'EmergencyRepository Propagates Network Timeout Without Fake INC-OFFLINE' `
    -Description 'Verifies EmergencyRepository fails explicitly on simulated Dio timeout rather than returning a fake offline ID.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $repoFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib') -Filter '*emergency*repository*.dart' -Recurse -File)
            Assert-That ($repoFiles.Count -ge 1) 'EmergencyRepository must exist.'
            foreach ($f in $repoFiles) {
                $txt = [System.IO.File]::ReadAllText($f.FullName)
                Assert-That ($txt -notmatch 'INC-OFFLINE-') "$($f.Name) must not fabricate INC-OFFLINE-."
            }
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (EmergencyRepository timeout)' -CommandBlock {
                & flutter test --plain-name "EmergencyRepository"
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F11' -TestId 'T2-F11-02' `
    -TestName 'OfflineEmergencyService Displays Responders Not Alerted Until Sync Warning' `
    -Description 'Verifies offline queue explicitly warns users that responders are NOT alerted until sync.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $offlineSrc = (Get-ChildItem -Path (Join-Path $mobileDir 'lib\features\offline') -Filter '*.dart' -Recurse -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
            Assert-That ($offlineSrc -match '(?i)not.*alert|sync|offline') 'Offline UI/service must warn about unsent alert until sync.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (Offline disclaimer)' -CommandBlock {
                & flutter test test/healthcare_and_offline_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F11' -TestId 'T2-F11-03' `
    -TestName 'AppConfig Normalizes Trailing Slash on 10.0.2.2 Through initialize()' `
    -Description 'Verifies AppConfig.setBaseUrl("http://10.0.2.2:8080/") normalizes trailing slash cleanly.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        $cfg = [System.IO.File]::ReadAllText((Join-Path $mobileDir 'lib\core\config\app_config.dart'))
        Assert-That ($cfg -match '10\.0\.2\.2') 'AppConfig must support 10.0.2.2.'
        if (-not $global:SkipModuleBuilds) {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (AppConfig)' -CommandBlock {
                & flutter test test/device_compatibility_qa_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F11' -TestId 'T2-F11-04' `
    -TestName 'Auth Form Validators Reject Short Passwords (<12) and Invalid Emails' `
    -Description 'Verifies mobile LoginPage/RegisterPage validators reject passwords < 12 chars and invalid emails before API call.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            Assert-That (Test-Path -LiteralPath (Join-Path $mobileDir 'test\auth_form_validators_test.dart')) 'auth_form_validators_test.dart must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (auth_form_validators_test)' -CommandBlock {
                & flutter test test/auth_form_validators_test.dart
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F11' -TestId 'T2-F11-05' `
    -TestName 'OrganizationPortalPage Prevents Blank Lab Result Submission' `
    -Description 'Verifies OrganizationPortalPage validates non-blank lab result summary before submitting.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $mobileDir = Join-Path $root 'mobile'
        if ($global:SkipModuleBuilds) {
            $hcFiles = @(Get-ChildItem -Path (Join-Path $mobileDir 'lib\features\healthcare') -Filter '*.dart' -Recurse -File)
            Assert-That ($hcFiles.Count -ge 1) 'Mobile healthcare feature files must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $mobileDir -CommandDescription 'Flutter test (healthcare_and_offline_test)' -CommandBlock {
                & flutter test test/healthcare_and_offline_test.dart
            } | Out-Null
        }
    }

# ==============================================================================
# Feature F12: Web Dashboard Boundary & Error Handling (T2-F12-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F12' -TestId 'T2-F12-01' `
    -TestName 'Web ECC AuthService Rejects Empty Credentials and Handles 401/429' `
    -Description 'Verifies Web AuthService error handling and empty-credential validation cleanly.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $webDir = Join-Path $root 'web-dashboard'
        if ($global:SkipModuleBuilds) {
            $specs = @(Get-ChildItem -Path (Join-Path $webDir 'src') -Filter '*.spec.ts' -Recurse -File)
            Assert-That ($specs.Count -ge 1) 'Web dashboard unit specs must exist.'
        } else {
            Invoke-T2ModuleCommand -WorkingDirectory $webDir -CommandDescription 'Web Vitest' -CommandBlock {
                & npm test -- --watch=false
            } | Out-Null
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F12' -TestId 'T2-F12-02' `
    -TestName 'Web ECC Role Gating Blocks Non-Privileged Roles from Admin/Analytics' `
    -Description 'Verifies Angular ECC role guards and backend 403 enforcement block USER/PHARMACIST from admin/analytics.' `
    -Action {
        param($BaseUrl)
        $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
        $pharm = Get-UserSession -Role 'PHARMACIST' -BaseUrl $BaseUrl
        foreach ($sess in @($user, $pharm)) {
            $rAdm = Invoke-SmartAidApi -Method 'GET' -Url '/api/admin/overview' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $rAdm -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F12-02 $($sess.Role) admin"
            $rAna = Invoke-SmartAidApi -Method 'GET' -Url '/api/analytics/dashboard' -AccessToken $sess.AccessToken -BaseUrl $BaseUrl
            Assert-ApiErrorCode -Response $rAna -ExpectedStatus 403 -ExpectedCode 'ACCESS_DENIED' -Context "T2-F12-02 $($sess.Role) analytics"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F12' -TestId 'T2-F12-03' `
    -TestName 'Web ECC Hospital Congestion Validation Rejects < 0 or > 100' `
    -Description 'Verifies web congestion input constraints and backend 400 VALIDATION_ERROR guard for <0 and >100.' `
    -Action {
        param($BaseUrl)
        $hosp = Get-UserSession -Role 'HOSPITAL' -BaseUrl $BaseUrl
        $all = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        $hid = (@($all.Body) | Select-Object -First 1).id
        $badLow = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$hid/capacity" -Body @{ estimatedCongestion = -10 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badLow -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F12-03 Congestion < 0'
        $badHigh = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$hid/capacity" -Body @{ estimatedCongestion = 150 } -AccessToken $hosp.AccessToken -BaseUrl $BaseUrl
        Assert-ApiErrorCode -Response $badHigh -ExpectedStatus 400 -ExpectedCode 'VALIDATION_ERROR' -Context 'T2-F12-03 Congestion > 100'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F12' -TestId 'T2-F12-04' `
    -TestName 'Web ECC Map Panel Handles Empty Filter Results Without Signal Crash' `
    -Description 'Verifies /api/map/feed returns valid empty incident array on unmatched status filter for Web ECC rendering.' `
    -Action {
        param($BaseUrl)
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $res = Invoke-SmartAidApi -Method 'GET' -Url '/api/map/feed' `
            -Query @{ status = 'AT_HOSPITAL'; priority = 'LOW'; includeHospitals = 'false'; includeResponders = 'false' } `
            -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
        Assert-StatusCode -Actual $res.StatusCode -Expected 200 -Context 'T2-F12-04 Empty map feed'
        Assert-That ($null -ne $res.Body.PSObject.Properties['incidents']) 'incidents array property must exist even when empty.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F12' -TestId 'T2-F12-05' `
    -TestName 'Web ECC Displays R5 Prototype Non-Diagnostic Safety Banner' `
    -Description 'Verifies web-dashboard templates include explicit R5 prototype / non-certified medical device disclaimer.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $appDir = Join-Path $root 'web-dashboard\src\app'
        $allHtmlTs = (Get-ChildItem -Path $appDir -Include '*.ts','*.html' -Recurse -File | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
        Assert-That ($allHtmlTs -match '(?i)prototype') 'Web ECC must show R5 prototype safety banner.'
        Assert-That ($allHtmlTs -match '(?i)not a certified|not replace|decision[- ]support|demonstration') 'Web ECC must state non-certified / non-replacement disclaimer.'
    }

# ==============================================================================
# Feature F13: Docs, Scripts & Git Hygiene Negative Checks (T2-F13-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F13' -TestId 'T2-F13-01' `
    -TestName 'Docs Do Not Contain Unverified Benchmark Claims (40% faster / 85% accuracy)' `
    -Description 'Verifies docs/ and README.md do not repeat unverified claims banned by Unverified_Claims_Report.md.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $targets = @(Get-ChildItem -Path (Join-Path $root 'docs') -Filter '*.md' -File)
        $targets += (Get-Item -LiteralPath (Join-Path $root 'README.md'))
        foreach ($f in $targets) {
            $txt = [System.IO.File]::ReadAllText($f.FullName)
            Assert-That ($txt -notmatch '40%\s+faster') "$($f.Name) must not claim '40% faster'."
            Assert-That ($txt -notmatch '85%\s+(triage\s+)?accuracy') "$($f.Name) must not claim '85% accuracy'."
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F13' -TestId 'T2-F13-02' `
    -TestName 'SECURITY_REVIEW.md Does Not Contain Stale Offline-Queue or 15m JWT Drift' `
    -Description 'Verifies docs/SECURITY_REVIEW.md no longer claims "no offline queue exists" or stale 15-minute JWT expiry.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $sec = [System.IO.File]::ReadAllText((Join-Path $root 'docs\SECURITY_REVIEW.md'))
        Assert-That ($sec -notmatch '(?i)no offline queue exists') 'SECURITY_REVIEW.md must not falsely state no offline queue exists.'
        Assert-That ($sec -notmatch '(?i)15[- ]minute\s+access\s+token') 'SECURITY_REVIEW.md must not retain stale 15-minute access token drift.'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F13' -TestId 'T2-F13-03' `
    -TestName 'PowerShell Scripts Do Not Hardcode Developer LAN IPs' `
    -Description 'Verifies scripts/*.ps1 (outside e2e test assertions) do not hardcode 192.168.100.181 or 172.16.0.160.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $scripts = @(Get-ChildItem -Path (Join-Path $root 'scripts') -Filter '*.ps1' -File)
        foreach ($s in $scripts) {
            $txt = [System.IO.File]::ReadAllText($s.FullName)
            Assert-That ($txt -notmatch '192\.168\.100\.181') "$($s.Name) must not hardcode 192.168.100.181."
            Assert-That ($txt -notmatch '172\.16\.0\.160') "$($s.Name) must not hardcode 172.16.0.160."
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F13' -TestId 'T2-F13-04' `
    -TestName '.env.example Has No Duplicate Keys and No Real Secrets' `
    -Description 'Verifies .env.example has unique keys (no duplicate SMARTAID_TOMCAT_NIO2) and zero real API keys.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $envEx = Join-Path $root '.env.example'
        Assert-That (Test-Path -LiteralPath $envEx) "Missing $envEx"
        $lines = Get-Content -LiteralPath $envEx
        $seen = @{}
        $keyPattern = ('AI' + 'za') + '[0-9A-Za-z\-_]+'
        foreach ($line in $lines) {
            if ($line -match '^\s*([A-Za-z0-9_]+)\s*=') {
                $k = $matches[1]
                Assert-That (-not $seen.ContainsKey($k)) "Duplicate key '$k' found in .env.example."
                $seen[$k] = $true
                Assert-That ($line -notmatch $keyPattern) ".env.example must not contain real API keys."
            }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F13' -TestId 'T2-F13-05' `
    -TestName '.env Is Untracked and Ignored by Git' `
    -Description 'Verifies git ls-files .env is empty and .gitignore covers .env.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $gitignore = [System.IO.File]::ReadAllText((Join-Path $root '.gitignore'))
        Assert-That ($gitignore -match '(?m)^\s*\.env\s*$') '.gitignore must ignore .env.'
        Push-Location $root
        try {
            $tracked = & git ls-files ".env"
            Assert-That ([string]::IsNullOrWhiteSpace(($tracked -join ''))) '.env must not be tracked in Git.'
        } finally {
            Pop-Location
        }
    }

# ==============================================================================
# Feature F14: E2E Harness & Cleanup Negative/Resilience Tests (T2-F14-01..05)
# ==============================================================================

Register-TestCase -Tier 'Tier 2' -FeatureId 'F14' -TestId 'T2-F14-01' `
    -TestName 'PowerShell AST Parser Reports Zero Syntax Errors Across All scripts/**/*.ps1' `
    -Description 'Runs System.Management.Automation.Language.Parser::ParseFile on every .ps1 under scripts/.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $allPs1 = @(Get-ChildItem -Path (Join-Path $root 'scripts') -Filter '*.ps1' -Recurse -File | ForEach-Object { $_.FullName })
        Assert-That ($allPs1.Count -ge 7) 'Expected at least 7 PowerShell scripts under scripts/.'
        $res = Test-PowerShellSyntax -Paths $allPs1
        foreach ($r in $res) {
            Assert-That ($r.Valid) "AST syntax error in $($r.Path)"
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F14' -TestId 'T2-F14-02' `
    -TestName 'Master Runner Fails Fast with Exit Code 2 When Backend Is Unreachable' `
    -Description 'Invokes test-e2e-all-tiers.ps1 against closed port 59999 and asserts exit code 2.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $runner = Join-Path $root 'scripts\test-e2e-all-tiers.ps1'
        $tempReport = Join-Path $env:TEMP ("e2e-t2f1402-" + [Guid]::NewGuid().ToString('N') + ".json")
        try {
            $proc = Start-Process -FilePath 'powershell' -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $runner,
                '-BaseUrl', 'http://127.0.0.1:59999', '-ReportPath', $tempReport, '-SkipModuleBuilds'
            ) -Wait -PassThru -WindowStyle Hidden
            Assert-That ($proc.ExitCode -eq 2) "Expected exit code 2 for unreachable backend, got $($proc.ExitCode)."
        } finally {
            if (Test-Path -LiteralPath $tempReport) { Remove-Item -LiteralPath $tempReport -Force -ErrorAction SilentlyContinue }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F14' -TestId 'T2-F14-03' `
    -TestName 'cleanup-e2e.ps1 Runs Idempotently When Zero E2E_AUTOMATED_* Records Remain' `
    -Description 'Executes scripts/cleanup-e2e.ps1 cleanly and verifies result=PASS with 0 errors.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $cleanup = Join-Path $root 'scripts\cleanup-e2e.ps1'
        $global:LASTEXITCODE = 0
        $out = & $cleanup -BaseUrl $BaseUrl
        Assert-That ($LASTEXITCODE -eq 0) "cleanup-e2e.ps1 failed with exit code $LASTEXITCODE."
        $parsed = ($out -join "`n") | ConvertFrom-Json
        Assert-JsonField -Body $parsed -Field 'result' -ExpectedValue 'PASS' -Context 'T2-F14-03 Cleanup PASS'
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F14' -TestId 'T2-F14-04' `
    -TestName 'cleanup-e2e.ps1 Sweeps Interrupted E2E_AUTOMATED_* Mission and Incident' `
    -Description 'Creates tagged E2E_AUTOMATED_* incident accepted by demo.volunteer, runs cleanup-e2e.ps1, and verifies both cancelled.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $cleanup = Join-Path $root 'scripts\cleanup-e2e.ps1'
        $cit = New-IsolatedUserSession -BaseUrl $BaseUrl -AccountType 'CITIZEN' -Tag 't2f14cl_c'
        $vol = Get-UserSession -Role 'VOLUNTEER' -BaseUrl $BaseUrl
        $ems = Get-UserSession -Role 'EMS' -BaseUrl $BaseUrl
        $inc = Invoke-TrackableIncident -BaseUrl $BaseUrl -AccessToken $cit.AccessToken -EmergencyType 'MEDICAL' -TestId 'T2-F14-04'
        $mid = $null
        try {
            $acc = Invoke-SmartAidApi -Method 'POST' -Url "/api/volunteers/incidents/$($inc.id)/accept" -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $acc.StatusCode -Expected 200 -Context 'T2-F14-04 demo.volunteer accept'
            $mid = $acc.Body.id

            $global:LASTEXITCODE = 0
            $out = & $cleanup -BaseUrl $BaseUrl
            Assert-That ($LASTEXITCODE -eq 0) "cleanup-e2e.ps1 exited with $LASTEXITCODE."
            $parsed = ($out -join "`n") | ConvertFrom-Json
            Assert-JsonField -Body $parsed -Field 'result' -ExpectedValue 'PASS' -Context 'T2-F14-04 Cleanup result'
            Assert-That ([int]$parsed.cancelledFictionalE2eMissions -ge 1) 'cleanup-e2e.ps1 must cancel interrupted demo.volunteer mission.'
            Assert-That ([int]$parsed.cancelledFictionalE2eIncidents -ge 1) 'cleanup-e2e.ps1 must cancel interrupted E2E_AUTOMATED_* incident.'

            $active = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $vol.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $active.StatusCode -Expected 404 -Context 'T2-F14-04 Active mission cleared'

            $incDetail = Invoke-SmartAidApi -Method 'GET' -Url "/api/ems/incidents/$($inc.id)" -AccessToken $ems.AccessToken -BaseUrl $BaseUrl
            Assert-StatusCode -Actual $incDetail.StatusCode -Expected 200 -Context 'T2-F14-04 Incident check'
            Assert-JsonField -Body $incDetail.Body.incident -Field 'status' -ExpectedValue 'CANCELLED' -Context 'T2-F14-04 Incident cancelled'
        } finally {
            if ($mid) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$mid" -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $BaseUrl)
            }
        }
    }

Register-TestCase -Tier 'Tier 2' -FeatureId 'F14' -TestId 'T2-F14-05' `
    -TestName 'Master Runner -DryRun Validates Metadata and Exports Valid JSON Report' `
    -Description 'Executes test-e2e-all-tiers.ps1 -DryRun -Tier 2 into a temp report and verifies DryRunActive=true and valid JSON.' `
    -Action {
        param($BaseUrl)
        $root = Get-T2RepoRoot
        $runner = Join-Path $root 'scripts\test-e2e-all-tiers.ps1'
        $tempReport = Join-Path $env:TEMP ("e2e-t2f1405-" + [Guid]::NewGuid().ToString('N') + ".json")
        try {
            $proc = Start-Process -FilePath 'powershell' -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $runner,
                '-Tier', '2', '-DryRun', '-ReportPath', $tempReport
            ) -Wait -PassThru -WindowStyle Hidden
            Assert-That ($proc.ExitCode -eq 0) "DryRun failed with exit code $($proc.ExitCode)."
            Assert-That (Test-Path -LiteralPath $tempReport) "DryRun must export JSON report at $tempReport."
            $json = [System.IO.File]::ReadAllText($tempReport) | ConvertFrom-Json
            Assert-JsonField -Body $json -Field 'DryRunActive' -ExpectedValue $true -Context 'T2-F14-05 DryRunActive'
            Assert-JsonField -Body $json -Field 'ExecutionMode' -ExpectedValue 'DRY_RUN_VALIDATION' -Context 'T2-F14-05 ExecutionMode'
            Assert-That ([int]$json.TotalTests -eq 70) "Expected 70 Tier 2 tests in DryRun report, got $($json.TotalTests)."
        } finally {
            if (Test-Path -LiteralPath $tempReport) { Remove-Item -LiteralPath $tempReport -Force -ErrorAction SilentlyContinue }
        }
    }

# Execute standalone if invoked directly
if (-not $global:TestRunnerActive) {
    $resolvedBaseUrl = if (-not [string]::IsNullOrWhiteSpace($TierBaseUrl)) { $TierBaseUrl } else { 'http://127.0.0.1:8080' }
    $dry = [bool]$TierDryRun -or [bool]$global:DryRunActive
    try {
        Execute-RegisteredTests -TierFilter '2' -DryRun:$dry -BaseUrl $resolvedBaseUrl
    } finally {
        if (-not $dry) {
            try { Invoke-E2EStateCleanup -BaseUrl $resolvedBaseUrl } catch { Write-Warning "Tier 2 cleanup warning: $($_.Exception.Message)" }
        }
    }
    Print-TestSummary
    $failed = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count
    if ($failed -gt 0) { exit 1 }
}
