/*
 * Project: Unfathomably qualification infrastructure
 * File: qualification-owner-snapshot.cjs
 * Purpose: Recover pinned source bodies without repeating canonical reads.
 * Responsibilities: Explicit identity parsing and atomic bounded owner snapshots.
 * Does not update source, infer the latest version or qualify a release.
 * SPDX-License-Identifier: AGPL-3.0-only
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

// One small batch, not a repository clone. Source bodies are capped at one MiB
// each and sixteen MiB per batch. JSON escaping has a separate bounded allowance.
const MAX_OWNERS = 64;
const MAX_BYTES = 1024 * 1024;
const MAX_TOTAL = 16 * MAX_BYTES;
const digest = value => crypto.createHash('sha256').update(value).digest('hex');
const inside = (root, target) => {
  const relative = path.relative(root, target);
  return relative === '' || (!relative.startsWith('..' + path.sep) && relative !== '..' && !path.isAbsolute(relative));
};

function normalizeOwner(row) {
  if (!row || typeof row.Path !== 'string' || !path.isAbsolute(row.Path)) {
    throw new Error('Expected an absolute source owner Path');
  }
  const hashes = [row.SHA256, row.CurrentSHA256].filter(value => value !== undefined);
  if (hashes.length === 0 || hashes.some(value => typeof value !== 'string' || !/^[a-f0-9]{64}$/.test(value)) || new Set(hashes).size !== 1) {
    throw new Error('Expected one unambiguous SHA256 or CurrentSHA256 identity');
  }
  return { Path: path.resolve(row.Path), SHA256: hashes[0] };
}

function regular(file, limit) {
  const stat = fs.lstatSync(file);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.size > limit) {
    throw new Error('Expected a bounded regular owner file');
  }
}

function atomicJSON(file, value) {
  if (fs.existsSync(file)) throw new Error('Refusing to overwrite a snapshot');
  const temporary = file + '.' + crypto.randomBytes(12).toString('hex') + '.tmp';
  try {
    fs.writeFileSync(temporary, JSON.stringify(value) + '\n', { flag: 'wx', mode: 0o600 });
    // Exclusive installation avoids rename-overwrite races between readers.
    // The temporary file shares this directory and filesystem with its target.
    fs.linkSync(temporary, file);
  } finally {
    if (fs.existsSync(temporary)) fs.unlinkSync(temporary);
  }
}

function captureOwners({ requests, roots, state, output }) {
  if (!Array.isArray(requests) || requests.length === 0 || requests.length > MAX_OWNERS || !Array.isArray(roots) || roots.length === 0) {
    throw new Error('Expected a bounded explicit source-owner batch');
  }
  const canonical = roots.map(root => fs.realpathSync(root));
  const owners = requests.map(normalizeOwner);
  if (new Set(owners.map(owner => owner.Path)).size !== owners.length) throw new Error('Duplicate source owners');
  const logicalState = path.resolve(state);
  if (canonical.some(root => inside(root, logicalState))) throw new Error('Snapshot state must remain outside source roots');
  fs.mkdirSync(logicalState, { recursive: true });
  if (fs.lstatSync(logicalState).isSymbolicLink()) throw new Error('Snapshot state cannot be a symlink');
  const actualState = fs.realpathSync(logicalState);
  if (canonical.some(root => inside(root, actualState))) throw new Error('Snapshot state resolves inside source roots');
  const destination = output ? path.resolve(output) : null;
  if (destination && (!inside(actualState, destination) || !inside(actualState, fs.realpathSync(path.dirname(destination))) || fs.existsSync(destination))) {
    throw new Error('Aggregate must be new and inside snapshot state');
  }

  const selected = [];
  let bytes = 0;
  let reads = 0;
  for (const owner of owners) {
    if (!canonical.some(root => inside(root, owner.Path))) throw new Error('Owner escapes the explicit source roots');
    const key = digest(owner.Path + '\0' + owner.SHA256);
    const cache = path.join(actualState, 'owner-' + key + '.json');
    let row;
    if (fs.existsSync(cache)) {
      regular(cache, 6 * MAX_BYTES + 16384);
      row = JSON.parse(fs.readFileSync(cache, 'utf8'));
      if (row.schema !== 1 || row.Path !== owner.Path || row.SHA256 !== owner.SHA256 || typeof row.Text !== 'string' || !Number.isInteger(row.Bytes) || row.Bytes < 0 || row.Bytes > MAX_BYTES || Buffer.byteLength(row.Text) !== row.Bytes || digest(row.Text) !== owner.SHA256) {
        throw new Error('Pinned owner snapshot is malformed or changed');
      }
      row = { ...row, FromCache: true };
    } else {
      regular(owner.Path, MAX_BYTES);
      if (!canonical.some(root => inside(root, fs.realpathSync(owner.Path)))) throw new Error('Owner resolves outside source roots');
      const body = fs.readFileSync(owner.Path);
      if (body.length > MAX_BYTES || digest(body) !== owner.SHA256) throw new Error('Source owner identity changed');
      const text = body.toString('utf8');
      if (!Buffer.from(text, 'utf8').equals(body)) throw new Error('Owner is not valid UTF-8');
      row = { schema: 1, ...owner, Text: text, Bytes: body.length, FromCache: false };
      if (bytes + row.Bytes > MAX_TOTAL) throw new Error('Owner batch exceeds the total byte bound');
      // Persist every successful owner before touching the next one. A missing
      // later file cannot discard the first pass or force another source read.
      atomicJSON(cache, row);
      reads++;
    }
    bytes += row.Bytes;
    if (bytes > MAX_TOTAL) throw new Error('Owner batch exceeds the total byte bound');
    selected.push(row);
  }
  const result = { schema: 1, selected, canonicalReads: reads, cachedOwners: selected.length - reads, bytes };
  if (destination) atomicJSON(destination, result);
  return result;
}

function main(argv) {
  const args = { roots: [] };
  for (let index = 0; index < argv.length; index += 2) {
    const name = argv[index];
    const value = argv[index + 1];
    if (!value || !['--root', '--state', '--requests', '--output'].includes(name)) throw new Error('Invalid snapshot arguments');
    if (name === '--root') args.roots.push(value);
    else {
      const key = name.slice(2);
      if (args[key] !== undefined) throw new Error('Duplicate snapshot argument');
      args[key] = value;
    }
  }
  if (!args.state || !args.requests || args.roots.length === 0) throw new Error('Missing explicit snapshot inputs');
  regular(args.requests, MAX_TOTAL);
  const requests = JSON.parse(fs.readFileSync(args.requests, 'utf8'));
  const result = captureOwners({ ...args, requests });
  console.log(JSON.stringify({ schema: result.schema, owners: result.selected.length, canonicalReads: result.canonicalReads, cachedOwners: result.cachedOwners, bytes: result.bytes }));
}

module.exports = { captureOwners, normalizeOwner };
if (require.main === module) {
  try { main(process.argv.slice(2)); }
  catch (error) { console.error('Owner snapshot failed: ' + error.message); process.exitCode = 1; }
}

/* end of qualification-owner-snapshot.cjs */
