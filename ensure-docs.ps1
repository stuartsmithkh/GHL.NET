# Ensures a local checkout of the official GoHighLevel API docs repo
# (https://github.com/GoHighLevel/highlevel-api-docs) exists.
#
# - If the target folder already contains the repo, it is fast-forwarded
#   (git pull --ff-only).
# - If it does not exist (or is not a git checkout), it is shallow-cloned
#   (--depth 1) into the target.
#
# The cache lives outside the solution tree by default so the workspace stays
# clean; override with -DocsRoot.
param(
    [string]$DocsRoot = (Join-Path $env:LOCALAPPDATA 'highlevel-client\highlevel-api-docs'),
    [switch]$ForceClone   # delete and re-clone even if the folder exists
)

$ErrorActionPreference = 'Stop'
$repoUrl = 'https://github.com/GoHighLevel/highlevel-api-docs.git'

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'git is not installed or not on PATH. Install git to regenerate the GHL.NET sources.'
}

if ($ForceClone -and (Test-Path $DocsRoot)) {
    Remove-Item -Recurse -Force $DocsRoot
}

$gitDir = Join-Path $DocsRoot '.git'
if (Test-Path $gitDir) {
    Write-Host "Updating docs repo at $DocsRoot ..."
    git -C $DocsRoot pull --ff-only
    if ($LASTEXITCODE -ne 0) { throw "git pull failed in '$DocsRoot'." }
}
else {
    if (Test-Path $DocsRoot) {
        # Folder exists but is not a git checkout (e.g. a stray copy): refuse
        # to clobber it unless -ForceClone was passed.
        throw "'$DocsRoot' exists but is not a git checkout. Re-run with -ForceClone to replace it."
    }
    Write-Host "Cloning $repoUrl into $DocsRoot (shallow) ..."
    $parent = Split-Path $DocsRoot -Parent
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    git clone --depth 1 $repoUrl $DocsRoot
    if ($LASTEXITCODE -ne 0) { throw "git clone failed." }
}

if (-not (Test-Path (Join-Path $DocsRoot 'apps'))) {
    throw "Docs repo at '$DocsRoot' has no 'apps' folder - the upstream layout may have changed."
}

Write-Host "Docs repo ready: $DocsRoot"
# Emit the path for callers that capture output.
return $DocsRoot
