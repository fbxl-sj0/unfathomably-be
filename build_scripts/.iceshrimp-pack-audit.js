/*
    Project: Unfathomably matrix audit
    ----------------------------------

    File: .iceshrimp-pack-audit.js

    Purpose:
        Read a small, filtered set of public Forgejo commit objects when the
        web diff endpoint requires authentication.

    Responsibilities:
        - request shallow commit history and bounded blobs over smart HTTP
        - verify pack checksum and decode commit, tree, and blob objects
        - print changed paths and compact changed text blocks

    This file intentionally does NOT contain:
        - credentials, filesystem object storage, or Git command invocation
        - repository mutation or a general-purpose Git client
*/
'use strict';

const crypto = require('node:crypto');
const zlib = require('node:zlib');

const repository = 'https://iceshrimp.dev/iceshrimp/iceshrimp.git/git-upload-pack';
const targetCommits = [
  '2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9',
  '69e727e0cbbb29bb973ebc08cdcf96018e1d0885',
];
const maximumResponseBytes = 30 * 1024 * 1024;

function packet(text) {
  const body = Buffer.from(text, 'utf8');
  return Buffer.concat([Buffer.from((body.length + 4).toString(16).padStart(4, '0')), body]);
}

function objectHash(type, data) {
  const header = Buffer.from(`${objectTypeName(type)} ${data.length}\0`);
  return crypto.createHash('sha1').update(header).update(data).digest('hex');
}

function objectTypeName(type) {
  return ({ 1: 'commit', 2: 'tree', 3: 'blob', 4: 'tag' })[type] || 'unknown';
}

async function readResponse(response) {
  const reader = response.body.getReader();
  const chunks = [];
  let size = 0;

  for (;;) {
    const { value, done } = await reader.read();
    if (done) break;
    size += value.byteLength;

    if (size > maximumResponseBytes) {
      await reader.cancel();
      throw new Error('response exceeded the 30 MiB safety cap');
    }

    chunks.push(Buffer.from(value));
  }

  return Buffer.concat(chunks, size);
}

async function requestPack() {
  const wants = [
    packet(`want ${targetCommits[0]} multi_ack_detailed side-band-64k ofs-delta filter\n`),
    packet(`want ${targetCommits[1]}\n`),
    packet('deepen 4\n'),
    packet('filter blob:limit=100000\n'),
    Buffer.from('0000'),
    packet('done\n'),
  ];

  const response = await fetch(repository, {
    method: 'POST',
    redirect: 'manual',
    headers: {
      'Content-Type': 'application/x-git-upload-pack-request',
      Accept: 'application/x-git-upload-pack-result',
    },
    body: Buffer.concat(wants),
  });

  if (response.status !== 200 || response.url.includes('/user/login')) {
    const body = await response.text();
    throw new Error(`upload-pack returned HTTP ${response.status}: ${body.slice(0, 400)}`);
  }

  console.log(`upload-pack HTTP ${response.status}; ${response.headers.get('content-type')}`);
  return readResponse(response);
}

function extractPack(response) {
  let position = 0;
  const chunks = [];

  while (position + 4 <= response.length) {
    const marker = response.toString('ascii', position, position + 4);
    if (marker === 'PACK') {
      chunks.push(response.subarray(position));
      break;
    }
    if (!/^[0-9a-fA-F]{4}$/.test(marker)) {
      throw new Error(`unexpected response marker at byte ${position}: ${marker}`);
    }

    position += 4;
    const packetLength = parseInt(marker, 16);
    if (packetLength <= 4) continue;

    const end = position + packetLength - 4;
    if (end > response.length) throw new Error('truncated response packet');
    const payload = response.subarray(position, end);
    position = end;

    const plainText = payload.toString('utf8');
    if (plainText === 'NAK\n' || plainText.startsWith('ACK ') ||
        plainText.startsWith('shallow ') || plainText.startsWith('unshallow ')) continue;

    if (payload[0] === 1) chunks.push(payload.subarray(1));
    else if (payload[0] === 2) continue;
    else if (payload[0] === 3) throw new Error(`remote upload-pack error: ${payload.subarray(1).toString('utf8')}`);
    else chunks.push(payload);
  }

  const pack = Buffer.concat(chunks);
  if (pack.subarray(0, 4).toString('ascii') !== 'PACK') {
    const prefix = response.subarray(0, Math.min(160, response.length));
    throw new Error(`response did not contain a pack stream; prefix=${prefix.toString('hex')} ascii=${prefix.toString('ascii')}`);
  }
  return pack;
}

function readDeltaInteger(data, state) {
  let value = 0;
  let shift = 0;
  let byte;

  do {
    if (state.position >= data.length) throw new Error('truncated delta integer');
    byte = data[state.position++];
    value += (byte & 0x7f) * (2 ** shift);
    shift += 7;
  } while (byte & 0x80);

  return value;
}

