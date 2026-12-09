// Computes the next VS Code extension release (version, tag, notes) with semantic-release in dry-run mode and
// writes it as JSON. Writes an empty object when there are no releasable changes.
// Run from the extension directory: semantic-release and its config are resolved from the working directory.
import { writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const [outputPath, repositoryUrl] = process.argv.slice(2);
if (!outputPath || !repositoryUrl) {
    console.error('Usage: node Get-NextVSCodeRelease.mjs <outputPath> <repositoryUrl>');
    process.exit(2);
}

const requireFromCwd = createRequire(join(process.cwd(), 'package.json'));
const { default: semanticRelease } = await import(pathToFileURL(requireFromCwd.resolve('semantic-release')).href);

const result = await semanticRelease({ dryRun: true, repositoryUrl });

const release = result?.nextRelease
    ? {
          version: result.nextRelease.version,
          gitTag: result.nextRelease.gitTag,
          gitHead: result.nextRelease.gitHead,
          name: result.nextRelease.gitTag,
          notes: result.nextRelease.notes,
      }
    : {};

await writeFile(outputPath, JSON.stringify(release, null, 2));
