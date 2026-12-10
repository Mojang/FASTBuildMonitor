# FASTBuild Monitor
![msfastbuild example image](http://dualsoftinc.com/wp-content/uploads/2016/09/FASTBuildMonitorScreenshot.png "msfastbuild example")

https://www.youtube.com/watch?v=saxFpmNq_Vw

A graphical Visualizer for FASTBuild (Supports VS 2012, 2013, 2015, 2017). Now officially supported by FASTBuild starting v0.92 



##Instructions :

1) Download the Release zip file.

2) Install the VSIX package FASTBuildMonitorVSIX.vsix

4) Restart VisualStudio and Click on Tools->FASTBuildMonitor

5) Download FASTBuild 0.92 or higher (http://fastbuild.org/docs/download.html).

6) Launch FBuild.exe with the -monitor argument

7) The FASTBuildMonitor VS extension should show the live build activity (or the previous build results).

## Releases

The Visual Studio extension, the VS Code extension (`FASTBuildMonitorVSCode`) and the JetBrains plugin (`FASTBuildMonitorJetBrains`) are versioned independently by [multi-semantic-release](https://github.com/anolilab/multi-semantic-release) from the [conventional commits](https://www.conventionalcommits.org/) that change each project's directory (configured by [`release.config.cjs`](release.config.cjs) and [`.multi-releaserc.cjs`](.multi-releaserc.cjs)). Their release tags are `VisualStudio-v<version>`, `VS-Code-v<version>` and `JetBrains-v<version>`. Visual Studio extension releases before 1.3.0 were tagged `v<version>`.

Release candidates are built by the credential-free Azure DevOps pipeline in [`.ado/build.yml`](.ado/build.yml) on pushes to `mojang/main`. Its `VisualStudio` job runs [`.ado/scripts/New-VisualStudioReleaseCandidate.ps1`](.ado/scripts/New-VisualStudioReleaseCandidate.ps1), which stamps the next version into the VSIX manifest, builds the solution in Release configuration and publishes a `release-visualstudio` artifact containing `release.json` (`{}` when there is nothing to release) plus `FASTBuildMonitorVSIX-<version>.vsix` and `FASTBuildMonitorStandalone-<version>.zip`. A separate, approval-gated release pipeline creates the tag and GitHub release. The release version must be higher than the version in `source.extension.vsixmanifest`; the build fails otherwise.

To preview the next release of every project locally, run `npm ci` and then `npm run release:dry-run` from the repository root on an up-to-date `mojang/main` checkout with all tags fetched.

The Azure DevOps pipeline in [`.ado/validate-agents.yml`](.ado/validate-agents.yml) checks that the build agents can build all three projects. It runs on pull requests that change `.ado` or the root `package.json` and can be queued manually after an agent image update. Each job runs [`.ado/scripts/Write-AgentInventory.ps1`](.ado/scripts/Write-AgentInventory.ps1), which reports the installed tools, JDKs, Visual Studio, .NET Framework targeting packs and reachable package hosts (missing items appear as warnings). It then builds the project at its checked-in version by running its release candidate script with `-ValidateBuild`, which skips the release calculation and writes no `release.json`.
