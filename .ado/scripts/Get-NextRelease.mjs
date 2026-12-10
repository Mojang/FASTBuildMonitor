// Computes one project's next release (version, tag, notes) with multi-semantic-release in dry-run mode and writes
// it as JSON. Writes an empty object when the project has no releasable changes.
// Use Get-NextRelease.ps1, which provides the git remote that semantic-release needs, rather than running this
// directly.
import { writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import multiSemanticRelease from '@anolilab/multi-semantic-release';

const [projectDirectory, outputPath] = process.argv.slice(2);
if (!projectDirectory || !outputPath) {
    console.error('Usage: node Get-NextRelease.mjs <projectDirectory> <outputPath>');
    process.exit(2);
}

const root = resolve(fileURLToPath(import.meta.url), '..', '..', '..');
// multi-semantic-release matches the absolute manifest path, which uses forward slashes on every platform.
const manifest = join(root, projectDirectory, 'package.json').replaceAll('\\', '/');

const packages = await multiSemanticRelease([manifest], {}, { cwd: root }, { dryRun: true });
if (packages.length !== 1) {
    throw new Error(`Expected one project at ${manifest}, found ${packages.length}.`);
}

const [{ name, result }] = packages;
const nextRelease = result?.nextRelease;
let release = {};
if (nextRelease) {
    // multi-semantic-release adds the package name to version headings ("# name [1.2.3](...)"). Each project
    // has its own tags and releases, so keep the headings semantic-release writes for a single project.
    const escapedName = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const notes = nextRelease.notes.replace(new RegExp(`^(#+) ${escapedName} `, 'gm'), '$1 ');
    release = {
        version: nextRelease.version,
        gitTag: nextRelease.gitTag,
        gitHead: nextRelease.gitHead,
        name: nextRelease.gitTag,
        notes,
    };
}

await writeFile(outputPath, JSON.stringify(release, null, 2));
