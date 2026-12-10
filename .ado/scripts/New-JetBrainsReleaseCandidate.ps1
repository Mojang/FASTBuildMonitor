<#
.SYNOPSIS
    Determines the next JetBrains plugin release and builds the plugin ZIP for it.

.DESCRIPTION
    Uses multi-semantic-release (Get-NextRelease.ps1) to decide whether to release and to write the release
    notes from the plugin's conventional commits since its last JetBrains-v* tag. The version is date based
    instead of semantic: YYYY.M.patch with the current UTC year and month, where the patch increments from the
    latest JetBrains-v* tag of the same month and otherwise starts at 0. Runs without any credentials.

    Always writes release.json to the output directory. When there is a new version, also builds the plugin
    with Gradle and copies its ZIP into the output directory.

.PARAMETER OutputDirectory
    Directory to write release.json and the plugin ZIP to.

.PARAMETER Branch
    Branch being released. Defaults to the branch that triggered the pipeline.

.PARAMETER JdkVersions
    JDK feature versions the Gradle build needs. The last one runs Gradle; all are offered as toolchains.

.PARAMETER ValidateBuild
    Builds the plugin ZIP as version 0.0.0 without computing a release or writing release.json. Used by
    validate-agents.yml to check that the agent can build the plugin.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $OutputDirectory,

    [string] $Branch = ($env:BUILD_SOURCEBRANCH -replace '^refs/heads/', ''),

    [int[]] $JdkVersions = @(17, 21),

    [switch] $ValidateBuild
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$tagPrefix = 'JetBrains-v'

function Write-Release([hashtable] $Release) {
    $json = $Release | ConvertTo-Json -Depth 2
    [IO.File]::WriteAllText($releaseFile, $json, [Text.UTF8Encoding]::new($false))
}

# Returns the home directory of a JDK, preferring one preinstalled on the agent (JAVA_HOME_<version>_X64, as set
# by hosted images and JavaToolInstaller) and otherwise downloading a checksum-verified Eclipse Temurin build.
function Get-Jdk([int] $Version) {
    $arch = if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq 'Arm64') { 'aarch64' } else { 'x64' }
    $envArch = if ($arch -eq 'aarch64') { 'ARM64' } else { 'X64' }
    $preinstalled = [Environment]::GetEnvironmentVariable("JAVA_HOME_${Version}_$envArch")
    if ($preinstalled -and (Test-Path $preinstalled)) {
        Write-Host "Using preinstalled JDK $Version at $preinstalled"
        return $preinstalled
    }

    $os = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'mac' } else { 'linux' }
    $toolsDirectory = if ($env:AGENT_TOOLSDIRECTORY) { $env:AGENT_TOOLSDIRECTORY } else { [IO.Path]::GetTempPath() }
    $installDirectory = Join-Path $toolsDirectory "temurin-jdk-$Version-$os-$arch"
    $java = if ($IsWindows) { 'java.exe' } else { 'java' }

    $existing = Get-ChildItem $installDirectory -Recurse -Filter $java -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1
    if (-not $existing) {
        $assets = Invoke-RestMethod "https://api.adoptium.net/v3/assets/latest/$Version/hotspot?os=$os&architecture=$arch&image_type=jdk&vendor=eclipse"
        $package = $assets[0].binary.package
        Write-Host "Downloading $($package.name)"

        $archive = Join-Path ([IO.Path]::GetTempPath()) $package.name
        Invoke-WebRequest $package.link -OutFile $archive
        $hash = (Get-FileHash $archive -Algorithm SHA256).Hash
        if ($hash -ne $package.checksum) {
            throw "Checksum mismatch for $($package.name): expected $($package.checksum), got $hash."
        }

        New-Item -ItemType Directory -Force $installDirectory | Out-Null
        if ($package.name.EndsWith('.zip')) {
            Expand-Archive $archive -DestinationPath $installDirectory -Force
        }
        else {
            tar -xzf $archive -C $installDirectory
        }
        Remove-Item $archive -Force

        $existing = Get-ChildItem $installDirectory -Recurse -Filter $java |
            Where-Object { $_.Directory.Name -eq 'bin' } | Select-Object -First 1
    }

    $jdkHome = $existing.Directory.Parent.FullName
    Write-Host "Using JDK $Version at $jdkHome"
    return $jdkHome
}

