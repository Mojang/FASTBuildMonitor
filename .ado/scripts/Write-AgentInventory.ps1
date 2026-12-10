<#
.SYNOPSIS
    Reports the software and network access that the release candidate builds rely on.

.DESCRIPTION
    Used by validate-agents.yml. Only reports; the validation builds that follow are what fail when the agent
    cannot build a project. Missing items are logged as pipeline warnings so they show up in the run summary.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'

function Write-Missing([string] $Message) {
    Write-Host "##vso[task.logissue type=warning]$Message"
}

function Write-Section([string] $Title) {
    Write-Host ''
    Write-Host "##[section]$Title"
}

# Tools such as java and npm print warnings before their version (java -version also writes to stderr).
function Get-VersionLine([string] $Path, [string[]] $VersionArgs) {
    (& $Path @VersionArgs 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -and $_ -notmatch '\bwarn(ing)?\b' } |
        Select-Object -First 1) -join ''
}

function Write-Tool([string] $Name, [string[]] $VersionArgs = @('--version')) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) {
        Write-Missing "$Name not found on PATH."
        return
    }
    $version = Get-VersionLine $command.Source $VersionArgs
    Write-Host ("{0,-10} {1}  ({2})" -f $Name, $version, $command.Source)
}

Write-Section 'Agent'
Write-Host "OS:             $([System.Runtime.InteropServices.RuntimeInformation]::OSDescription) ($([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture))"
Write-Host "PowerShell:     $($PSVersionTable.PSVersion)"
Write-Host "Agent:          $env:AGENT_NAME $env:AGENT_VERSION"
Write-Host "Image override: $env:IMAGEOVERRIDE"
Write-Host "Tools dir:      $env:AGENT_TOOLSDIRECTORY"
Write-Host "Processors:     $([Environment]::ProcessorCount)"
$drive = Get-PSDrive -Name ((Get-Location).Drive.Name) -ErrorAction SilentlyContinue
if ($drive) {
    Write-Host ("Free disk:      {0:N1} GB" -f ($drive.Free / 1GB))
}

Write-Section 'Tools on PATH'
Write-Tool git
Write-Tool node
Write-Tool npm
Write-Tool npx
if ($IsWindows) {
    Write-Tool tar
}
else {
    Write-Tool bash
    Write-Tool tar
    Write-Tool unzip @('-v')
}
Write-Tool java @('-version')

Write-Section 'JDKs'
foreach ($feature in 17, 21) {
    $variable = "JAVA_HOME_${feature}_X64"
    $javaHome = [Environment]::GetEnvironmentVariable($variable)
    if (-not $javaHome) {
        Write-Missing "$variable is not set; the JetBrains build will download Eclipse Temurin $feature."
        continue
    }
    $java = Join-Path $javaHome 'bin' ($IsWindows ? 'java.exe' : 'java')
    if (-not (Test-Path $java)) {
        Write-Missing "$variable=$javaHome has no bin/java."
        continue
    }
    Write-Host "${variable}: $(Get-VersionLine $java @('-version'))  ($javaHome)"
}
Write-Host "JAVA_HOME: $env:JAVA_HOME"

if ($IsWindows) {
    Write-Section 'Visual Studio'
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path $vswhere)) {
        Write-Missing 'vswhere.exe not found; Visual Studio or Build Tools is not installed.'
    }
    else {
        $installations = & $vswhere -all -prerelease -products * -format json | ConvertFrom-Json
        if (-not $installations) {
            Write-Missing 'vswhere found no Visual Studio installations.'
        }
        foreach ($installation in $installations) {
            Write-Host "$($installation.displayName) $($installation.catalog.productDisplayVersion)  ($($installation.installationPath))"
        }

        $msbuild = & $vswhere -latest -products * -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe' |
            Select-Object -First 1
        if ($msbuild) {
            Write-Host "MSBuild: $((& $msbuild -version -nologo | Select-Object -Last 1) -join '')  ($msbuild)"
        }
        else {
            Write-Missing 'No Visual Studio installation with Microsoft.Component.MSBuild.'
        }

        foreach ($component in 'Microsoft.VisualStudio.Workload.VisualStudioExtension', 'Microsoft.VisualStudio.Workload.ManagedDesktop', 'Microsoft.VisualStudio.Workload.ManagedDesktopBuildTools') {
            $found = & $vswhere -latest -products * -requires $component -property installationPath
            Write-Host ("{0,-60} {1}" -f $component, ($found ? 'installed' : 'not installed'))
        }
    }

    Write-Section '.NET Framework reference assemblies'
    $referenceAssemblies = Join-Path ${env:ProgramFiles(x86)} 'Reference Assemblies/Microsoft/Framework/.NETFramework'
    if (Test-Path $referenceAssemblies) {
        Write-Host "Installed: $((Get-ChildItem $referenceAssemblies -Directory | ForEach-Object { $_.Name }) -join ', ')"
    }
    foreach ($framework in 'v4.6.1', 'v4.7.2') {
        if (-not (Test-Path (Join-Path $referenceAssemblies $framework 'mscorlib.dll'))) {
            Write-Missing ".NET Framework $framework targeting pack not installed."
        }
    }
}

Write-Section 'Network access'
$endpoints = [ordered]@{
    'https://registry.npmjs.org/' = 'npm ci, vsce'
    'https://github.com/' = 'multi-semantic-release, Gradle plugins'
    'https://api.adoptium.net/v3/info/available_releases' = 'Temurin download fallback'
    'https://services.gradle.org/' = 'Gradle wrapper distribution'
    'https://plugins.gradle.org/m2/' = 'Gradle plugin portal'
    'https://repo.maven.apache.org/maven2/' = 'Maven Central'
    'https://cache-redirector.jetbrains.com/' = 'IntelliJ Platform dependencies'
    'https://www.jetbrains.com/' = 'IntelliJ Platform IDE download'
    'https://download.jetbrains.com/' = 'IntelliJ Platform IDE download'
    'https://api.nuget.org/v3/index.json' = 'NuGet restore (Visual Studio build)'
}
foreach ($endpoint in $endpoints.GetEnumerator()) {
    try {
        $response = Invoke-WebRequest $endpoint.Key -Method Head -TimeoutSec 20 -MaximumRedirection 5 -SkipHttpErrorCheck
        Write-Host ("{0,-55} HTTP {1}  ({2})" -f $endpoint.Key, [int]$response.StatusCode, $endpoint.Value)
    }
    catch {
        Write-Missing "Cannot reach $($endpoint.Key) ($($endpoint.Value)): $($_.Exception.Message)"
    }
}

foreach ($variable in 'HTTP_PROXY', 'HTTPS_PROXY', 'NO_PROXY', 'NPM_CONFIG_REGISTRY') {
    $value = [Environment]::GetEnvironmentVariable($variable)
    if ($value) {
        Write-Host "${variable}: $value"
    }
}
if (Get-Command npm -ErrorAction SilentlyContinue) {
    Write-Host "npm registry: $(npm config get registry)"
}

exit 0
