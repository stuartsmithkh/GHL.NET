# Prepares NSwag-ready OpenAPI specs from the highlevel-api-docs repo.
#
# The docs repo ships one OpenAPI 3.0 spec per app, split into three API
# versions:
#   apps/*.json        -> v2 (no suffix)
#   apps/v3/*-v3.json  -> v3
#   apps/v4/*-v4.json  -> v4
#
# Every spec references shared error schemas via a relative path
# ("../common/common-schemas.json"). The v4 folder has no local common
# folder, so refs are rewritten to a canonical "common/common-schemas.json"
# location and the schema files are copied alongside the generated specs.
#
# Output layout (relative to $OutputDir):
#   specs/v2/<name>.json, specs/v3/<name>.json, specs/v4/<name>.json
#   specs/common/common-schemas.json
param(
    [string]$DocsRoot,   # optional: cloned/updated automatically if not given or stale
    [Parameter(Mandatory = $true)][string]$OutputDir
)

$ErrorActionPreference = 'Stop'

# If no usable docs checkout was provided, clone/update one via ensure-docs.ps1
# (default cache: %LOCALAPPDATA%\highlevel-client\highlevel-api-docs).
if (-not $DocsRoot -or -not (Test-Path (Join-Path $DocsRoot 'apps'))) {
    $DocsRoot = & (Join-Path $PSScriptRoot 'ensure-docs.ps1')
}

$appsRoot = Join-Path $DocsRoot 'apps'
if (-not (Test-Path $appsRoot)) {
    throw "Docs root '$DocsRoot' does not contain an 'apps' folder."
}

$specsDir = Join-Path $OutputDir 'specs'
New-Item -ItemType Directory -Force -Path $specsDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $specsDir 'common') | Out-Null

# Copy each version's common-schemas file to the canonical location.
$commonSources = @(
    (Join-Path $appsRoot 'common\common-schemas.json'),
    (Join-Path $appsRoot 'v3\common\common-schemas.json')
)
foreach ($src in $commonSources) {
    if (Test-Path $src) {
        Copy-Item $src (Join-Path $specsDir 'common\common-schemas.json') -Force
        break
    }
}

# Specs to skip entirely. clientportal-ai ("Client App Builder API") is
# excluded on purpose: its MobileCreation schema is a bare `oneOf` with two
# inline object variants, which NJsonSchema 14.8 mis-generates (properties
# reference a `MobileCreation2` class that is never emitted -> CS0246).
$excludedSpecs = @(
    'clientportal-ai'
)

$versions = @(
    @{ Dir = $appsRoot;      Suffix = '';      Version = 'v2' },
    @{ Dir = (Join-Path $appsRoot 'v3'); Suffix = '-v3'; Version = 'v3' },
    @{ Dir = (Join-Path $appsRoot 'v4'); Suffix = '-v4'; Version = 'v4' }
)

# De-duplicate values inside "enum" arrays. Some GHL specs list duplicate
# values (e.g. store.json's state enum has 771 entries but only 588 are
# unique), which NSwag turns into invalid C# with duplicate enum members.
function Repair-EnumDuplicates([string]$content) {
    # Single-line enums: "enum": ["a", "b", "a"]
    $content = [regex]::Replace($content, '(?m)^(\s*)"enum":\s*\[(.+)\](,?)\s*$', {
        param($m)
        $indent = $m.Groups[1].Value
        $inner  = $m.Groups[2].Value
        $tail   = $m.Groups[3].Value
        $items  = [regex]::Matches($inner, '"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|true|false|null') | ForEach-Object { $_.Value }
        $seen = New-Object 'System.Collections.Generic.HashSet[string]'
        $uniq = @()
        foreach ($it in $items) { if ($seen.Add($it)) { $uniq += $it } }
        if ($uniq.Count -eq $items.Count) { return $m.Value }
        return "$indent`"enum`": [$($uniq -join ', ')]$tail"
    })

    # Multi-line enums (pretty-printed specs)
    $lines = $content -split "\r?\n"
    $result = New-Object System.Collections.Generic.List[string]
    $i = 0
    while ($i -lt $lines.Count) {
        $line = $lines[$i]
        if ($line -match '^(\s*)"enum":\s*\[\s*$') {
            $indent = $Matches[1]
            $j = $i + 1
            $items = New-Object System.Collections.Generic.List[string]
            while ($j -lt $lines.Count -and $lines[$j] -notmatch '^\s*\]') {
                $items.Add($lines[$j].Trim().TrimEnd(','))
                $j++
            }
            if ($j -lt $lines.Count -and $items.Count -gt 0) {
                $seen = New-Object 'System.Collections.Generic.HashSet[string]'
                $uniq = @()
                foreach ($it in $items) { if ($seen.Add($it)) { $uniq += $it } }
                if ($uniq.Count -lt $items.Count) {
                    $result.Add("$indent`"enum`": [")
                    $result.Add(($indent + '    ') + ($uniq -join ",`n$indent    "))
                    $result.Add($lines[$j])
                    $i = $j + 1
                    continue
                }
            }
        }
        $result.Add($line)
        $i++
    }
    return ($result -join "`r`n")
}

