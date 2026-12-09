<#
.SYNOPSIS
    Determines a project's next release with multi-semantic-release, without any credentials.

.DESCRIPTION
    Runs multi-semantic-release in dry-run mode for one project to compute its next version, tag and release
    notes from the conventional commits that touch the project's directory since its last tag. semantic-release
    checks for push access even in dry-run mode, so its git commands are redirected to a temporary local mirror
    of the checkout. Root dependencies must already be installed (npm ci).

    Returns the release (version, gitTag, gitHead, name, notes), or $null when there is nothing to release.

.PARAMETER ProjectDirectory
    Project directory relative to the repository root, as listed in package.json's bolt.workspaces.

.PARAMETER Branch
    Branch being released. Defaults to the branch that triggered the pipeline.

.PARAMETER RepositoryUrl
    Repository URL from release.config.cjs.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $ProjectDirectory,

    [string] $Branch = ($env:BUILD_SOURCEBRANCH -replace '^refs/heads/', ''),

    [string] $RepositoryUrl = 'https://github.com/Mojang/FASTBuildMonitor.git'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

if (-not $Branch) {
    throw 'Branch is required when not running in a pipeline.'
}

Push-Location (Join-Path $PSScriptRoot '..' '..')
try {
    $mirror = Join-Path ([IO.Path]::GetTempPath()) "release-mirror-$([guid]::NewGuid())"
    $releaseFile = Join-Path ([IO.Path]::GetTempPath()) "release-$([guid]::NewGuid()).json"
    try {
        git init --quiet --bare $mirror
        # semantic-release fetches the mirror's HEAD, so it must name the pushed branch.
        git --git-dir $mirror symbolic-ref HEAD "refs/heads/$Branch"
        git push --quiet $mirror "HEAD:refs/heads/$Branch" 'refs/tags/*:refs/tags/*'

        $env:GIT_CONFIG_COUNT = '1'
        # [Uri] casts treat Unix paths as relative, so request an absolute file URI explicitly.
        $env:GIT_CONFIG_KEY_0 = "url.$([Uri]::new($mirror, [UriKind]::Absolute).AbsoluteUri).insteadOf"
        $env:GIT_CONFIG_VALUE_0 = $RepositoryUrl

        # Keep the release logs out of this script's output, which is the release.
        node (Join-Path $PSScriptRoot 'Get-NextRelease.mjs') $ProjectDirectory $releaseFile | Out-Host
        $release = Get-Content $releaseFile -Raw | ConvertFrom-Json
    }
    finally {
        Remove-Item Env:GIT_CONFIG_COUNT, Env:GIT_CONFIG_KEY_0, Env:GIT_CONFIG_VALUE_0 -ErrorAction SilentlyContinue
        Remove-Item $mirror -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item $releaseFile -Force -ErrorAction SilentlyContinue
    }

    if (-not $release.version) {
        return $null
    }

    $head = git rev-parse HEAD
    if ($release.gitHead -ne $head) {
        throw "multi-semantic-release computed $($release.gitTag) for $($release.gitHead), but the checkout is at $head."
    }
    return $release
}
finally {
    Pop-Location
}
