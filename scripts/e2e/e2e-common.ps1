# ==============================================================================
# Smart Aid Platform — E2E Test Suite Common Harness (e2e-common.ps1)
# Derived strictly from user requirements, PROJECT.md, and TEST_INFRA.md.
# ==============================================================================

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Global state containers
if ($null -eq $global:AllTestDefinitions) {
    $global:AllTestDefinitions = [System.Collections.Generic.List[PSCustomObject]]::new()
}
if ($null -eq $global:TestResults) {
    $global:TestResults = [System.Collections.Generic.List[PSCustomObject]]::new()
}
if ($null -eq $global:UserSessionCache) {
    $global:UserSessionCache = @{}
}
if ($null -eq $global:E2EUserCounter) {
    $global:E2EUserCounter = 0
}
if ($null -eq $global:DryRunActive) {
    $global:DryRunActive = $false
}
if ($null -eq $global:SkipModuleBuilds) {
    $global:SkipModuleBuilds = $false
}
if ([string]::IsNullOrWhiteSpace($global:E2EBaseUrl)) {
    $global:E2EBaseUrl = 'http://127.0.0.1:8080'
}

# ------------------------------------------------------------------------------
# 0. Run Context & AST Syntax Verification
# ------------------------------------------------------------------------------

function Initialize-E2ERunContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)][string]$RunId = ''
    )

    if ([string]::IsNullOrWhiteSpace($RunId)) {
        $global:E2ERunId = [Guid]::NewGuid().ToString('N').Substring(0, 12)
    } else {
        $global:E2ERunId = $RunId.Trim()
    }

    $global:E2EUserCounter = 0
    $global:E2ETracker = [PSCustomObject]@{
        RunId               = $global:E2ERunId
        Incidents           = [System.Collections.Generic.List[PSCustomObject]]::new()
        Missions            = [System.Collections.Generic.List[PSCustomObject]]::new()
        HospitalCongestions = [System.Collections.Generic.List[PSCustomObject]]::new()
        DisasterActivated   = $false
        RegisteredEmails    = [System.Collections.Generic.List[string]]::new()
        VolunteerSessions   = [System.Collections.Generic.List[PSCustomObject]]::new()
    }

    return $global:E2ETracker
}

if ($null -eq $global:E2ETracker -or [string]::IsNullOrWhiteSpace($global:E2ERunId)) {
    [void](Initialize-E2ERunContext)
}

function Test-PowerShellSyntax {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [Alias('Path')]
        [string[]]$Paths
    )

    $results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $failures = [System.Collections.Generic.List[string]]::new()

    foreach ($p in $Paths) {
        if ([string]::IsNullOrWhiteSpace($p) -or -not (Test-Path -LiteralPath $p)) {
            $failures.Add("Script file not found: '$p'")
            continue
        }

        $resolved = (Resolve-Path -LiteralPath $p).Path
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($resolved, [ref]$tokens, [ref]$errors)

        $errCount = if ($null -eq $errors) { 0 } else { $errors.Count }
        if ($errCount -gt 0) {
            foreach ($err in $errors) {
                $loc = $err.Extent
                $failures.Add("${resolved}:$($loc.StartLineNumber):$($loc.StartColumnNumber): $($err.Message)")
            }
        }

        $results.Add([PSCustomObject]@{
            Path       = $resolved
            ErrorCount = $errCount
            Valid      = ($errCount -eq 0)
        })
    }

    if ($failures.Count -gt 0) {
        throw ("PowerShell AST syntax check failed:`n - " + ($failures -join "`n - "))
    }

    return @($results)
}

# ------------------------------------------------------------------------------
# 1. Assertions Framework
# ------------------------------------------------------------------------------

function Assert-That {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][bool]$Condition,
        [Parameter(Mandatory=$false)][string]$Message = 'Assertion failed'
    )
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function Assert-StatusCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][int]$Actual,
        [Parameter(Mandatory=$true)][int]$Expected,
        [Parameter(Mandatory=$false)][string]$Context = ''
    )
    if ($Actual -ne $Expected) {
        $prefix = if ($Context) { "[$Context] " } else { "" }
        throw "${prefix}Expected HTTP status code $Expected, but received $Actual."
    }
}

function Get-JsonPropertyValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)]$Object,
        [Parameter(Mandatory=$true)][string]$Field
    )

    if ($null -eq $Object) {
        return [PSCustomObject]@{ Found = $false; Value = $null }
    }

    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Field)) {
            return [PSCustomObject]@{ Found = $true; Value = $Object[$Field] }
        }
    } elseif ($Object.PSObject.Properties[$Field]) {
        return [PSCustomObject]@{ Found = $true; Value = $Object.$Field }
    }

    # Support dot-notation traversal if flat property not found
    if ($Field.Contains('.')) {
        $current = $Object
        foreach ($segment in ($Field -split '\.')) {
            $step = Get-JsonPropertyValue -Object $current -Field $segment
            if (-not $step.Found) {
                return [PSCustomObject]@{ Found = $false; Value = $null }
            }
            $current = $step.Value
        }
        return [PSCustomObject]@{ Found = $true; Value = $current }
    }

    return [PSCustomObject]@{ Found = $false; Value = $null }
}

function Assert-JsonField {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)]$Body,
        [Parameter(Mandatory=$true)][string]$Field,
        [Parameter(Mandatory=$false)]$ExpectedValue = $null,
        [Parameter(Mandatory=$false)][string]$Context = ''
    )
    $prefix = if ($Context) { "[$Context] " } else { "" }
    if ($null -eq $Body) {
        throw "${prefix}Response body is null; unable to assert field '$Field'."
    }

    $lookup = Get-JsonPropertyValue -Object $Body -Field $Field
    if (-not $lookup.Found) {
        throw "${prefix}Field '$Field' does not exist in response object."
    }

    $actual = $lookup.Value
    if ($null -ne $ExpectedValue -and $actual -ne $ExpectedValue) {
        throw "${prefix}Expected field '$Field' to equal '$ExpectedValue', but received '$actual'."
    }
}

