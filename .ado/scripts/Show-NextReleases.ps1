<#
.SYNOPSIS
    Previews the next release of every project, without credentials or push access.

.DESCRIPTION
    Runs Get-NextRelease.ps1 for each project in package.json's bolt.workspaces on the current branch and
    prints the computed tags. Root dependencies must already be installed (npm ci). Used by npm run release:dry-run.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$root = Join-Path $PSScriptRoot '..' '..'
$projects = (Get-Content (Join-Path $root 'package.json') -Raw | ConvertFrom-Json).bolt.workspaces
$branch = git -C $root branch --show-current

$summary = foreach ($project in $projects) {
    $release = & (Join-Path $PSScriptRoot 'Get-NextRelease.ps1') -ProjectDirectory $project -Branch $branch
    [pscustomobject]@{
        Project = $project
        NextRelease = $release ? $release.gitTag : 'nothing to release'
    }
}
$summary | Format-Table -AutoSize | Out-Host