function applyDelta(base, delta) {
  const state = { position: 0 };
  const baseLength = readDeltaInteger(delta, state);
  const resultLength = readDeltaInteger(delta, state);
  if (baseLength !== base.data.length) throw new Error('delta base length mismatch');

  const chunks = [];
  let outputLength = 0;

  while (state.position < delta.length) {
    const operation = delta[state.position++];

    if (operation & 0x80) {
      let offset = 0;
      let length = 0;
      let shift = 0;

      for (const flag of [0x01, 0x02, 0x04, 0x08]) {
        if (operation & flag) {
          if (state.position >= delta.length) throw new Error('truncated delta copy offset');
          offset += delta[state.position++] * (2 ** shift);
        }
        shift += 8;
      }

      shift = 0;
      for (const flag of [0x10, 0x20, 0x40]) {
        if (operation & flag) {
          if (state.position >= delta.length) throw new Error('truncated delta copy length');
          length += delta[state.position++] * (2 ** shift);
        }
        shift += 8;
      }

      if (length === 0) length = 0x10000;
      if (offset + length > base.data.length) throw new Error('delta copy exceeded base object');
      chunks.push(base.data.subarray(offset, offset + length));
      outputLength += length;
    } else {
      if (operation === 0 || state.position + operation > delta.length) {
        throw new Error('invalid delta insert');
      }
      chunks.push(delta.subarray(state.position, state.position + operation));
      state.position += operation;
      outputLength += operation;
    }
  }

  if (outputLength !== resultLength) throw new Error('delta result length mismatch');
  return Buffer.concat(chunks, outputLength);
}

function parsePack(pack) {
  if (pack.length < 32 || pack.subarray(0, 4).toString('ascii') !== 'PACK') {
    throw new Error('invalid pack header');
  }

  const version = pack.readUInt32BE(4);
  const count = pack.readUInt32BE(8);
  if (version !== 2 && version !== 3) throw new Error(`unsupported pack version ${version}`);

  const checksum = crypto.createHash('sha1').update(pack.subarray(0, -20)).digest();
  if (!checksum.equals(pack.subarray(-20))) throw new Error('pack checksum mismatch');

  let position = 12;
  const records = [];
  const byOffset = new Map();
  const byHash = new Map();

  for (let index = 0; index < count; index++) {
    const objectOffset = position;
    let byte = pack[position++];
    const type = (byte >> 4) & 7;
    let size = byte & 0x0f;
    let shift = 4;

    while (byte & 0x80) {
      byte = pack[position++];
      size += (byte & 0x7f) * (2 ** shift);
      shift += 7;
    }

    let baseOffset = null;
    let baseHash = null;
    if (type === 6) {
      byte = pack[position++];
      let distance = byte & 0x7f;
      while (byte & 0x80) {
        byte = pack[position++];
        distance = (distance + 1) * 128 + (byte & 0x7f);
      }
      baseOffset = objectOffset - distance;
    } else if (type === 7) {
      baseHash = pack.subarray(position, position + 20).toString('hex');
      position += 20;
    }

    const inflated = zlib.inflateSync(pack.subarray(position), { info: true });
    const consumed = inflated.engine.bytesWritten;
    if (!consumed || position + consumed > pack.length - 20) throw new Error('invalid packed object length');
    position += consumed;
    if (inflated.buffer.length !== size) throw new Error('packed object size mismatch');

    const record = { type, size, data: inflated.buffer, offset: objectOffset, baseOffset, baseHash };
    records.push(record);
    byOffset.set(objectOffset, record);

    if (type >= 1 && type <= 4) {
      record.objectType = type;
      record.hash = objectHash(type, record.data);
      byHash.set(record.hash, record);
    }
  }

  let unresolved = records.filter((record) => record.type === 6 || record.type === 7);
  for (let pass = 0; unresolved.length && pass < records.length; pass++) {
    const pending = [];
    for (const record of unresolved) {
      const base = record.type === 6 ? byOffset.get(record.baseOffset) : byHash.get(record.baseHash);
      if (!base || !base.objectType) {
        pending.push(record);
        continue;
      }
      record.data = applyDelta(base, record.data);
      record.objectType = base.objectType;
      record.hash = objectHash(record.objectType, record.data);
      byHash.set(record.hash, record);
    }
    if (pending.length === unresolved.length) break;
    unresolved = pending;
  }

  if (position !== pack.length - 20) throw new Error(`pack parse stopped at ${position}`);
  if (unresolved.length) console.log(`unresolved filtered delta objects=${unresolved.length}`);
  return { version, count, byHash };
}

function parseCommit(record) {
  const text = record.data.toString('utf8');
  const split = text.indexOf('\n\n');
  const headers = text.slice(0, split).split('\n');
  return {
    hash: record.hash,
    tree: headers.find((line) => line.startsWith('tree '))?.slice(5),
    parents: headers.filter((line) => line.startsWith('parent ')).map((line) => line.slice(7)),
    subject: text.slice(split + 2).split('\n')[0].trim(),
  };
}