function Assert-ApiErrorCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Response,
        [Parameter(Mandatory=$true)][int]$ExpectedStatus,
        [Parameter(Mandatory=$true)][string]$ExpectedCode,
        [Parameter(Mandatory=$false)][string]$Context = ''
    )

    $prefix = if ($Context) { "[$Context] " } else { "" }

    $errBody = $Response
    if ($Response.PSObject.Properties['StatusCode']) {
        Assert-StatusCode -Actual ([int]$Response.StatusCode) -Expected $ExpectedStatus -Context $Context
        $errBody = if ($Response.PSObject.Properties['Json'] -and $null -ne $Response.Json) {
            $Response.Json
        } else {
            $Response.Body
        }
    }

    if ($null -eq $errBody) {
        throw "${prefix}Expected ApiError JSON envelope with code '$ExpectedCode', but response body was null."
    }

    Assert-JsonField -Body $errBody -Field 'code' -ExpectedValue $ExpectedCode -Context $Context
    Assert-JsonField -Body $errBody -Field 'status' -ExpectedValue $ExpectedStatus -Context $Context

    foreach ($requiredField in @('timestamp', 'path', 'traceId')) {
        $prop = Get-JsonPropertyValue -Object $errBody -Field $requiredField
        Assert-That $prop.Found "${prefix}ApiError envelope missing '$requiredField'."
        Assert-That (-not [string]::IsNullOrWhiteSpace([string]$prop.Value)) "${prefix}ApiError.$requiredField must be non-empty."
    }
}

# ------------------------------------------------------------------------------
# 2. HTTP Client (Invoke-SmartAidApi)
# ------------------------------------------------------------------------------

function Invoke-SmartAidApi {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Method,
        [Parameter(Mandatory=$false)][Alias('Path')][string]$Url = '',
        [Parameter(Mandatory=$false)]$Body = $null,
        [Parameter(Mandatory=$false)][string]$AccessToken = $null,
        [Parameter(Mandatory=$false)][string]$BaseUrl = 'http://127.0.0.1:8080',
        [Parameter(Mandatory=$false)][hashtable]$Headers = $null,
        [Parameter(Mandatory=$false)][hashtable]$Query = $null,
        [Parameter(Mandatory=$false)][int]$TimeoutSeconds = 30
    )

    if ([string]::IsNullOrWhiteSpace($Url)) {
        throw 'Invoke-SmartAidApi requires -Url (or -Path).'
    }

    $resolvedUrl = if ($Url.StartsWith('http://', [System.StringComparison]::OrdinalIgnoreCase) -or
                       $Url.StartsWith('https://', [System.StringComparison]::OrdinalIgnoreCase)) {
        $Url
    } else {
        $trimmedBase = $BaseUrl.TrimEnd('/')
        $trimmedPath = if ($Url.StartsWith('/')) { $Url } else { "/$Url" }
        "$trimmedBase$trimmedPath"
    }

    if ($null -ne $Query -and $Query.Count -gt 0) {
        $pairs = [System.Collections.Generic.List[string]]::new()
        foreach ($key in $Query.Keys) {
            $val = $Query[$key]
            if ($null -ne $val) {
                if ($val -is [System.Collections.IEnumerable] -and -not ($val -is [string])) {
                    foreach ($item in $val) {
                        $pairs.Add(([System.Uri]::EscapeDataString([string]$key) + '=' + [System.Uri]::EscapeDataString([string]$item)))
                    }
                } else {
                    $pairs.Add(([System.Uri]::EscapeDataString([string]$key) + '=' + [System.Uri]::EscapeDataString([string]$val)))
                }
            }
        }
        if ($pairs.Count -gt 0) {
            $sep = if ($resolvedUrl.Contains('?')) { '&' } else { '?' }
            $resolvedUrl = "$resolvedUrl$sep$($pairs -join '&')"
        }
    }

    $reqHeaders = @{}
    if ($null -ne $Headers) {
        foreach ($k in $Headers.Keys) {
            $reqHeaders[$k] = [string]$Headers[$k]
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($AccessToken) -and -not $reqHeaders.ContainsKey('Authorization')) {
        $reqHeaders['Authorization'] = "Bearer $AccessToken"
    }

    $request = @{
        Method          = $Method.ToUpperInvariant()
        Uri             = $resolvedUrl
        UseBasicParsing = $true
        TimeoutSec      = $TimeoutSeconds
    }

    if ($null -ne $Body) {
        $contentType = if ($reqHeaders.ContainsKey('Content-Type')) { $reqHeaders['Content-Type'] } else { 'application/json' }
        $reqHeaders['Content-Type'] = $contentType
        $request['ContentType'] = $contentType
        if ($Body -is [string]) {
            $request['Body'] = $Body
        } else {
            $request['Body'] = ($Body | ConvertTo-Json -Depth 10 -Compress)
        }
    }

    if ($reqHeaders.Count -gt 0) {
        $request['Headers'] = $reqHeaders
    }

    $statusCode = 0
    $content = $null
    $respHeaders = @{}

    try {
        $response = Invoke-WebRequest @request -ErrorAction Stop
        $statusCode = [int]$response.StatusCode
        if ($null -ne $response.Content) {
            $content = if ($response.Content -is [byte[]]) {
                [System.Text.Encoding]::UTF8.GetString($response.Content)
            } else {
                [string]$response.Content
            }
        }
        if ($null -ne $response.Headers) {
            foreach ($k in $response.Headers.Keys) {
                $respHeaders[$k] = $response.Headers[$k]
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
            if ($null -ne $webResp.Headers) {
                foreach ($k in $webResp.Headers.AllKeys) {
                    $respHeaders[$k] = $webResp.Headers[$k]
                }
            }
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
            if ($resp.PSObject.Properties['Headers'] -and $null -ne $resp.Headers) {
                foreach ($h in $resp.Headers) {
                    $respHeaders[$h.Key] = ($h.Value -join ', ')
                }
            }
        } else {
            throw
        }
    }

    $parsed = $null
    if (-not [string]::IsNullOrWhiteSpace($content)) {
        try {
            $parsed = $content | ConvertFrom-Json
        } catch {
            $parsed = $content
        }
    }

    return [PSCustomObject]@{
        StatusCode = $statusCode
        Body       = $parsed
        Json       = $parsed
        RawBody    = $content
        RawContent = $content
        Headers    = $respHeaders
        Url        = $resolvedUrl
        Method     = $Method.ToUpperInvariant()
    }
}

# ------------------------------------------------------------------------------
# 3. User Session Manager & Per-Run Isolation
# ------------------------------------------------------------------------------

$script:DemoCredentials = @{
    'USER'              = @{ Email = 'demo.user@smartaid.local';       Password = 'SmartAidDemo2026!' }
    'VOLUNTEER'         = @{ Email = 'demo.volunteer@smartaid.local';  Password = 'SmartAidDemo2026!' }
    'EMS'               = @{ Email = 'demo.ems@smartaid.local';        Password = 'SmartAidDemo2026!' }
    'HOSPITAL'          = @{ Email = 'demo.hospital@smartaid.local';   Password = 'SmartAidDemo2026!' }
    'ADMIN'             = @{ Email = 'demo.admin@smartaid.local';      Password = 'SmartAidDemo2026!' }
    'PHARMACIST'        = @{ Email = 'demo.pharmacist@smartaid.local'; Password = 'SmartAidDemo2026!' }
    'LAB_STAFF'         = @{ Email = 'demo.lab@smartaid.local';        Password = 'SmartAidDemo2026!' }
    'BLOOD_BANK_STAFF'  = @{ Email = 'demo.bloodbank@smartaid.local';  Password = 'SmartAidDemo2026!' }
    'DOCTOR'            = @{ Email = 'demo.doctor@smartaid.local';     Password = 'SmartAidDemo2026!' }
}

function Update-UserSessionCache {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Role,
        [Parameter(Mandatory=$false)][string]$BaseUrl = 'http://127.0.0.1:8080',
        [Parameter(Mandatory=$false)]$Session = $null,
        [Parameter(Mandatory=$false)][string]$AccessToken = '',
        [Parameter(Mandatory=$false)][string]$RefreshToken = '',
        [Parameter(Mandatory=$false)]$User = $null
    )

    $normalizedRole = $Role.ToUpperInvariant().Trim()
    $normalizedBase = $BaseUrl.TrimEnd('/')
    $cacheKey = "$normalizedBase`::$normalizedRole"

    if ($null -ne $Session) {
        $global:UserSessionCache[$cacheKey] = $Session
        return $Session
    }

    $existing = if ($global:UserSessionCache.ContainsKey($cacheKey)) { $global:UserSessionCache[$cacheKey] } else { $null }
    $email = if ($null -ne $User -and $User.PSObject.Properties['email']) {
        $User.email
    } elseif ($null -ne $existing) {
        $existing.Email
    } elseif ($script:DemoCredentials.ContainsKey($normalizedRole)) {
        $script:DemoCredentials[$normalizedRole].Email
    } else {
        ''
    }

    $updated = [PSCustomObject]@{
        Role         = $normalizedRole
        Email        = $email
        AccessToken  = if (-not [string]::IsNullOrWhiteSpace($AccessToken)) { $AccessToken } elseif ($null -ne $existing) { $existing.AccessToken } else { '' }
        RefreshToken = if (-not [string]::IsNullOrWhiteSpace($RefreshToken)) { $RefreshToken } elseif ($null -ne $existing) { $existing.RefreshToken } else { '' }
        User         = if ($null -ne $User) { $User } elseif ($null -ne $existing) { $existing.User } else { $null }
        UserId       = if ($null -ne $User -and $User.PSObject.Properties['id']) { $User.id } elseif ($null -ne $existing -and $existing.PSObject.Properties['UserId']) { $existing.UserId } else { $null }
    }

    $global:UserSessionCache[$cacheKey] = $updated
    return $updated
}

