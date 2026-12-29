<#
.SYNOPSIS
    Build script for WinStoreRip. Bootstraps dependencies and runs build tasks.
.PARAMETER Task
    The task to execute. If omitted, installs build dependencies (bootstrap).
.EXAMPLE
    ./build.ps1
    Installs required build modules (Pester, PSScriptAnalyzer).
.EXAMPLE
    ./build.ps1 -Task Test
    Runs Pester tests.
.EXAMPLE
    ./build.ps1 -Task CI
    Runs the full CI pipeline: Analyze, Test, Build.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('Analyze', 'Test', 'Build', 'CI', 'Clean')]
    [string]$Task
)

$ErrorActionPreference = 'Stop'

$moduleName = 'WinStoreRip'
$buildRoot = Join-Path -Path $PSScriptRoot -ChildPath 'build'
$buildDir = Join-Path -Path $buildRoot -ChildPath $moduleName
$sourceFiles = @(
    'WinStoreRip.psd1'
    'WinStoreRip.psm1'
    'Public'
    'Private'
)

function Install-BuildDependency {
    $modules = @(
        @{ Name = 'Pester'; MinimumVersion = '5.0.0' }
        @{ Name = 'PSScriptAnalyzer'; MinimumVersion = '1.21.0' }
    )

    foreach ($mod in $modules) {
        $installed = Get-Module -ListAvailable -Name $mod.Name |
            Where-Object { $_.Version -ge [version]$mod.MinimumVersion } |
            Sort-Object Version -Descending |
            Select-Object -First 1

        if ($installed) {
            Write-Host "  [OK] $($mod.Name) $($installed.Version)" -ForegroundColor Green
        } else {
            Write-Host "  Installing $($mod.Name) >= $($mod.MinimumVersion)..." -ForegroundColor Yellow
            Install-Module -Name $mod.Name -MinimumVersion $mod.MinimumVersion -Scope CurrentUser -Force -SkipPublisherCheck
            Write-Host "  [OK] $($mod.Name) installed" -ForegroundColor Green
        }
    }
}

function Invoke-Analyze {
    Write-Host "`n=== PSScriptAnalyzer ===" -ForegroundColor Cyan
    $results = Invoke-ScriptAnalyzer -Path $PSScriptRoot -Recurse -Settings (Join-Path -Path $PSScriptRoot -ChildPath 'PSScriptAnalyzerSettings.psd1')

    if ($results) {
        $results | Format-Table -AutoSize
        throw "PSScriptAnalyzer found $($results.Count) issue(s)."
    }

    Write-Host "  No issues found." -ForegroundColor Green
}

function Invoke-Test {
    Write-Host "`n=== Pester Tests ===" -ForegroundColor Cyan
    $testResultsDir = Join-Path -Path $buildRoot -ChildPath 'TestResults'
    if (-not (Test-Path $testResultsDir)) {
        New-Item -Path $testResultsDir -ItemType Directory -Force | Out-Null
    }

    $config = New-PesterConfiguration
    $config.Run.Path = Join-Path -Path $PSScriptRoot -ChildPath 'Tests'
    $config.Output.Verbosity = 'Detailed'
    $config.Run.Exit = $true
    $config.TestResult.Enabled = $true
    $config.TestResult.OutputPath = Join-Path -Path $testResultsDir -ChildPath 'TestResults.xml'
    $config.TestResult.OutputFormat = 'NUnitXml'

    Invoke-Pester -Configuration $config
}

function Invoke-Build {
    Write-Host "`n=== Build Module ===" -ForegroundColor Cyan

    if (Test-Path $buildDir) {
        Remove-Item $buildDir -Recurse -Force
    }
    New-Item -Path $buildDir -ItemType Directory -Force | Out-Null

    foreach ($item in $sourceFiles) {
        $source = Join-Path -Path $PSScriptRoot -ChildPath $item
        if (Test-Path $source) {
            $dest = Join-Path -Path $buildDir -ChildPath $item
            if ((Get-Item $source).PSIsContainer) {
                Copy-Item -Path $source -Destination $dest -Recurse -Force
            } else {
                Copy-Item -Path $source -Destination $dest -Force
            }
        }
    }

    Write-Host "  Module staged to: $buildDir" -ForegroundColor Green
    Test-ModuleManifest -Path (Join-Path -Path $buildDir -ChildPath "$moduleName.psd1") | Format-List Name, Version, Description
}

function Invoke-Clean {
    Write-Host "`n=== Clean ===" -ForegroundColor Cyan
    $targets = @(
        $buildDir
        (Join-Path -Path $buildRoot -ChildPath 'TestResults')
    )
    $zipFiles = @(Get-ChildItem -Path $buildRoot -Filter '*.zip' -File -ErrorAction SilentlyContinue)
    foreach ($zip in $zipFiles) {
        $targets += $zip.FullName
    }

    $cleaned = $false
    foreach ($target in $targets) {
        if (Test-Path -LiteralPath $target) {
            Remove-Item -LiteralPath $target -Recurse -Force
            Write-Host "  Removed $target" -ForegroundColor Green
            $cleaned = $true
        }
    }
    if (-not $cleaned) {
        Write-Host "  Nothing to clean." -ForegroundColor DarkGray
    }
}

# ── Main ──

Write-Host "WinStoreRip Build Script" -ForegroundColor Cyan
Write-Host "Task: $(if ($Task) { $Task } else { 'Bootstrap' })`n"

# Always bootstrap first
Write-Host "=== Dependencies ===" -ForegroundColor Cyan
Install-BuildDependency

if (-not $Task) {
    Write-Host "`nBootstrap complete." -ForegroundColor Green
    return
}

switch ($Task) {
    'Analyze' { Invoke-Analyze }
    'Test' { Invoke-Test }
    'Build' { Invoke-Build }
    'Clean' { Invoke-Clean }
    'CI' {
        Invoke-Analyze
        Invoke-Test
        Invoke-Build
    }
}

Write-Host "`nTask '$Task' completed." -ForegroundColor Green
