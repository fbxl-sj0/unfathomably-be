/*
 * Project: Unfathomably native browser qualification
 * File: unfathomably-native-workflow-browser.test.cjs
 * Purpose: Exercise disposable-build boundaries without building software.
 * Responsibilities: Tiny fixtures, real Bash/tar, mocked Docker and statuses.
 * This file does not contact Docker, production services or user backups.
 */
'use strict';

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { after, test } = require('node:test');

const helper = process.env.NATIVE_WORKFLOW_TEST_HELPER || path.join(__dirname, 'unfathomably-native-workflow-browser.sh');
const bash = process.env.NATIVE_WORKFLOW_TEST_BASH || (process.platform === 'win32' ? 'C:/Program Files/Git/bin/bash.exe' : '/bin/bash');
const parent = fs.realpathSync(os.tmpdir());
const root = fs.realpathSync(fs.mkdtempSync(path.join(parent, 'unfathomably-native-resource-')));
const marker = crypto.randomUUID();
fs.writeFileSync(path.join(root, '.owned-resource-fixture'), marker, 'utf8');

after(() => {
  // Delete only this invocation's tiny owned fixture, never old audit state.
  const resolved = fs.realpathSync(root);
  assert.equal(resolved, root);
  assert.equal(path.dirname(resolved), parent);
  assert.equal(fs.readFileSync(path.join(root, '.owned-resource-fixture'), 'utf8'), marker);
  fs.rmSync(resolved, { recursive: true, force: false });
});

const shellPath = value => value.replaceAll('\\', '/').replace(/^([a-z]):/i, (_match, drive) => `/${drive.toLowerCase()}`);
const quote = value => `'${shellPath(value).replaceAll("'", "'\\''")}'`;
let caseNumber = 0;

const run = (options = {}) => {
  const caseRoot = path.join(root, String(++caseNumber));
  const checkout = path.join(caseRoot, 'checkout');
  const write = (relative, value = 'fixture\n') => {
    const file = path.join(checkout, relative);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, value, 'utf8');
  };
  write('package.json', '{}\n');
  write('yarn.lock');
  write('src/entry.ts');
  write('.git/objects/test-object');
  write('.gitignore');
  write('node_modules/test/index.js');
  write('dist/generated.js');
  write('coverage/generated.json');
  write('.yarn/cache/test.zip');
  write('.yarn/berry/test');
  write('.yarn/install-state.gz');
  write('.yarn/releases/yarn.cjs');

  const build = options.layout === 'build-inside-source' ? path.join(checkout, 'scratch') : path.join(caseRoot, 'build');
  let dist = path.join(build, 'dist');
  if (options.layout === 'dist-inside-source') dist = path.join(checkout, 'scratch-dist');
  if (options.layout === 'dist-inside-copy') dist = path.join(build, 'source/output');
  if (options.layout === 'source-inside-dist') dist = build;
  let candidate = null;
  if (options.candidate) {
    const artifact = path.join(caseRoot, 'artifact');
    const manifest = path.join(caseRoot, 'manifest.json');
    const asset = path.join(artifact, 'index.html');
    const assetContent = 'candidate frontend asset\n';
    fs.mkdirSync(artifact, { recursive: true });
    fs.writeFileSync(asset, assetContent, 'utf8');
    const sourceHash = crypto.createHash('sha256')
      .update(fs.readFileSync(path.join(checkout, 'package.json'))).digest('hex');
    const assetHash = crypto.createHash('sha256').update(assetContent).digest('hex');
    const contents = JSON.stringify({
      Schema: 1,
      Frontend: {
        Qualified: false,
        Candidate: true,
        SourceGuards: { 'package.json': sourceHash },
        Files: [{ Path: 'index.html', Bytes: Buffer.byteLength(assetContent), SHA256: assetHash }],
      },
    });
    fs.writeFileSync(manifest, `${contents}\n`, 'utf8');
    candidate = {
      artifact,
      manifest,
      manifestHash: crypto.createHash('sha256').update(`${contents}\n`).digest('hex'),
    };
  }
  if (options.existing) {
    fs.mkdirSync(path.join(build, 'source'), { recursive: true });
    fs.writeFileSync(path.join(build, 'source/keep'), 'do not overwrite', 'utf8');
  }

  const calls = path.join(caseRoot, 'docker-calls');
  const copyCalls = path.join(caseRoot, 'copy-calls');
  const program = path.join(caseRoot, 'scenario.sh');
  fs.writeFileSync(program, `#!/usr/bin/env bash
set +e
PATH="/usr/bin:$PATH"
source ${quote(helper)}
docker() {
    printf '%s\\n' "$*" >>${quote(calls)}
    case "$*" in
        *" bash -lc "*) return ${options.buildStatus || 0} ;;
        *" rm -rf "*) return ${options.cleanupStatus || 0} ;;
        *" chown -R "*) return ${options.ownershipStatus || 0} ;;
    esac
    return 90
}
${options.guardOnly || options.copyFailure ? `tar() { printf 'called\\n' >>${quote(copyCalls)}; return 91; }` : ''}
${candidate ? `export UNFATHOMABLY_SMOKE_FE_DIST=${quote(candidate.artifact)}
export UNFATHOMABLY_SMOKE_FE_MANIFEST=${quote(candidate.manifest)}
export UNFATHOMABLY_SMOKE_FE_MANIFEST_SHA256=${quote(candidate.manifestHash)}
${options.allowCandidate === false ? '' : 'export UNFATHOMABLY_SMOKE_ALLOW_FE_CANDIDATE=1'}
` : ''}
${options.allowBuild === false ? '' : 'export UNFATHOMABLY_SMOKE_ALLOW_FE_BUILD=1\n'}
native_workflow_prepare_frontend ${quote(checkout)} ${quote(build)} ${quote(dist)}
status=$?
printf 'RESOURCE_EXIT=%s\\n' "$status"
`, 'utf8');

  // Guard tests stub tar too: even the frozen unsafe implementation cannot
  // recursively copy a checkout while its rejection behavior is assessed.
  const result = spawnSync(bash, ['--noprofile', '--norc', shellPath(program)], {
    encoding: 'utf8', timeout: 15000, maxBuffer: 256 * 1024, windowsHide: true,
  });
  assert.ifError(result.error);
  assert.equal(result.status, 0, result.stderr);
  const match = result.stdout.match(/RESOURCE_EXIT=(\d+)/);
  assert.ok(match, result.stdout + result.stderr);
  return {
    status: Number(match[1]),
    calls: fs.existsSync(calls) ? fs.readFileSync(calls, 'utf8').trim().split('\n') : [],
    copied: fs.existsSync(copyCalls),
    source: path.join(build, 'source'),
    dist,
    output: result.stdout + result.stderr,
  };
};