function Get-UserSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Role,
        [Parameter(Mandatory=$false)][string]$BaseUrl = 'http://127.0.0.1:8080',
        [Parameter(Mandatory=$false)][switch]$ForceRefresh
    )

    $normalizedRole = $Role.ToUpperInvariant().Trim()
    if (-not $script:DemoCredentials.ContainsKey($normalizedRole)) {
        throw "Unsupported role '$Role'. Supported roles: $($script:DemoCredentials.Keys -join ', ')."
    }

    $normalizedBase = $BaseUrl.TrimEnd('/')
    $cacheKey = "$normalizedBase`::$normalizedRole"
    if (-not $ForceRefresh -and $global:UserSessionCache.ContainsKey($cacheKey)) {
        return $global:UserSessionCache[$cacheKey]
    }

    $cred = $script:DemoCredentials[$normalizedRole]
    $loginResult = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/login' `
        -Body @{ email = $cred.Email; password = $cred.Password } `
        -BaseUrl $normalizedBase

    Assert-StatusCode -Actual $loginResult.StatusCode -Expected 200 -Context "Login for role $normalizedRole"
    Assert-That (-not [string]::IsNullOrWhiteSpace([string]$loginResult.Body.accessToken)) "Access token must be returned for role $normalizedRole."

    $session = [PSCustomObject]@{
        Role         = $normalizedRole
        Email        = $cred.Email
        AccessToken  = $loginResult.Body.accessToken
        RefreshToken = $loginResult.Body.refreshToken
        User         = $loginResult.Body.user
        UserId       = if ($null -ne $loginResult.Body.user) { $loginResult.Body.user.id } else { $null }
    }

    $global:UserSessionCache[$cacheKey] = $session
    return $session
}

function New-IsolatedUserSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl,
        [Parameter(Mandatory=$false)]
        [ValidateSet('CITIZEN', 'VOLUNTEER', 'HOSPITAL')]
        [string]$AccountType = 'CITIZEN',
        [Parameter(Mandatory=$false)][string]$Tag = 'user',
        [Parameter(Mandatory=$false)][string]$DisplayName = '',
        [Parameter(Mandatory=$false)][string]$OrganizationName = '',
        [Parameter(Mandatory=$false)][string]$RegistrationNumber = ''
    )

    if ($null -eq $global:E2ETracker -or [string]::IsNullOrWhiteSpace($global:E2ERunId)) {
        [void](Initialize-E2ERunContext)
    }

    $global:E2EUserCounter++
    $safeTag = ($Tag.ToLowerInvariant() -replace '[^a-z0-9_-]', '')
    if ([string]::IsNullOrWhiteSpace($safeTag)) { $safeTag = 'user' }

    $email = "e2e.$safeTag.$($global:E2ERunId).$($global:E2EUserCounter)@smartaid.local"
    $password = 'SmartAidE2E2026!'
    $resolvedName = if ([string]::IsNullOrWhiteSpace($DisplayName)) {
        "E2E $AccountType $safeTag $($global:E2EUserCounter)"
    } else {
        $DisplayName
    }

    $payload = @{
        email       = $email
        displayName = $resolvedName
        password    = $password
        accountType = $AccountType
    }

    if ($AccountType -eq 'HOSPITAL') {
        $payload['organizationName'] = if ([string]::IsNullOrWhiteSpace($OrganizationName)) {
            "E2E Hospital $safeTag $($global:E2ERunId)-$($global:E2EUserCounter)"
        } else {
            $OrganizationName
        }
        if (-not [string]::IsNullOrWhiteSpace($RegistrationNumber)) {
            $payload['registrationNumber'] = $RegistrationNumber
        } else {
            $payload['registrationNumber'] = "E2E-REG-$($global:E2ERunId)-$($global:E2EUserCounter)"
        }
    }

    $normalizedBase = $BaseUrl.TrimEnd('/')
    $reg = Invoke-SmartAidApi -Method 'POST' -Url '/api/auth/register' -Body $payload -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $reg.StatusCode -Expected 201 -Context "Register isolated $AccountType ($email)"
    Assert-That (-not [string]::IsNullOrWhiteSpace([string]$reg.Body.accessToken)) "Isolated registration must return accessToken for $email."

    $global:E2ETracker.RegisteredEmails.Add($email)

    return [PSCustomObject]@{
        Email        = $email
        Password     = $password
        AccountType  = $AccountType
        AccessToken  = $reg.Body.accessToken
        RefreshToken = $reg.Body.refreshToken
        UserId       = $reg.Body.user.id
        User         = $reg.Body.user
        Roles        = @($reg.Body.user.roles)
        TokenType    = $reg.Body.tokenType
        ExpiresIn    = $reg.Body.expiresInSeconds
    }
}

function New-VerifiedVolunteerSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl,
        [Parameter(Mandatory=$false)][double]$Latitude = 30.0450,
        [Parameter(Mandatory=$false)][double]$Longitude = 31.2360,
        [Parameter(Mandatory=$false)][string]$Tag = 'vol'
    )

    $normalizedBase = $BaseUrl.TrimEnd('/')
    $vol = New-IsolatedUserSession -BaseUrl $normalizedBase -AccountType 'VOLUNTEER' -Tag $Tag

    # 1. Ensure onboarding profile exists
    $onboard = Invoke-SmartAidApi -Method 'POST' -Url '/api/volunteers/me/onboarding' -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $onboard.StatusCode -Expected 200 -Context 'Volunteer onboarding'

    # 2. Pass CPR_AED training quiz ([1,0,2]) to earn valid certification
    $coursesRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/training/courses' -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $coursesRes.StatusCode -Expected 200 -Context 'Training courses list'
    $cprCourse = @($coursesRes.Body) | Where-Object { $_.title -match 'CPR' } | Select-Object -First 1
    Assert-That ($null -ne $cprCourse) 'CPR_AED training course must exist in /api/training/courses.'

    $quizRes = Invoke-SmartAidApi -Method 'POST' -Url "/api/training/courses/$($cprCourse.id)/quiz" `
        -Body @{ answers = @(1, 0, 2) } -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $quizRes.StatusCode -Expected 200 -Context 'CPR_AED quiz submission'
    Assert-That ([bool]$quizRes.Body.passed) 'CPR_AED quiz must pass with [1,0,2].'

    # 3. Publish live GPS location and availability
    $locRes = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/location' `
        -Body @{ latitude = $Latitude; longitude = $Longitude } -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $locRes.StatusCode -Expected 200 -Context 'Volunteer location update'

    $availRes = Invoke-SmartAidApi -Method 'PUT' -Url '/api/volunteers/me/availability' `
        -Body @{ available = $true } -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $availRes.StatusCode -Expected 200 -Context 'Volunteer availability update'

    # 4. Admin verifies volunteer profile
    $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $normalizedBase
    $verifyRes = Invoke-SmartAidApi -Method 'POST' -Url "/api/admin/volunteers/$($vol.UserId)/verify" `
        -AccessToken $admin.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $verifyRes.StatusCode -Expected 200 -Context 'Admin verify volunteer'

    # 5. Confirm dispatch eligibility
    $profileRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/me' -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
    Assert-StatusCode -Actual $profileRes.StatusCode -Expected 200 -Context 'Volunteer profile verification'
    Assert-That ([bool]$profileRes.Body.verified) 'Verified volunteer profile must have verified=true.'
    Assert-That ([bool]$profileRes.Body.available) 'Verified volunteer profile must have available=true.'
    Assert-That ([bool]$profileRes.Body.dispatchEligible) 'Verified volunteer profile must have dispatchEligible=true.'

    $volSession = [PSCustomObject]@{
        Email        = $vol.Email
        Password     = $vol.Password
        AccountType  = $vol.AccountType
        AccessToken  = $vol.AccessToken
        RefreshToken = $vol.RefreshToken
        UserId       = $vol.UserId
        User         = $vol.User
        Roles        = $vol.Roles
        Profile      = $profileRes.Body
    }

    $global:E2ETracker.VolunteerSessions.Add($volSession)
    return $volSession
}

