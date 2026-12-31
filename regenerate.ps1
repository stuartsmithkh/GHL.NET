# Regenerates the NSwag client sources in Generated/ from the
# highlevel-api-docs OpenAPI specs.
#
# Always wipes Generated/ first: the build only generates when Generated/
# is empty, so this guarantees a full regeneration.
#
# Usage:
#   .\regenerate.ps1              # regenerate into Generated/
#   .\regenerate.ps1 -Clean       # also wipe the cached spec copies in obj\ghl-specs
param(
    [switch]$Clean
)

$ErrorActionPreference = 'Stop'

$root = $PSScriptRoot
$generated = Join-Path $root 'Generated'

if (Test-Path $generated) { Remove-Item -Recurse -Force $generated }
if ($Clean) {
    $specCache = Join-Path $root 'obj\ghl-specs'
    if (Test-Path $specCache) { Remove-Item -Recurse -Force $specCache }
}
Write-Host 'Cleaned Generated/' + ($(if ($Clean) { ' and cached specs.' } else { '.' }))

Write-Host 'Regenerating GHL.NET from OpenAPI specs (this takes ~30s)...'
dotnet build (Join-Path $root 'GHL.NET.csproj') -p:GenerateHighlevelClient=true
if ($LASTEXITCODE -ne 0) { throw 'Generation build failed.' }

Write-Host 'Done. Generated sources are in Generated\ - review and commit them.'