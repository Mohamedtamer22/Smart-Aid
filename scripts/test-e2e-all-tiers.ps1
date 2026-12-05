# ==============================================================================
# Smart Aid Platform — Master E2E Automated Test Suite Runner
# Executes and verifies all 4 Tiers of automated tests aligned to PROJECT.md F01-F14:
#   Tier 1: Feature Happy-Path Coverage (>= 5 per feature)
#   Tier 2: Boundary, Corner & Negative Cases (>= 5 per feature)
#   Tier 3: Pairwise Cross-Feature Interactions (>= 14 pairs)
#   Tier 4: Complex Real-World Clinical & Operational Scenarios (>= 7 scenarios)
# ==============================================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [ValidateSet('All', '1', '2', '3', '4')]
    [string]$Tier = 'All',

    [Parameter(Mandatory=$false)]
    [string]$BaseUrl = 'http://127.0.0.1:8080',

    [Parameter(Mandatory=$false)]
    [switch]$DryRun,

    [Parameter(Mandatory=$false)]
    [string]$ReportPath = '',

    [Parameter(Mandatory=$false)]
    [switch]$FailFast,

    [Parameter(Mandatory=$false)]
    [switch]$SkipModuleBuilds
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$repoRoot = Split-Path -Parent $PSScriptRoot
$resolvedBaseUrl = $BaseUrl.TrimEnd('/')
$resolvedReportPath = if ([string]::IsNullOrWhiteSpace($ReportPath)) {
    Join-Path $repoRoot 'target/e2e-results.json'
} else {
    $ReportPath
}

Write-Host ""
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host "             SMART AID MASTER 4-TIER E2E TEST SUITE RUNNER                " -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host "  Target BaseUrl   : $resolvedBaseUrl" -ForegroundColor White
Write-Host "  Selected Tier    : $Tier" -ForegroundColor White
Write-Host "  Dry-Run Mode     : $DryRun" -ForegroundColor White
Write-Host "  Fail-Fast        : $FailFast" -ForegroundColor White
Write-Host "  SkipModuleBuilds : $SkipModuleBuilds" -ForegroundColor White
Write-Host "  Report Path      : $resolvedReportPath" -ForegroundColor White
Write-Host "==========================================================================" -ForegroundColor Cyan
Write-Host ""

# Reset global state containers
$global:AllTestDefinitions = [System.Collections.Generic.List[PSCustomObject]]::new()
$global:TestResults        = [System.Collections.Generic.List[PSCustomObject]]::new()
$global:UserSessionCache   = @{}
$global:DryRunActive       = [bool]$DryRun
$global:TestRunnerActive   = $true
$global:SkipModuleBuilds   = [bool]$SkipModuleBuilds
$global:E2EBaseUrl         = $resolvedBaseUrl

$e2eDir = Join-Path $PSScriptRoot 'e2e'
$commonScript = Join-Path $e2eDir 'e2e-common.ps1'
if (-not (Test-Path -LiteralPath $commonScript)) {
    Write-Host "[FATAL] Cannot locate common test harness at: $commonScript" -ForegroundColor Red
    exit 2
}

# Pre-check e2e-common.ps1 AST before dot-sourcing
$commonTokens = $null
$commonErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $commonScript).Path, [ref]$commonTokens, [ref]$commonErrors)
if ($null -ne $commonErrors -and $commonErrors.Count -gt 0) {
    foreach ($err in $commonErrors) {
        Write-Host "[SYNTAX ERROR] $($commonScript):$($err.Extent.StartLineNumber): $($err.Message)" -ForegroundColor Red
    }
    exit 2
}

. $commonScript
[void](Initialize-E2ERunContext)

$tierScripts = @(
    (Join-Path $e2eDir 'tier1-features.ps1'),
    (Join-Path $e2eDir 'tier2-boundaries.ps1'),
    (Join-Path $e2eDir 'tier3-cross-feature.ps1'),
    (Join-Path $e2eDir 'tier4-scenarios.ps1')
)

foreach ($script in $tierScripts) {
    if (-not (Test-Path -LiteralPath $script)) {
        Write-Host "[FATAL] Missing tier script: $script" -ForegroundColor Red
        exit 2
    }
}