# ------------------------------------------------------------------------------
# 4. Trackable State & Deterministic Cleanup
# ------------------------------------------------------------------------------

function Invoke-TrackableIncident {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl,
        [Parameter(Mandatory=$true)][string]$AccessToken,
        [Parameter(Mandatory=$false)][string]$EmergencyType = 'MEDICAL',
        [Parameter(Mandatory=$false)][double]$Latitude = 30.0444,
        [Parameter(Mandatory=$false)][double]$Longitude = 31.2357,
        [Parameter(Mandatory=$true)][string]$TestId,
        [Parameter(Mandatory=$false)][hashtable]$Triage = $null,
        [Parameter(Mandatory=$false)][string]$IdempotencyKey = ''
    )

    if ($null -eq $global:E2ETracker -or [string]::IsNullOrWhiteSpace($global:E2ERunId)) {
        [void](Initialize-E2ERunContext)
    }

    $normalizedBase = $BaseUrl.TrimEnd('/')
    $taggedNotes = "E2E_AUTOMATED_$($global:E2ERunId)_$TestId"
    $resolvedTriage = if ($null -ne $Triage) {
        $Triage
    } else {
        @{
            conscious       = $true
            breathing       = $true
            severeBleeding  = $false
            chestPain       = $false
            fallOccurred    = $false
            trafficAccident = $false
        }
    }

    $payload = @{
        emergencyType = $EmergencyType
        location      = @{ latitude = $Latitude; longitude = $Longitude }
        notes         = $taggedNotes
        triage        = $resolvedTriage
    }

    $headers = @{}
    if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
        $headers['Idempotency-Key'] = $IdempotencyKey
    } else {
        $safeId = ($TestId -replace '[^A-Za-z0-9._-]', '-')
        $suffix = [Guid]::NewGuid().ToString('N').Substring(0, 6)
        $autoKey = "e2e-$($global:E2ERunId)-$safeId-$suffix"
        if ($autoKey.Length -gt 128) { $autoKey = $autoKey.Substring(0, 128) }
        $headers['Idempotency-Key'] = $autoKey
    }

    $res = Invoke-SmartAidApi -Method 'POST' -Url '/api/incidents' -Body $payload `
        -AccessToken $AccessToken -BaseUrl $normalizedBase -Headers $headers
    Assert-StatusCode -Actual $res.StatusCode -Expected 201 -Context "Create trackable incident ($TestId)"
    Assert-That (-not [string]::IsNullOrWhiteSpace([string]$res.Body.id)) "Trackable incident ($TestId) must return an id."

    $global:E2ETracker.Incidents.Add([PSCustomObject]@{
        Id            = $res.Body.id
        ReporterToken = $AccessToken
        TestId        = $TestId
        Notes         = $taggedNotes
    })

    return $res.Body
}

function Register-TrackedMission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$MissionId,
        [Parameter(Mandatory=$true)][string]$VolunteerToken,
        [Parameter(Mandatory=$false)][string]$IncidentId = ''
    )

    if ($null -eq $global:E2ETracker) { [void](Initialize-E2ERunContext) }

    $already = @($global:E2ETracker.Missions | Where-Object { $_.MissionId -eq $MissionId })
    if ($already.Count -eq 0) {
        $global:E2ETracker.Missions.Add([PSCustomObject]@{
            MissionId      = $MissionId
            VolunteerToken = $VolunteerToken
            IncidentId     = $IncidentId
        })
    }
}

function Register-HospitalCongestionBaseline {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$HospitalId,
        [Parameter(Mandatory=$false)][Nullable[int]]$OriginalCongestion = $null,
        [Parameter(Mandatory=$false)][string]$BaseUrl = $global:E2EBaseUrl
    )

    if ($null -eq $global:E2ETracker) { [void](Initialize-E2ERunContext) }

    $existing = @($global:E2ETracker.HospitalCongestions | Where-Object { $_.HospitalId -eq $HospitalId })
    if ($existing.Count -gt 0) {
        return
    }

    $baseline = $OriginalCongestion
    if ($null -eq $baseline -and -not [string]::IsNullOrWhiteSpace($BaseUrl)) {
        try {
            $user = Get-UserSession -Role 'USER' -BaseUrl $BaseUrl
            $hospitalsRes = Invoke-SmartAidApi -Method 'GET' -Url '/api/hospitals' -AccessToken $user.AccessToken -BaseUrl $BaseUrl
            if ($hospitalsRes.StatusCode -eq 200) {
                $match = @($hospitalsRes.Body) | Where-Object { $_.id -eq $HospitalId } | Select-Object -First 1
                if ($null -ne $match -and $match.PSObject.Properties['estimatedCongestion'] -and $null -ne $match.estimatedCongestion) {
                    $baseline = [int]$match.estimatedCongestion
                }
            }
        } catch {
            Write-Warning "Unable to inspect baseline congestion for hospital ${HospitalId}: $($_.Exception.Message)"
        }
    }

    if ($null -ne $baseline) {
        $global:E2ETracker.HospitalCongestions.Add([PSCustomObject]@{
            HospitalId         = $HospitalId
            OriginalCongestion = [int]$baseline
        })
    }
}

function Register-DisasterActivation {
    [CmdletBinding()]
    param()
    if ($null -eq $global:E2ETracker) { [void](Initialize-E2ERunContext) }
    $global:E2ETracker.DisasterActivated = $true
}

function Invoke-E2EStateCleanup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$BaseUrl
    )

    if ($null -eq $global:E2ETracker) {
        return
    }

    $normalizedBase = $BaseUrl.TrimEnd('/')
    $ems = $null
    $admin = $null

    try { $ems = Get-UserSession -Role 'EMS' -BaseUrl $normalizedBase } catch {}
    try { $admin = Get-UserSession -Role 'ADMIN' -BaseUrl $normalizedBase } catch {}

    # 1. Cancel explicitly tracked missions
    foreach ($m in @($global:E2ETracker.Missions)) {
        try {
            [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($m.MissionId)" `
                -Body @{ status = 'CANCELLED' } -AccessToken $m.VolunteerToken -BaseUrl $normalizedBase)
        } catch {
            Write-Warning "Cleanup could not cancel mission $($m.MissionId): $($_.Exception.Message)"
        }
    }

    # 2. Sweep active missions on tracked isolated volunteers + demo.volunteer (only if tagged E2E_AUTOMATED_)
    foreach ($vol in @($global:E2ETracker.VolunteerSessions)) {
        try {
            $active = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $vol.AccessToken -BaseUrl $normalizedBase
            if ($active.StatusCode -eq 200 -and $null -ne $active.Body.id) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($active.Body.id)" `
                    -Body @{ status = 'CANCELLED' } -AccessToken $vol.AccessToken -BaseUrl $normalizedBase)
            }
        } catch {}
    }

    try {
        $demoVol = Get-UserSession -Role 'VOLUNTEER' -BaseUrl $normalizedBase
        $demoActive = Invoke-SmartAidApi -Method 'GET' -Url '/api/volunteers/missions/active' -AccessToken $demoVol.AccessToken -BaseUrl $normalizedBase
        if ($demoActive.StatusCode -eq 200 -and $null -ne $demoActive.Body.id -and $null -ne $ems) {
            $incDetail = Invoke-SmartAidApi -Method 'GET' -Url "/api/ems/incidents/$($demoActive.Body.incident.id)" -AccessToken $ems.AccessToken -BaseUrl $normalizedBase
            $notes = if ($incDetail.StatusCode -eq 200) { [string]$incDetail.Body.notes } else { '' }
            if ($notes -match '^E2E_AUTOMATED_') {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/volunteers/missions/$($demoActive.Body.id)" `
                    -Body @{ status = 'CANCELLED' } -AccessToken $demoVol.AccessToken -BaseUrl $normalizedBase)
            }
        }
    } catch {}

    # 3. Cancel or resolve tracked incidents
    foreach ($inc in @($global:E2ETracker.Incidents)) {
        try {
            $coordToken = if ($null -ne $ems) { $ems.AccessToken } elseif ($null -ne $admin) { $admin.AccessToken } else { $inc.ReporterToken }
            $detail = if ($null -ne $ems) {
                Invoke-SmartAidApi -Method 'GET' -Url "/api/ems/incidents/$($inc.Id)" -AccessToken $ems.AccessToken -BaseUrl $normalizedBase
            } else {
                Invoke-SmartAidApi -Method 'GET' -Url "/api/incidents/$($inc.Id)" -AccessToken $inc.ReporterToken -BaseUrl $normalizedBase
            }

            if ($detail.StatusCode -ne 200) { continue }
            $currentStatus = [string]$detail.Body.incident.status
            if ($currentStatus -in @('RESOLVED', 'CANCELLED')) { continue }

            $targetStatus = if ($currentStatus -eq 'AT_HOSPITAL') { 'RESOLVED' } else { 'CANCELLED' }
            $res = Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.Id)/status" `
                -Body @{ status = $targetStatus; reason = 'Automated E2E cleanup' } `
                -AccessToken $coordToken -BaseUrl $normalizedBase

            if ($res.StatusCode -ne 200 -and $coordToken -ne $inc.ReporterToken) {
                [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/incidents/$($inc.Id)/status" `
                    -Body @{ status = 'CANCELLED'; reason = 'Automated E2E cleanup' } `
                    -AccessToken $inc.ReporterToken -BaseUrl $normalizedBase)
            }
        } catch {
            Write-Warning "Cleanup could not close incident $($inc.Id): $($_.Exception.Message)"
        }
    }

    # 4. Restore modified hospital congestion baselines
    if ($global:E2ETracker.HospitalCongestions.Count -gt 0) {
        $hospToken = $null
        try { $hospToken = (Get-UserSession -Role 'HOSPITAL' -BaseUrl $normalizedBase).AccessToken } catch {}
        if ([string]::IsNullOrWhiteSpace($hospToken) -and $null -ne $ems) { $hospToken = $ems.AccessToken }
        if ([string]::IsNullOrWhiteSpace($hospToken) -and $null -ne $admin) { $hospToken = $admin.AccessToken }

        if (-not [string]::IsNullOrWhiteSpace($hospToken)) {
            foreach ($baseline in @($global:E2ETracker.HospitalCongestions)) {
                try {
                    [void](Invoke-SmartAidApi -Method 'PATCH' -Url "/api/hospitals/$($baseline.HospitalId)/capacity" `
                        -Body @{ estimatedCongestion = [int]$baseline.OriginalCongestion; sourceNote = 'E2E cleanup baseline restore' } `
                        -AccessToken $hospToken -BaseUrl $normalizedBase)
                } catch {
                    Write-Warning "Cleanup could not restore hospital $($baseline.HospitalId) congestion: $($_.Exception.Message)"
                }
            }
        }
    }

    # 5. Deactivate disaster mode if activated during run
    if ($global:E2ETracker.DisasterActivated) {
        $coordToken = if ($null -ne $ems) { $ems.AccessToken } elseif ($null -ne $admin) { $admin.AccessToken } else { $null }
        if (-not [string]::IsNullOrWhiteSpace($coordToken)) {
            try {
                $dStatus = Invoke-SmartAidApi -Method 'GET' -Url '/api/disaster/status' -AccessToken $coordToken -BaseUrl $normalizedBase
                if ($dStatus.StatusCode -eq 200 -and $dStatus.Body.active -eq $true) {
                    [void](Invoke-SmartAidApi -Method 'POST' -Url '/api/disaster/deactivate' -AccessToken $coordToken -BaseUrl $normalizedBase)
                }
            } catch {
                Write-Warning "Cleanup could not deactivate disaster mode: $($_.Exception.Message)"
            }
        }
    }

    $global:E2ETracker.Incidents.Clear()
    $global:E2ETracker.Missions.Clear()
    $global:E2ETracker.HospitalCongestions.Clear()
    $global:E2ETracker.VolunteerSessions.Clear()
    $global:E2ETracker.DisasterActivated = $false
}

# ------------------------------------------------------------------------------
# 5. STOMP WebSocket Client
# ------------------------------------------------------------------------------

function Send-StompFrame {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][System.Net.WebSockets.ClientWebSocket]$Client,
        [Parameter(Mandatory=$true)][string]$Frame
    )
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Frame)
    $segment = [System.ArraySegment[byte]]::new($bytes)
    [void]$Client.SendAsync($segment, [System.Net.WebSockets.WebSocketMessageType]::Text, $true,
        [System.Threading.CancellationToken]::None).GetAwaiter().GetResult()
}

function Receive-StompFrame {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][System.Net.WebSockets.ClientWebSocket]$Client,
        [Parameter(Mandatory=$false)][int]$TimeoutSeconds = 10
    )
    $buffer = New-Object byte[] 16384
    $segment = [System.ArraySegment[byte]]::new($buffer)
    $cts = [System.Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($TimeoutSeconds))
    $ms = [System.IO.MemoryStream]::new()
    try {
        do {
            $result = $Client.ReceiveAsync($segment, $cts.Token).GetAwaiter().GetResult()
            if ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) {
                throw "WebSocket closed by server (status=$($result.CloseStatus), desc=$($result.CloseStatusDescription))."
            }
            Assert-That ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Text) 'WebSocket response must be text.'
            if ($result.Count -gt 0) {
                $ms.Write($buffer, 0, $result.Count)
            }
        } until ($result.EndOfMessage)

        return [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
    } finally {
        $ms.Dispose()
        $cts.Dispose()
    }
}

function Open-IncidentSocket {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$AccessToken,
        [Parameter(Mandatory=$true)][string]$IncidentId,
        [Parameter(Mandatory=$false)][string]$BaseUrl = 'http://127.0.0.1:8080',
        [Parameter(Mandatory=$false)][int]$TimeoutSeconds = 10
    )

    $uri = [System.Uri]::new($BaseUrl)
    $wsScheme = if ($uri.Scheme -eq 'https') { 'wss' } else { 'ws' }
    $wsUrl = "${wsScheme}://$($uri.Host):$($uri.Port)/ws"

    $client = [System.Net.WebSockets.ClientWebSocket]::new()
    $client.Options.KeepAliveInterval = [TimeSpan]::FromSeconds(15)
    try {
        $cts = [System.Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($TimeoutSeconds))
        try {
            [void]$client.ConnectAsync([Uri]$wsUrl, $cts.Token).GetAwaiter().GetResult()
        } finally {
            $cts.Dispose()
        }

        Send-StompFrame -Client $client -Frame "CONNECT`naccept-version:1.2`nhost:$($uri.Host)`nAuthorization:Bearer $AccessToken`n`n$([char]0)"
        $connected = Receive-StompFrame -Client $client -TimeoutSeconds $TimeoutSeconds
        Assert-That ($connected -match '^CONNECTED') 'STOMP connection must be acknowledged.'

        $subId = "sub-" + [Guid]::NewGuid().ToString('N').Substring(0, 8)
        Send-StompFrame -Client $client -Frame "SUBSCRIBE`nid:$subId`ndestination:/topic/incidents/$IncidentId`nack:auto`n`n$([char]0)"
        Start-Sleep -Milliseconds 500

        return $client
    } catch {
        Close-IncidentSocket -Client $client
        throw
    }
}