function collectFiles(byHash, treeHash, prefix, result, visited) {
  if (visited.has(treeHash)) return;
  visited.add(treeHash);
  const tree = byHash.get(treeHash);
  if (!tree || tree.objectType !== 2) throw new Error(`missing tree object ${treeHash}`);

  let position = 0;
  while (position < tree.data.length) {
    const space = tree.data.indexOf(0x20, position);
    const nul = tree.data.indexOf(0x00, space + 1);
    if (space < 0 || nul < 0 || nul + 21 > tree.data.length) throw new Error('malformed tree object');

    const mode = tree.data.toString('ascii', position, space);
    const name = tree.data.toString('utf8', space + 1, nul);
    const hash = tree.data.subarray(nul + 1, nul + 21).toString('hex');
    const path = prefix ? `${prefix}/${name}` : name;

    if (mode === '40000' || mode === '040000') collectFiles(byHash, hash, path, result, visited);
    else result.set(path, { hash, mode });
    position = nul + 21;
  }
}

function printChangedBlocks(oldRecord, newRecord) {
  if (!newRecord || newRecord.objectType !== 3 || newRecord.data.includes(0)) return;
  const oldLines = oldRecord && oldRecord.objectType === 3 ? oldRecord.data.toString('utf8').split('\n') : [];
  const newLines = newRecord.data.toString('utf8').split('\n');
  let prefix = 0;
  while (prefix < oldLines.length && prefix < newLines.length && oldLines[prefix] === newLines[prefix]) prefix++;
  let suffix = 0;
  while (suffix < oldLines.length - prefix && suffix < newLines.length - prefix &&
         oldLines[oldLines.length - 1 - suffix] === newLines[newLines.length - 1 - suffix]) suffix++;

  const oldStart = Math.max(0, prefix - 3);
  const newStart = Math.max(0, prefix - 3);
  const oldEnd = Math.min(oldLines.length, oldLines.length - suffix + 3);
  const newEnd = Math.min(newLines.length, newLines.length - suffix + 3);
  const oldBlock = oldLines.slice(oldStart, oldEnd).slice(0, 55);
  const newBlock = newLines.slice(newStart, newEnd).slice(0, 55);
  console.log(['--- old context', ...oldBlock, '+++ new context', ...newBlock].join('\n').slice(0, 6000));
}

function compareCommit(byHash, commit) {
  console.log(`\n=== ${commit.hash} ${commit.subject} ===`);
  console.log(`parents=${commit.parents.join(',')}`);
  if (!commit.parents.length) return;

  const parentRecord = byHash.get(commit.parents[0]);
  if (!parentRecord || parentRecord.objectType !== 1) {
    console.log('parent object missing; patch comparison remains incomplete');
    return;
  }

  const parent = parseCommit(parentRecord);
  const currentFiles = new Map();
  const oldFiles = new Map();
  collectFiles(byHash, commit.tree, '', currentFiles, new Set());
  collectFiles(byHash, parent.tree, '', oldFiles, new Set());

  const paths = [...new Set([...currentFiles.keys(), ...oldFiles.keys()])].sort();
  const changed = paths.filter((path) => currentFiles.get(path)?.hash !== oldFiles.get(path)?.hash);
  console.log(`changed paths (${changed.length}): ${changed.join(', ')}`);

  const relevant = changed.filter((path) => /secure|admin|password|signin|image|metadata|oauth|token|limit|config|api|CHANGELOG/i.test(path));
  for (const path of relevant.slice(0, 20)) {
    const oldEntry = oldFiles.get(path);
    const newEntry = currentFiles.get(path);
    const oldBlob = oldEntry && byHash.get(oldEntry.hash);
    const newBlob = newEntry && byHash.get(newEntry.hash);
    console.log(`\n### ${path} old=${oldBlob?.data.length ?? 'deleted'} new=${newBlob?.data.length ?? 'deleted'}`);
    printChangedBlocks(oldBlob, newBlob);
  }
}

async function main() {
  const response = await requestPack();
  console.log(`bounded response bytes=${response.length}`);
  const pack = extractPack(response);
  console.log(`filtered pack bytes=${pack.length}`);
  const parsed = parsePack(pack);
  console.log(`pack v${parsed.version}; objects=${parsed.count}`);

  for (const target of targetCommits) {
    const record = parsed.byHash.get(target);
    if (!record || record.objectType !== 1) {
      console.log(`\nTARGET MISSING ${target}`);
      continue;
    }
    compareCommit(parsed.byHash, parseCommit(record));
  }

  const secureMode = [...parsed.byHash.values()].find((record) =>
    record.objectType === 1 && record.hash.startsWith('feee759dc4'));
  if (secureMode) {
    console.log(`\nFound adjacent secure-mode commit ${secureMode.hash}`);
    compareCommit(parsed.byHash, parseCommit(secureMode));
  } else {
    console.log('\nAdjacent secure-mode commit feee759dc4 is outside this shallow pack.');
  }
}

main().catch((error) => {
  console.error(error && error.stack ? error.stack : String(error));
  process.exitCode = 1;
});

/* end of .iceshrimp-pack-audit.js */