$cleanupScript = Join-Path $PSScriptRoot 'cleanup-e2e.ps1'
$e2eScripts = @(Get-ChildItem -Path $e2eDir -Filter '*.ps1' -File | ForEach-Object { $_.FullName })
$syntaxTargets = @($e2eScripts + @($PSCommandPath))
if (Test-Path -LiteralPath $cleanupScript) {
    $syntaxTargets += $cleanupScript
}

Write-Host "[AST CHECK] Validating PowerShell syntax across $($syntaxTargets.Count) E2E script(s)..." -ForegroundColor Yellow
try {
    [void](Test-PowerShellSyntax -Paths $syntaxTargets)
    Write-Host "[AST OK] Zero syntax errors found." -ForegroundColor Green
} catch {
    Write-Host "[FATAL] $($_.Exception.Message)" -ForegroundColor Red
    exit 2
}

# Load and register all 4 tiers
foreach ($script in $tierScripts) {
    . $script
}

Write-Host "[REGISTRY] Total tests registered across all tiers: $($global:AllTestDefinitions.Count) (RunId: $($global:E2ERunId))" -ForegroundColor Green

if (-not $DryRun) {
    Write-Host "[ENV CHECK] Verifying backend availability at $resolvedBaseUrl/actuator/health..." -ForegroundColor Yellow
    try {
        $health = Invoke-SmartAidApi -Method 'GET' -Url '/actuator/health' -BaseUrl $resolvedBaseUrl -TimeoutSeconds 5
        if ($health.StatusCode -ne 200 -or $null -eq $health.Body -or $health.Body.status -ne 'UP') {
            Write-Host "[ENV ERROR] Smart Aid backend is not UP (HTTP $($health.StatusCode)). Please start PostgreSQL and Spring Boot first." -ForegroundColor Red
            exit 2
        }
        Write-Host "[ENV OK] Smart Aid backend health is UP." -ForegroundColor Green
    } catch {
        Write-Host "[ENV ERROR] Failed to connect to Smart Aid backend at ${resolvedBaseUrl}: $($_.Exception.Message)" -ForegroundColor Red
        exit 2
    }

    try {
        Execute-RegisteredTests -TierFilter $Tier -BaseUrl $resolvedBaseUrl -FailFast:$FailFast -SyntaxCheckPaths $syntaxTargets
    } finally {
        Write-Host "[CLEANUP] Restoring tracked E2E state at $resolvedBaseUrl..." -ForegroundColor Yellow
        try {
            Invoke-E2EStateCleanup -BaseUrl $resolvedBaseUrl
            Write-Host "[CLEANUP OK] Tracked E2E incidents, missions, hospital baselines, and disaster state restored." -ForegroundColor Green
        } catch {
            Write-Warning "Cleanup encountered an issue: $($_.Exception.Message)"
        }
    }
} else {
    Execute-RegisteredTests -TierFilter $Tier -DryRun -BaseUrl $resolvedBaseUrl -FailFast:$FailFast -SyntaxCheckPaths $syntaxTargets
}

Print-TestSummary
[void](Export-TestResultsJson -OutputPath $resolvedReportPath -BaseUrl $resolvedBaseUrl)

$totalExecuted = $global:TestResults.Count
$failedCount = @($global:TestResults | Where-Object { $_.Status -eq 'FAIL' }).Count

if ($totalExecuted -eq 0) {
    Write-Host "[RESULT] No tests were executed for Tier '$Tier'." -ForegroundColor Red
    exit 1
}

if ($failedCount -gt 0) {
    Write-Host "[RESULT] Execution finished with $failedCount failed test(s)." -ForegroundColor Red
    exit 1
}

if ($DryRun) {
    Write-Host "[RESULT] Dry-run validation PASSED ($totalExecuted/$totalExecuted). Live backend/DB execution was NOT performed." -ForegroundColor Green
} else {
    Write-Host "[RESULT] 100% of executed tests ($totalExecuted/$totalExecuted) PASSED successfully." -ForegroundColor Green
}
exit 0
