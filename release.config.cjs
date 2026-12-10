// Copyright (c) Microsoft Corporation.
// Licensed under the MIT License.

// Shared semantic-release configuration for every project listed in package.json's bolt.workspaces.
// (bolt.workspaces rather than npm workspaces, so npm keeps treating each project as standalone.)
// multi-semantic-release only gives each project the commits that touch its directory.
//
// Only computes versions and release notes, so it never needs credentials. The release candidate build
// (.ado/build.yml) builds each project's assets, and a separate release pipeline creates the tags and
// GitHub releases and publishes to the marketplaces.
module.exports = {
    branches: ['mojang/main', 'test'],
    repositoryUrl: 'https://github.com/Mojang/FASTBuildMonitor.git',
    plugins: ['@semantic-release/commit-analyzer', '@semantic-release/release-notes-generator'],
};