function Close-IncidentSocket {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)][System.Net.WebSockets.ClientWebSocket]$Client
    )

    if ($null -eq $Client) {
        return
    }

    try {
        if ($Client.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
            $cts = [System.Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds(2))
            try {
                [void]$Client.CloseOutputAsync([System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure, 'E2E complete', $cts.Token).GetAwaiter().GetResult()
            } finally {
                $cts.Dispose()
            }
        }
    } catch {
        # Best-effort graceful close before dispose
    } finally {
        try { $Client.Dispose() } catch {}
    }
}

# ------------------------------------------------------------------------------
# 6. Test Registration, Strict Dry-Run Validation & Execution
# ------------------------------------------------------------------------------

function Register-TestCase {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Tier,
        [Parameter(Mandatory=$true)][string]$FeatureId,
        [Parameter(Mandatory=$true)][string]$TestId,
        [Parameter(Mandatory=$true)][string]$TestName,
        [Parameter(Mandatory=$false)][string]$Description = '',
        [Parameter(Mandatory=$true)][scriptblock]$Action
    )

    $normalizedTier = if ($Tier -match '^[1-4]$') { "Tier $Tier" } else { $Tier.Trim() }

    $testCase = [PSCustomObject]@{
        Tier        = $normalizedTier
        FeatureId   = $FeatureId
        TestId      = $TestId
        TestName    = $TestName
        Description = $Description
        Action      = $Action
    }
    $global:AllTestDefinitions.Add($testCase)
}

