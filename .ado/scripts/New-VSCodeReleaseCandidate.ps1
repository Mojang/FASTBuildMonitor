<#
.SYNOPSIS
    Determines the next VS Code extension release and packages the VSIX for it.

.DESCRIPTION
    Runs semantic-release in dry-run mode, without any credentials, to compute the next version and release
    notes from the extension's commits since its last VS-Code-v* tag. semantic-release checks for push access
    even in dry-run mode, so its git commands are redirected to a temporary local mirror of the checkout.

    Always writes release.json to the output directory. When there is a new version, also packages the VSIX
    for that version into the output directory. Dependencies must already be installed (npm run ci:all).

.PARAMETER OutputDirectory
    Directory to write release.json and the VSIX to.

.PARAMETER Branch
    Branch being released. Defaults to the branch that triggered the pipeline.

.PARAMETER RepositoryUrl
    Repository URL used for release note links.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $OutputDirectory,

    [string] $Branch = ($env:BUILD_SOURCEBRANCH -replace '^refs/heads/', ''),

    [string] $RepositoryUrl = 'https://github.com/Mojang/FASTBuildMonitor.git'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

if (-not $Branch) {
    throw 'Branch is required when not running in a pipeline.'
}

New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path $OutputDirectory).Path
$releaseFile = Join-Path $OutputDirectory 'release.json'

Push-Location (Join-Path $PSScriptRoot '..' '..' 'FASTBuildMonitorVSCode')
try {
    $mirror = Join-Path ([IO.Path]::GetTempPath()) "release-mirror-$([guid]::NewGuid())"
    try {
        git init --quiet --bare $mirror
        # semantic-release fetches the mirror's HEAD, so it must name the pushed branch.
        git --git-dir $mirror symbolic-ref HEAD "refs/heads/$Branch"
        git push --quiet $mirror "HEAD:refs/heads/$Branch" 'refs/tags/*:refs/tags/*'

        $env:GIT_CONFIG_COUNT = '1'
        # [Uri] casts treat Unix paths as relative, so request an absolute file URI explicitly.
        $env:GIT_CONFIG_KEY_0 = "url.$([Uri]::new($mirror, [UriKind]::Absolute).AbsoluteUri).insteadOf"
        $env:GIT_CONFIG_VALUE_0 = $RepositoryUrl

        node (Join-Path $PSScriptRoot 'Get-NextVSCodeRelease.mjs') $releaseFile $RepositoryUrl
    }
    finally {
        Remove-Item Env:GIT_CONFIG_COUNT, Env:GIT_CONFIG_KEY_0, Env:GIT_CONFIG_VALUE_0 -ErrorAction SilentlyContinue
        Remove-Item $mirror -Recurse -Force -ErrorAction SilentlyContinue
    }

    $release = Get-Content $releaseFile -Raw | ConvertFrom-Json
    if (-not $release.version) {
        Write-Host 'No releasable VS Code extension changes since the last release.'
        return
    }

    $head = git rev-parse HEAD
    if ($release.gitHead -ne $head) {
        throw "semantic-release computed $($release.gitTag) for $($release.gitHead), but the checkout is at $head."
    }

    # Match the VSIX name semantic-release-vsce used for packageVsix: <name>-<version>.vsix.
    $packageName = (Get-Content package.json -Raw | ConvertFrom-Json).name
    $vsixPath = Join-Path $OutputDirectory "$packageName-$($release.version).vsix"

    npm version $release.version --no-git-tag-version
    npx vsce package --out $vsixPath

    Write-Host "Packaged $($release.gitTag) at $vsixPath"
}
finally {
    Pop-Location
}
