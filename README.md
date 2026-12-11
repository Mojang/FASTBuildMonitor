# FASTBuild Monitor
![msfastbuild example image](http://dualsoftinc.com/wp-content/uploads/2016/09/FASTBuildMonitorScreenshot.png "msfastbuild example")

A graphical visualizer for [FASTBuild](https://www.fastbuild.org/) builds, available for Visual Studio, Visual Studio Code and JetBrains IDEs. Each one shows live build activity when FASTBuild (0.92 or higher) runs with the `-monitor` argument.

## Visual Studio

Supports Visual Studio 2022.

1) Download `FASTBuildMonitorVSIX-<version>.vsix` from the latest `VisualStudio-v*` [GitHub release](https://github.com/Mojang/FASTBuildMonitor/releases). The release also has a standalone app, `FASTBuildMonitorStandalone-<version>.zip`.

2) Install the VSIX package.

3) Restart Visual Studio and click **Tools -> FASTBuildMonitor**.

4) Launch FBuild.exe with the `-monitor` argument.

5) The FASTBuildMonitor extension shows the live build activity (or the previous build results).

Video: https://www.youtube.com/watch?v=saxFpmNq_Vw

## Visual Studio Code

Install [FASTBuild Monitor](https://marketplace.visualstudio.com/items?itemName=mojang-studios.fbuild-monitor) from the Visual Studio Marketplace, run **FASTBuild Monitor: Show Build Monitor** from the command palette, and launch FBuild.exe with the `-monitor` argument. See [`FASTBuildMonitorVSCode`](FASTBuildMonitorVSCode/README.md) for features and settings.

## JetBrains IDEs

Supports IntelliJ Platform-based IDEs 2024.2 or newer. Download the plugin ZIP from the latest `JetBrains-v*` [GitHub release](https://github.com/Mojang/FASTBuildMonitor/releases), install it with **Settings | Plugins | Install Plugin from Disk...**, open **View | Tool Windows | FASTBuild Monitor**, and launch FBuild.exe with the `-monitor` argument. See [`FASTBuildMonitorJetBrains`](FASTBuildMonitorJetBrains/README.md) for details.

## Releases

This repo uses semantic-release to cut releases automatically when provided [conventional commit](https://www.conventionalcommits.org/) messages.

To skip a version whose tag can't be used, push a marker tag with build metadata, such as `VisualStudio-v1.3.1+skipped`, on the commit of the last real release. The next release then counts from that version and still includes every change since that release.

More details on how the release pipeline works can be found [here](https://dev.azure.com/dev-mc/Minecraft/_git/minecraft-tool-deployment).