$count = 0
foreach ($v in $versions) {
    if (-not (Test-Path $v.Dir)) { continue }
    $destVersionDir = Join-Path $specsDir $v.Version
    New-Item -ItemType Directory -Force -Path $destVersionDir | Out-Null
    # Specs resolve refs relative to their own folder, so keep a copy of the
    # common schemas next to each version's specs as well.
    $commonCopy = Join-Path $destVersionDir 'common'
    New-Item -ItemType Directory -Force -Path $commonCopy | Out-Null
    Copy-Item (Join-Path $specsDir 'common\common-schemas.json') (Join-Path $commonCopy 'common-schemas.json') -Force

    Get-ChildItem -Path $v.Dir -Filter ("*{0}.json" -f $v.Suffix) | ForEach-Object {
        $baseName = $_.Name -replace [regex]::Escape($v.Suffix), '' -replace '\.json$', ''
        if ($excludedSpecs -contains $baseName) {
            Write-Host "Skipping excluded spec: $($_.Name)"
            return
        }
        $content = Get-Content -Raw -Encoding UTF8 $_.FullName
        # Rewrite relative refs so they resolve against specs/common/.
        $content = $content -replace '"\.\./(\.\./)?common/common-schemas\.json', '"common/common-schemas.json'
        # Sanitize schema `default` values that NSwag 14 turns into invalid C#:
        #  - numeric defaults (e.g. "default": 0.5) become bogus identifiers
        #    like `GHL.NET.V4.Calendars.double._0`
        #  - string defaults on number/integer schemas are emitted verbatim
        # Boolean and string-on-string defaults are fine and kept.
        # Remove numeric defaults (value + trailing comma, or leading comma):
        $content = $content -replace '"default"\s*:\s*-?\d+(?:\.\d+)?\s*,', ''
        $content = $content -replace ',\s*"default"\s*:\s*-?\d+(?:\.\d+)?', ''
        # Remove string defaults that sit next to a number/integer type:
        $content = $content -replace '("type"\s*:\s*"(?:number|integer)"\s*,\s*)"default"\s*:\s*"[^"]*"\s*,?', '$1'
        $content = $content -replace '"default"\s*:\s*"[^"]*"\s*,\s*("type"\s*:\s*"(?:number|integer)")', '$1'
        # De-duplicate enum values (duplicate entries become duplicate C# enum members).
        $content = Repair-EnumDuplicates $content
        # calendars.json defines LookBusyConfiguration.lookBusyPercentage twice:
        # once as "lookBusyPercentage" and once as a deprecated "LookBusyPercentage"
        # (PascalCase). Both map to the same C# member -> CS0102 duplicate definition.
        # Drop the deprecated PascalCase variant (it's flat: no nested braces).
        $content = $content -replace ',\s*"LookBusyPercentage"\s*:\s*\{[^{}]*\}', ''
        $name = $_.Name -replace [regex]::Escape($v.Suffix), ''
        # Write without BOM (Windows PowerShell 5.1 adds one by default).
        [System.IO.File]::WriteAllText((Join-Path $destVersionDir $name), $content, (New-Object System.Text.UTF8Encoding($false)))
        $count++
    }
}

Write-Host "Prepared $count OpenAPI specs in $specsDir"