function Add-TestResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Tier,
        [Parameter(Mandatory=$true)][string]$FeatureId,
        [Parameter(Mandatory=$true)][string]$TestName,
        [Parameter(Mandatory=$true)][string]$Status,
        [Parameter(Mandatory=$false)][string]$Message = '',
        [Parameter(Mandatory=$false)][double]$DurationMs = 0.0,
        [Parameter(Mandatory=$false)][string]$TestId = $null
    )

    $result = [PSCustomObject]@{
        Tier       = $Tier
        FeatureId  = $FeatureId
        TestId     = $TestId
        TestName   = $TestName
        Status     = $Status
        Message    = $Message
        DurationMs = [Math]::Round($durationMs, 2)
        Timestamp  = [DateTime]::UtcNow.ToString("o")
    }
    $global:TestResults.Add($result)
    return $result
}

function Export-TestResultsJson {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)][string]$OutputPath = 'target/e2e-results.json',
        [Parameter(Mandatory=$false)][string]$BaseUrl = $global:E2EBaseUrl
    )

    $fullPath = if ([System.IO.Path]::IsPathRooted($OutputPath)) {
        $outputPath
    } else {
        Join-Path (Get-Location) $OutputPath
    }

    $parentDir = Split-Path -Parent $fullPath
    if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -LiteralPath $parentDir)) {
        [void](New-Item -ItemType Directory -Path $parentDir -Force)
    }

    $passCount = @($global:TestResults | Where-Object { $_.Status -eq 'PASS' }).Count
    $failCount = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count
    $skipCount = @($global:TestResults | Where-Object { $_.Status -eq 'SKIPPED' }).Count
    $totalCount = $global:TestResults.Count
    $totalDuration = ($global:TestResults | Measure-Object -Property DurationMs -Sum).Sum
    if ($null -eq $totalDuration) { $totalDuration = 0.0 }

    $tierSummary = [ordered]@{}
    foreach ($t in @('Tier 1', 'Tier 2', 'Tier 3', 'Tier 4')) {
        $tierItems = @($global:TestResults | Where-Object { $_.Tier -eq $t })
        $tierSummary[$t] = [PSCustomObject]@{
            Total  = $tierItems.Count
            Passed = @($tierItems | Where-Object { $_.Status -eq 'PASS' }).Count
            Failed = @($tierItems | Where-Object { $_.Status -eq 'FAIL' }).Count
        }
    }

    $report = [PSCustomObject]@{
        TestSuite       = 'Smart Aid 4-Tier E2E Automated Test Suite'
        RunId           = $global:E2ERunId
        BaseUrl         = $BaseUrl
        DryRunActive     = [bool]$global:DryRunActive
        SkipModuleBuilds = [bool]$global:SkipModuleBuilds
        ExecutionMode   = if ($global:DryRunActive) { 'DRY_RUN_VALIDATION' } else { 'LIVE_EXECUTION' }
        GeneratedAt     = [DateTime]::UtcNow.ToString("o")
        TotalTests      = $totalCount
        PassedTests     = $passCount
        FailedTests     = $failCount
        SkippedTests    = $skipCount
        TotalDurationMs = [Math]::Round($totalDuration, 2)
        Status          = if ($failCount -eq 0 -and $totalCount -gt 0) { 'SUCCESS' } else { 'FAILED' }
        Summary         = [PSCustomObject]$tierSummary
        Results         = @($global:TestResults)
    }

    $json = $report | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($fullPath, $json, [System.Text.UTF8Encoding]::new($false))
    Write-Host "[REPORT] Exported test execution report to: $fullPath" -ForegroundColor Green
    return $fullPath
}