New-Item -ItemType Directory -Force $OutputDirectory | Out-Null
$OutputDirectory = (Resolve-Path $OutputDirectory).Path
$releaseFile = Join-Path $OutputDirectory 'release.json'

if ($ValidateBuild) {
    $version = '0.0.0'
}
else {
    $semanticRelease = & (Join-Path $PSScriptRoot 'Get-NextRelease.ps1') -ProjectDirectory 'FASTBuildMonitorJetBrains' -Branch $Branch
    if (-not $semanticRelease) {
        Write-Host 'No releasable JetBrains plugin changes since the last release.'
        Write-Release @{}
        return
    }
}

Push-Location (Join-Path $PSScriptRoot '..' '..' 'FASTBuildMonitorJetBrains')
try {
    if (-not $ValidateBuild) {
        $latestVersion = git tag --list "$tagPrefix*" |
            Where-Object { $_ -match "^$([regex]::Escape($tagPrefix))\d+\.\d+\.(0|[1-9]\d*)$" } |
            ForEach-Object { [version]$_.Substring($tagPrefix.Length) } |
            Sort-Object |
            Select-Object -Last 1

        $now = [DateTime]::UtcNow
        $month = "$($now.Year).$($now.Month)"
        $nextPatch = 0
        if ($latestVersion -and "$($latestVersion.Major).$($latestVersion.Minor)" -eq $month) {
            $nextPatch = $latestVersion.Build + 1
        }
        $version = "$month.$nextPatch"
        $tag = "$tagPrefix$version"
        if ($latestVersion -and [version]$version -le $latestVersion) {
            throw "Version $version is not newer than the latest release $tagPrefix$latestVersion."
        }

        # The notes refer to the semantic version multi-semantic-release computed (in the heading and the tag in its
        # compare link); use the date-based one instead.
        $semanticVersion = [regex]::Escape($semanticRelease.version)
        $changes = $semanticRelease.notes -replace "(?<!\d\.?)$semanticVersion(?!\.?\d)", $version
        $notes = @(
            $changes.TrimEnd()
            ''
            '## Manual installation'
            ''
            'Requires a JetBrains IDE version 2024.2 (build 242) or newer.'
            ''
            "1. Download **FASTBuildMonitorJetBrains-$version.zip** from the **Assets** section below. Do not extract the ZIP."
            '2. In your IDE, open **Settings | Plugins** (**Preferences | Plugins** on older macOS IDE versions).'
            '3. Click the gear icon and choose **Install Plugin from Disk...**.'
            '4. Select the downloaded ZIP, confirm installation, and restart the IDE if prompted.'
            '5. Open **View | Tool Windows | FASTBuild Monitor**.'
            '6. Run FASTBuild with monitoring enabled: **FBuild.exe -monitor ...**.'
        ) -join "`n"
    }

    $jdks = @($JdkVersions | ForEach-Object { Get-Jdk $_ })
    $env:JAVA_HOME = $jdks[-1]
    $gradleArgs = @(
        '--no-daemon'
        'clean'
        'buildPlugin'
        "-PpluginVersion=$version"
        "-Porg.gradle.java.installations.paths=$($jdks -join ',')"
        '-Porg.gradle.java.installations.auto-download=false'
    )
    if ($IsWindows) {
        .\gradlew.bat @gradleArgs
    }
    else {
        bash ./gradlew @gradleArgs
    }

    $archive = "build/distributions/FASTBuildMonitorJetBrains-$version.zip"
    if (-not (Test-Path $archive)) {
        throw "Plugin archive not found: $archive"
    }
    Copy-Item $archive $OutputDirectory

    if ($ValidateBuild) {
        Write-Host "Built validation plugin at $(Join-Path $OutputDirectory (Split-Path $archive -Leaf))"
        return
    }

    Write-Release @{
        version = $version
        gitTag  = $tag
        gitHead = $semanticRelease.gitHead
        name    = "FASTBuild Monitor for JetBrains IDEs - $version"
        notes   = $notes
    }
    Write-Host "Built $tag at $(Join-Path $OutputDirectory (Split-Path $archive -Leaf))"
}
finally {
    Pop-Location
}
