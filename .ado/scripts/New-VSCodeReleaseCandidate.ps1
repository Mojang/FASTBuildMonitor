<#
.SYNOPSIS
    Determines the next VS Code extension release and packages the VSIX for it.

.DESCRIPTION
    Uses multi-semantic-release (Get-NextRelease.ps1) to compute the next version and release notes from the
    extension's conventional commits since its last VS-Code-v* tag. Runs without any credentials.

    Always writes release.json to the output directory. When there is a new version, also packages the VSIX
    for that version into the output directory. Root and extension dependencies must already be installed
    (npm ci, npm run ci:all).

.PARAMETER OutputDirectory
    Directory to write release.json and the VSIX to.

.PARAMETER Branch
    Branch being released. Defaults to the branch that triggered the pipeline.

.PARAMETER ValidateBuild
    Packages the VSIX at its current package.json version without computing a release or writing release.json.
    Used by validate-agents.yml to check that the agent can build the extension.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $OutputDirectory,

    [string] $Branch = ($env:BUILD_SOURCEBRANCH -replace '^refs/heads/', ''),

    [switch] $ValidateBuild
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path $OutputDirectory).Path
$releaseFile = Join-Path $OutputDirectory 'release.json'

if ($ValidateBuild) {
    Push-Location (Join-Path $PSScriptRoot '..' '..' 'FASTBuildMonitorVSCode')
    try {
        $package = Get-Content package.json -Raw | ConvertFrom-Json
        $vsixPath = Join-Path $OutputDirectory "$($package.name)-$($package.version).vsix"
        npx vsce package --out $vsixPath
        Write-Host "Packaged validation build at $vsixPath"
    }
    finally {
        Pop-Location
    }
    return
}

$release = & (Join-Path $PSScriptRoot 'Get-NextRelease.ps1') -ProjectDirectory 'FASTBuildMonitorVSCode' -Branch $Branch
if (-not $release) {
    Write-Host 'No releasable VS Code extension changes since the last release.'
    Set-Content $releaseFile '{}' -NoNewline
    return
}

Push-Location (Join-Path $PSScriptRoot '..' '..' 'FASTBuildMonitorVSCode')
try {
    # Match the VSIX name semantic-release-vsce used for packageVsix: <name>-<version>.vsix.
    $packageName = (Get-Content package.json -Raw | ConvertFrom-Json).name
    $vsixPath = Join-Path $OutputDirectory "$packageName-$($release.version).vsix"

    npm version $release.version --no-git-tag-version
    npx vsce package --out $vsixPath

    $release | ConvertTo-Json -Depth 2 | Set-Content $releaseFile -NoNewline
    Write-Host "Packaged $($release.gitTag) at $vsixPath"
}
finally {
    Pop-Location
}