function Print-TestSummary {
    [CmdletBinding()]
    param()

    Write-Host ""
    Write-Host "==========================================================================" -ForegroundColor Cyan
    if ($global:DryRunActive) {
        Write-Host "         SMART AID E2E DRY-RUN VALIDATION SUMMARY (NO LIVE CALLS)         " -ForegroundColor Cyan
    } else {
        Write-Host "               SMART AID E2E AUTOMATED TEST SUITE SUMMARY                 " -ForegroundColor Cyan
    }
    Write-Host "==========================================================================" -ForegroundColor Cyan

    $tiers = @('Tier 1', 'Tier 2', 'Tier 3', 'Tier 4')
    foreach ($t in $tiers) {
        $tierTests = @($global:TestResults | Where-Object { $_.Tier -eq $t })
        $tPass = @($tierTests | Where-Object { $_.Status -eq 'PASS' }).Count
        $tFail = @($tierTests | Where-Object { $_.Status -eq 'FAIL' }).Count
        $tTotal = $tierTests.Count

        $statusColor = if ($tFail -gt 0) { 'Red' } elseif ($tTotal -gt 0) { 'Green' } else { 'Yellow' }
        Write-Host ("  {0,-10} : Total={1,3} | Passed={2,3} | Failed={3,3}" -f $t, $tTotal, $tPass, $tFail) -ForegroundColor $statusColor
    }

    $total = $global:TestResults.Count
    $passed = @($global:TestResults | Where-Object { $_.Status -eq 'PASS' }).Count
    $failed = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count

    Write-Host "--------------------------------------------------------------------------" -ForegroundColor DarkGray
    $overallColor = if ($failed -eq 0 -and $total -gt 0) { 'Green' } else { 'Red' }
    Write-Host ("  GRAND TOTAL: Total={0,3} | Passed={1,3} | Failed={2,3}" -f $total, $passed, $failed) -ForegroundColor $overallColor
    Write-Host "==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Execute-RegisteredTests {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$false)][string]$TierFilter = 'All',
        [Parameter(Mandatory=$false)][switch]$DryRun,
        [Parameter(Mandatory=$false)][string]$BaseUrl = 'http://127.0.0.1:8080',
        [Parameter(Mandatory=$false)][switch]$FailFast,
        [Parameter(Mandatory=$false)][string[]]$SyntaxCheckPaths = @()
    )

    $global:DryRunActive = [bool]$DryRun
    $global:E2EBaseUrl = $BaseUrl.TrimEnd('/')

    $selectedTests = @($global:AllTestDefinitions | Where-Object {
        if ($TierFilter -eq 'All') {
            $true
        } elseif ($_.Tier -eq $TierFilter) {
            $true
        } else {
            $_.Tier -match ("^Tier\s+" + [regex]::Escape($TierFilter) + "$")
        }
    })

    Write-Host "[EXECUTION] Selected $($selectedTests.Count) tests (TierFilter: '$TierFilter', DryRun: $DryRun, FailFast: $FailFast)..." -ForegroundColor Cyan

    if ($DryRun) {
        $pathsToValidate = if ($SyntaxCheckPaths.Count -gt 0) {
            $SyntaxCheckPaths
        } else {
            @(Get-ChildItem -Path $PSScriptRoot -Filter '*.ps1' -File | ForEach-Object { $_.FullName })
        }
        if ($pathsToValidate.Count -gt 0) {
            $astResults = Test-PowerShellSyntax -Paths $pathsToValidate
            Write-Host "[DRY-RUN] AST syntax validated cleanly across $(@($astResults).Count) PowerShell script(s)." -ForegroundColor Green
        }
    }

    $seenIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $featurePattern = '^F(0[1-9]|1[0-4])(\s*[-*xX]\s*F(0[1-9]|1[0-4]))?$'

    foreach ($test in $selectedTests) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        if ($DryRun) {
            $errors = [System.Collections.Generic.List[string]]::new()
            if ([string]::IsNullOrWhiteSpace($test.TestId)) {
                $errors.Add('Missing TestId')
            } elseif (-not $seenIds.Add($test.TestId)) {
                $errors.Add("Duplicate TestId '$($test.TestId)'")
            }

            if ([string]::IsNullOrWhiteSpace($test.FeatureId) -or ($test.FeatureId.Trim() -notmatch $featurePattern)) {
                $errors.Add("Invalid FeatureId '$($test.FeatureId)' (expected F01-F14 or pairwise Fxx*Fyy / Fxx-Fyy)")
            }

            if ([string]::IsNullOrWhiteSpace($test.TestName)) {
                $errors.Add('Missing TestName')
            }

            if ([string]::IsNullOrWhiteSpace($test.Description)) {
                $errors.Add('Missing Description')
            }

            if ($null -eq $test.Action -or -not ($test.Action -is [scriptblock]) -or [string]::IsNullOrWhiteSpace($test.Action.ToString())) {
                $errors.Add('Missing or empty Action scriptblock')
            }

            $sw.Stop()
            if ($errors.Count -gt 0) {
                $msg = "Dry-run contract validation failed: $($errors -join '; ')"
                [void](Add-TestResult -Tier $test.Tier -FeatureId $test.FeatureId -TestId $test.TestId -TestName $test.TestName -Status 'FAIL' -Message $msg -DurationMs $sw.Elapsed.TotalMilliseconds)
                Write-Host "  [FAIL] [$($test.TestId)] $($test.TestName): $msg" -ForegroundColor Red
                if ($FailFast) {
                    Write-Host "[FAIL-FAST] Stopping dry-run validation after failure in [$($test.TestId)]." -ForegroundColor Yellow
                    break
                }
            } else {
                [void](Add-TestResult -Tier $test.Tier -FeatureId $test.FeatureId -TestId $test.TestId -TestName $test.TestName -Status 'PASS' -Message 'AST & metadata validated (Dry Run; live API not executed)' -DurationMs $sw.Elapsed.TotalMilliseconds)
            }
        } else {
            try {
                & $test.Action -BaseUrl $global:E2EBaseUrl
                $sw.Stop()
                [void](Add-TestResult -Tier $test.Tier -FeatureId $test.FeatureId -TestId $test.TestId -TestName $test.TestName -Status 'PASS' -Message 'Passed successfully' -DurationMs $sw.Elapsed.TotalMilliseconds)
                Write-Host "  [PASS] [$($test.TestId)] $($test.TestName)" -ForegroundColor Green
            } catch {
                $sw.Stop()
                $errorMsg = $_.Exception.Message
                [void](Add-TestResult -Tier $test.Tier -FeatureId $test.FeatureId -TestId $test.TestId -TestName $test.TestName -Status 'FAIL' -Message $errorMsg -DurationMs $sw.Elapsed.TotalMilliseconds)
                Write-Host "  [FAIL] [$($test.TestId)] $($test.TestName): $errorMsg" -ForegroundColor Red
                if ($FailFast) {
                    Write-Host "[FAIL-FAST] Stopping remaining tests after failure in [$($test.TestId)]." -ForegroundColor Yellow
                    break
                }
            }
        }
    }

    if ($DryRun -and $TierFilter -eq 'All') {
        $t1 = @($selectedTests | Where-Object { $_.Tier -eq 'Tier 1' }).Count
        $t2 = @($selectedTests | Where-Object { $_.Tier -eq 'Tier 2' }).Count
        $t3 = @($selectedTests | Where-Object { $_.Tier -eq 'Tier 3' }).Count
        $t4 = @($selectedTests | Where-Object { $_.Tier -eq 'Tier 4' }).Count
        Write-Host ("[COVERAGE] Tier 1={0} (min 70) | Tier 2={1} (min 70) | Tier 3={2} (min 14) | Tier 4={3} (min 7) | Total={4}" -f $t1, $t2, $t3, $t4, $selectedTests.Count) -ForegroundColor Cyan
    }
}
