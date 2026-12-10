// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

// multi-semantic-release applies one tag format to every project, so pick each project's tag prefix here:
// VS-Code-v<version>, JetBrains-v<version> and VisualStudio-v<version> (Visual Studio extension and standalone app,
// released as v<version> before VisualStudio-v1.3.0).
// Lodash evaluates ${...} as an expression that cannot contain braces, hence the nested conditionals.
module.exports = {
    // The JetBrains and Visual Studio package.json files are private: they only name and locate the projects.
    ignorePrivate: false,
    tagFormat:
        '${name === "fbuild-monitor" ? "VS-Code-v"' +
        ' : name === "fastbuild-monitor-jetbrains" ? "JetBrains-v"' +
        ' : name === "fastbuild-monitor-visualstudio" ? "VisualStudio-v"' +
        ' : name + "@"}${version}',
};
