<#
.SYNOPSIS
    Determines the next Visual Studio extension and standalone app release and builds them.

.DESCRIPTION
    Uses multi-semantic-release (Get-NextRelease.ps1) to compute the next version and release notes from the
    conventional commits under FASTBuildMonitorVSIX since its last VisualStudio-v* tag. Runs without any credentials.

    Always writes release.json to the output directory. When there is a new version, stamps it into the VSIX
    manifest, builds the solution's Release configuration (Visual Studio 2022 and later) with MSBuild, and
    writes the VSIX and a ZIP of the standalone app to the output directory. Root dependencies must already be
    installed (npm ci). Requires Windows with Visual Studio or Build Tools, including MSBuild.

.PARAMETER OutputDirectory
    Directory to write release.json, the VSIX and the standalone ZIP to.

.PARAMETER Branch
    Branch being released. Defaults to the branch that triggered the pipeline.

.PARAMETER ValidateBuild
    Builds the VSIX and the standalone ZIP at the manifest's current version without computing a release or writing
    release.json. Used by validate-agents.yml to check that the agent can build the solution.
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
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Write-Release($Release) {
    $json = $Release | ConvertTo-Json -Depth 2
    [IO.File]::WriteAllText($releaseFile, $json, [Text.UTF8Encoding]::new($false))
}

# Replaces the first match of a pattern's "version" group in a file, keeping the file's byte order mark.
function Set-Version([string] $Path, [string] $Pattern, [string] $Version) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $content = [IO.File]::ReadAllText($Path)
    $match = [regex]::Match($content, $Pattern)
    if (-not $match.Success) {
        throw "Version not found in $Path."
    }
    $group = $match.Groups['version']
    $content = $content.Remove($group.Index, $group.Length).Insert($group.Index, $Version)
    [IO.File]::WriteAllText($Path, $content, [Text.UTF8Encoding]::new($hasBom))
}

New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path $OutputDirectory).Path
$releaseFile = Join-Path $OutputDirectory 'release.json'

if ($ValidateBuild) {
    $version = 'validation'
}
else {
    $release = & (Join-Path $PSScriptRoot 'Get-NextRelease.ps1') -ProjectDirectory 'FASTBuildMonitorVSIX' -Branch $Branch
    if (-not $release) {
        Write-Host 'No releasable Visual Studio extension changes since the last release.'
        Write-Release @{}
        return
    }
    $version = $release.version
}

Push-Location (Join-Path $PSScriptRoot '..' '..' 'FASTBuildMonitorVSIX')
try {
    if (-not $ValidateBuild) {
        # Visual Studio only updates an installed extension to a higher manifest version. The manifest was
        # versioned by hand (1.3 shipped in v1.1.0), so refuse release versions that would not install as an update.
        $manifest = 'FASTBuildMonitorVSIX/Manifests/source.extension.vsixmanifest'
        $identityVersion = '<Identity\b[^>]*\bVersion="(?<version>[^"]+)"'
        $manifestVersion = [version][regex]::Match([IO.File]::ReadAllText((Resolve-Path $manifest)), $identityVersion).Groups['version'].Value
        if ([version]$version -le $manifestVersion) {
            throw "Release version $version must be higher than the VSIX manifest version $manifestVersion. Tag the latest release as VisualStudio-v$manifestVersion.0 (or higher) so the next release follows it."
        }

        # The package reads its version from source.extension.cs, which Visual Studio generates from the manifest.
        Set-Version (Resolve-Path $manifest) $identityVersion $version
        Set-Version (Resolve-Path 'FASTBuildMonitorVSIX/Manifests/source.extension.cs') 'Version = "(?<version>[^"]+)"' $version
    }

    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    $msbuild = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' |
        Select-Object -First 1
    if (-not $msbuild) {
        throw 'MSBuild not found. Install Visual Studio or Visual Studio Build Tools.'
    }
    & $msbuild FASTBuildMonitorVSIX.sln /restore /m /nologo /verbosity:minimal /p:Configuration=Release

    $vsixPath = Join-Path $OutputDirectory "FASTBuildMonitorVSIX-$version.vsix"
    Copy-Item 'FASTBuildMonitorVSIX/bin/Release/FASTBuildMonitorVSIX.vsix' $vsixPath

    $standalonePath = Join-Path $OutputDirectory "FASTBuildMonitorStandalone-$version.zip"
    Compress-Archive -Path 'FASTBuildMonitorStandalone/bin/Release/*' -DestinationPath $standalonePath

    if ($ValidateBuild) {
        Write-Host "Built validation builds at $vsixPath and $standalonePath"
        return
    }

    $notes = @(
        $release.notes.TrimEnd()
        ''
        '## Installation'
        ''
        "- **Visual Studio 2022 or later:** download **FASTBuildMonitorVSIX-$version.vsix** from the **Assets** section below and open it to install the extension. Restart Visual Studio and choose **Tools | FASTBuildMonitor**."
        "- **Standalone app:** download **FASTBuildMonitorStandalone-$version.zip**, extract it and run **FASTBuildMonitorStandalone.exe**."
        ''
        'Then run FASTBuild with monitoring enabled: **FBuild.exe -monitor ...**.'
    ) -join "`n"

    Write-Release @{
        version = $version
        gitTag  = $release.gitTag
        gitHead = $release.gitHead
        name    = $release.gitTag
        notes   = $notes
    }
    Write-Host "Built $($release.gitTag) at $vsixPath and $standalonePath"
}
finally {
    Pop-Location
}
