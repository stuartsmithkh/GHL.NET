# Ensures the NSwag client sources in Generated/ exist, generating them at
# most once even when concurrent per-TFM builds race (the solution build
# dispatches one inner MSBuild process per target framework, in parallel).
#
# Protocol:
#   1. If the completion sentinel exists, exit immediately (fast path).
#   2. Otherwise acquire an exclusive lock on $LockFile (blocking, 10 min cap).
#   3. Re-check the sentinel; if a build finished while we waited, exit.
#   4. Run prepare-specs.ps1 + generate-clients.ps1 (the latter writes the
#      sentinel last), then release the lock.
#
# A failed generation leaves no sentinel, so the next build retries.
param(
    [Parameter(Mandatory = $true)][string]$NswagExe,   # path to dotnet-nswag.dll
    [Parameter(Mandatory = $true)][string]$DocsRoot,   # highlevel-api-docs checkout
    [Parameter(Mandatory = $true)][string]$SpecsRoot,  # obj\ghl-specs (spec cache)
    [Parameter(Mandatory = $true)][string]$OutputDir,  # Generated\ folder
    [Parameter(Mandatory = $true)][string]$LockFile    # cross-process lock path
)

$ErrorActionPreference = 'Stop'

$sentinel = Join-Path $OutputDir '.generation-complete'
if (Test-Path $sentinel) { exit 0 }

$lockDir = Split-Path $LockFile -Parent
if ($lockDir -and -not (Test-Path $lockDir)) {
    New-Item -ItemType Directory -Force -Path $lockDir | Out-Null
}

# Acquire the lock (exclusive handle; FileShare.None makes concurrent
# openers fail with IOException until we dispose it).
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$lock = $null
while ($true) {
    try {
        $lock = [System.IO.File]::Open(
            $LockFile,
            [System.IO.FileMode]::OpenOrCreate,
            [System.IO.FileAccess]::Write,
            [System.IO.FileShare]::None)
        break
    }
    catch [System.IO.IOException] {
        if ($sw.Elapsed.TotalMinutes -gt 10) {
            throw "Timed out after 10 minutes waiting for the generation lock: $LockFile"
        }
        Start-Sleep -Milliseconds 500
    }
}

try {
    # Another process may have finished generation while we waited.
    if (Test-Path $sentinel) { exit 0 }

    Write-Host 'Generating HighLevel clients (lock acquired)...'
    & (Join-Path $PSScriptRoot 'prepare-specs.ps1') -DocsRoot $DocsRoot -OutputDir $SpecsRoot
    & (Join-Path $PSScriptRoot 'generate-clients.ps1') -NswagExe $NswagExe `
        -SpecsDir (Join-Path $SpecsRoot 'specs') -OutputDir $OutputDir
}
finally {
    $lock.Dispose()
}