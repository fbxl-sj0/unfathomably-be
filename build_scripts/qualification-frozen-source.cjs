/*
 * Project: Unfathomably qualification infrastructure
 * File: qualification-frozen-source.cjs
 * Purpose: Locate exact owned source bodies in bounded, existing snapshots.
 * Responsibilities: content identity, deterministic selection and read budgets.
 * Does not reread canonical source, use Git, fetch repositories or recurse.
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const INDEX_NAME = /^native-.*(?:readonly-index|before-index|source-phase|applied-recovery-index)\.json$/;
const SHA256 = /^[a-f0-9]{64}$/;
const DEFAULT_LIMITS = { files: 512, bytes: 64 * 1024 * 1024, fileBytes: 16 * 1024 * 1024 };

function hash(text) {
  return crypto.createHash('sha256').update(text).digest('hex');
}

function ownerKey(value) {
  if (typeof value !== 'string' || !value || value.length > 2048 ||
      !/^(?:[a-z]:[\\/]|\/)/i.test(value) || /[\x00-\x1f]/.test(value) ||
      value.replaceAll('\\', '/').split('/').includes('..')) {
    throw new Error('Source ownership requires an absolute, bounded path');
  }
  return value.replaceAll('\\', '/').toLowerCase();
}

function locate({ stateRoot, requests, limits = DEFAULT_LIMITS }) {
  if (!Array.isArray(requests) || requests.length === 0 || requests.length > 256) {
    throw new Error('Expected between one and 256 exact source owners');
  }

  const root = path.resolve(stateRoot);
  if (fs.lstatSync(root).isSymbolicLink() || fs.realpathSync(root).toLowerCase() !== root.toLowerCase()) {
    throw new Error('State root must not be redirected through a link');
  }

  for (const field of ['files', 'bytes', 'fileBytes']) {
    if (!Number.isSafeInteger(limits[field]) || limits[field] <= 0) {
      throw new Error('Invalid frozen-source read budget');
    }
  }

  const wanted = new Map();
  for (const request of requests) {
    const key = ownerKey(request.Path);
    if (!SHA256.test(request.SHA256)) throw new Error('Expected a pinned SHA-256 source identity');
    if (wanted.has(key)) throw new Error('Duplicate requested source owner');
    wanted.set(key, request);
  }

  const files = fs.readdirSync(root, { withFileTypes: true })
    .filter(entry => INDEX_NAME.test(entry.name))
    .sort((a, b) => a.name.localeCompare(b.name));
  if (files.length > limits.files) throw new Error('Frozen-source file budget exceeded');

  const matched = new Map();
  let bytesRead = 0;
  let records = 0;

  for (const entry of files) {
    const artifact = path.join(root, entry.name);
    if (entry.isSymbolicLink() || !entry.isFile()) throw new Error('Frozen source must be a regular file');
    const size = fs.statSync(artifact).size;
    if (size > limits.fileBytes || bytesRead + size > limits.bytes) {
      throw new Error('Frozen-source byte budget exceeded');
    }
    bytesRead += size;
    const body = JSON.parse(fs.readFileSync(artifact, 'utf8').replace(/^\uFEFF/, ''));
    let ordinal = 0;

    function visit(value, depth) {
      if (depth > 8) throw new Error('Frozen-source nesting budget exceeded');
      if (!value || typeof value !== 'object') return;
      if (Array.isArray(value)) {
        for (const item of value) visit(item, depth + 1);
        return;
      }

      if (typeof value.Path === 'string' && typeof value.Text === 'string') {
        records++;
        ordinal++;
        if (records > 16384) throw new Error('Frozen-source record budget exceeded');
        const request = wanted.get(ownerKey(value.Path));
        if (!request) return;
        const actual = hash(value.Text);
        if (value.SHA256 && value.SHA256 !== actual) {
          throw new Error('Frozen source body disagrees with its recorded identity: ' + entry.name);
        }
        if (actual === request.SHA256 && !matched.has(ownerKey(request.Path))) {
          matched.set(ownerKey(request.Path), {
            Path: request.Path, SHA256: actual, Text: value.Text,
            EvidenceArtifact: artifact, SourceOrdinal: ordinal,
          });
        }
        return;
      }

      // Snapshot wrappers have a small fixed topology. Do not recursively
      // traverse arbitrary audit evidence, descriptions or other payloads.
      for (const field of ['Owners', 'Files', 'Before', 'After', 'Sources']) {
        if (value[field]) visit(value[field], depth + 1);
      }
    }

    visit(body, 0);
  }

  return {
    schema: 1, filesRead: files.length, bytesRead, frozenRecords: records,
    selected: requests.map(request => matched.get(ownerKey(request.Path))).filter(Boolean),
    missing: requests.filter(request => !matched.has(ownerKey(request.Path)))
      .map(request => ({ Path: request.Path, SHA256: request.SHA256 })),
  };
}

function main(arguments_) {
  const options = {};
  for (let index = 0; index < arguments_.length; index += 2) {
    const flag = arguments_[index];
    const value = arguments_[index + 1];
    if (!['--state', '--requests', '--output'].includes(flag) || !value || options[flag]) {
      throw new Error('Expected --state, --requests and --output exactly once');
    }
    options[flag] = value;
  }
  if (Object.keys(options).length !== 3) throw new Error('Missing frozen-source arguments');

  const requests = JSON.parse(fs.readFileSync(options['--requests'], 'utf8'));
  const result = locate({ stateRoot: options['--state'], requests });
  if (result.missing.length) throw new Error('Missing pinned source bodies: ' + result.missing.length);
  fs.writeFileSync(options['--output'], JSON.stringify(result, null, 2) + '\n', { flag: 'wx' });
  process.stdout.write(JSON.stringify({ matched: result.selected.length, filesRead: result.filesRead,
    bytesRead: result.bytesRead, canonicalSourceRead: false }) + '\n');
}

module.exports = { locate, ownerKey, DEFAULT_LIMITS };

if (require.main === module) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write('Frozen-source recovery failed: ' + error.message + '\n');
    process.exitCode = 1;
  }
}

/* end of qualification-frozen-source.cjs */
