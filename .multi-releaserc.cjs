// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

// multi-semantic-release applies one tag format to every project. Keep each project's existing tags:
// VS-Code-v<version>, JetBrains-v<version> and v<version> (Visual Studio extension and standalone app).
// Lodash evaluates ${...} as an expression that cannot contain braces, hence the nested conditionals.
module.exports = {
    // The JetBrains and Visual Studio package.json files are private: they only name and locate the projects.
    ignorePrivate: false,
    tagFormat:
        '${name === "fbuild-monitor" ? "VS-Code-v"' +
        ' : name === "fastbuild-monitor-jetbrains" ? "JetBrains-v"' +
        ' : name === "fastbuild-monitor-visualstudio" ? "v"' +
        ' : name + "@"}${version}',
};