for (const layout of ['build-inside-source', 'dist-inside-source', 'dist-inside-copy', 'source-inside-dist']) {
  test(`rejects overlapping ${layout} before any copy or Docker operation`, () => {
    const result = run({ layout, guardOnly: true });
    assert.notEqual(result.status, 0);
    assert.equal(result.copied, false);
    assert.deepEqual(result.calls, []);
    assert.equal(fs.existsSync(result.source), false);
  });
}

test('excludes checkout metadata and generated state but retains build inputs', () => {
  const result = run();
  assert.equal(result.status, 0, result.output);
  for (const relative of ['.git', 'node_modules', 'dist', 'coverage', '.yarn/cache', '.yarn/berry', '.yarn/install-state.gz']) {
    assert.equal(fs.existsSync(path.join(result.source, relative)), false, relative);
  }
  for (const relative of ['package.json', 'yarn.lock', 'src/entry.ts', '.gitignore', '.yarn/releases/yarn.cjs']) {
    assert.equal(fs.existsSync(path.join(result.source, relative)), true, relative);
  }
  assert.equal(result.calls.length, 3);
});

test('reuses a source- and asset-pinned FE candidate only as an explicit candidate', () => {
  const result = run({ candidate: true });
  assert.equal(result.status, 0, result.output);
  assert.deepEqual(result.calls, []);
  assert.match(result.output, /"FrontendQualified": false/);
  assert.match(result.output, /"FrontendCandidate": true/);
  assert.equal(fs.readFileSync(path.join(result.dist, 'index.html'), 'utf8'), 'candidate frontend asset\n');
});

test('rejects an unqualified FE candidate without the per-run opt-in', () => {
  const result = run({ candidate: true, allowCandidate: false });
  assert.notEqual(result.status, 0);
  assert.deepEqual(result.calls, []);
  assert.equal(fs.existsSync(result.dist), false);
});

test('requires explicit opt-in before building a copied FE checkout', () => {
  const result = run({ allowBuild: false });
  assert.notEqual(result.status, 0);
  assert.deepEqual(result.calls, []);
  assert.match(result.output, /UNFATHOMABLY_SMOKE_ALLOW_FE_BUILD=1/);
});

test('stops after failed source copying without invoking Docker', () => {
  const result = run({ copyFailure: true });
  assert.notEqual(result.status, 0);
  assert.deepEqual(result.calls, []);
});

test('reports cleanup failure while still restoring ownership', () => {
  const result = run({ cleanupStatus: 12 });
  assert.equal(result.status, 12, result.output);
  assert.equal(result.calls.length, 3);
  assert.match(result.calls[2], /chown -R/);
});

test('reports ownership restoration failure after a successful build', () => {
  const result = run({ ownershipStatus: 13 });
  assert.equal(result.status, 13, result.output);
  assert.equal(result.calls.length, 3);
});

test('preserves the original build failure over later cleanup failures', () => {
  const result = run({ buildStatus: 17, cleanupStatus: 12, ownershipStatus: 13 });
  assert.equal(result.status, 17, result.output);
  assert.equal(result.calls.length, 3);
});

test('refuses an existing source output without overwriting its marker', () => {
  const result = run({ existing: true });
  assert.notEqual(result.status, 0);
  assert.deepEqual(result.calls, []);
  assert.equal(fs.readFileSync(path.join(result.source, 'keep'), 'utf8'), 'do not overwrite');
});

/* end of unfathomably-native-workflow-browser.test.cjs */
