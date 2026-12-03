/*
 * Project: Unfathomably qualification tooling
 * File: qualification-runner.cjs
 * Purpose: Run source-bound, resumable qualification stages without a shell.
 * Responsibilities: Dependency ordering, bounded logs, evidence checks and reuse.
 * Does not deploy software, close audit rows or turn a partial run into a release.
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const { spawn } = require('node:child_process');
const { contractInputs, resolveContract } = require('./qualification-contract.cjs');
const { validateBrowserEvidence } = require('./qualification-browser-evidence.cjs');
const { validateFlatTap } = require('./qualification-flat-tap.cjs');

const ID = /^[a-z][a-z0-9._-]{0,63}$/;
const GENERATION = /^[a-f0-9]{64}-[0-9]+-[a-f0-9]{8}$/;
const MARKER = 'unfathomably-qualification-v1';
const MAX_REPORT = 16 * 1024 * 1024;
const LOG_PREFIX = 1024 * 1024;
const LOG_TAIL = 64 * 1024;
// These are upper bounds, not a reason to copy whole repositories into a job.
// Individual jobs may tighten them with sourceBudget, but cannot raise them.
const SOURCE_BUDGET = Object.freeze({
  files: 4096, fileBytes: 8 * 1024 * 1024,
  totalBytes: 64 * 1024 * 1024, depth: 64,
});
const digest = value => crypto.createHash('sha256').update(value).digest('hex');

function inside(root, candidate) {
  const relative = path.relative(root, candidate);
  return relative === '' || (!relative.startsWith(`..${path.sep}`) && relative !== '..' && !path.isAbsolute(relative));
}

function ownedPath(root, relative) {
  if (typeof relative !== 'string' || path.isAbsolute(relative)) throw new Error('Expected a relative evidence/input path');
  const target = path.resolve(root, relative);
  if (!inside(root, target)) throw new Error('Path escapes its declared root');
  let cursor = root;
  for (const part of path.relative(root, target).split(path.sep).filter(Boolean)) {
    cursor = path.join(cursor, part);
    if (fs.existsSync(cursor) && fs.lstatSync(cursor).isSymbolicLink()) throw new Error('Symlink input/evidence paths are not supported');
  }
  return target;
}

function readJson(file) {
  if (fs.statSync(file).size > MAX_REPORT) throw new Error('Structured evidence exceeds the size limit');
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

function writeJson(file, value) {
  const temporary = `${file}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  fs.writeFileSync(temporary, `${JSON.stringify(value, null, 2)}\n`, { mode: 0o600, flag: 'wx' });
  fs.renameSync(temporary, file);
}

function sourceBudget(job) {
  const overrides = job.sourceBudget;
  if (overrides === undefined) return SOURCE_BUDGET;
  if (!overrides || typeof overrides !== 'object' || Array.isArray(overrides) ||
      Object.entries(overrides).some(([name, value]) => !Object.hasOwn(SOURCE_BUDGET, name) ||
        !Number.isInteger(value) || value < 1 || value > SOURCE_BUDGET[name])) {
    throw new Error('Source budgets must tighten known positive integer bounds');
  }
  return { ...SOURCE_BUDGET, ...overrides };
}

/* Hash fixed-size blocks rather than allocating an entire source input. Check
 * the open descriptor too: a file can grow between directory metadata and open.
 */
function inputDigest(file, limit) {
  const descriptor = fs.openSync(file, 'r');
  try {
    const before = fs.fstatSync(descriptor);
    if (!before.isFile() || before.size > limit) throw new Error('Source file byte bound exceeded');
    const block = Buffer.allocUnsafe(Math.min(64 * 1024, limit + 1));
    const hash = crypto.createHash('sha256');
    let bytes = 0;
    let count;
    while ((count = fs.readSync(descriptor, block, 0, Math.min(block.length, limit - bytes + 1), null)) > 0) {
      bytes += count;
      if (bytes > limit) throw new Error('Source file byte bound exceeded while hashing');
      hash.update(block.subarray(0, count));
    }
    const after = fs.fstatSync(descriptor);
    if (before.size !== after.size || before.mtimeMs !== after.mtimeMs) {
      throw new Error('Source input changed while hashing');
    }
    return { SHA256: hash.digest('hex'), bytes };
  } finally {
    fs.closeSync(descriptor);
  }
}

function sourceIdentity(job, roots) {
  const budget = sourceBudget(job);
  const entries = [];
  const visited = new Set();
  let bytes = 0;
  const visit = (rootName, relative, depth = 0) => {
    if (depth > budget.depth) throw new Error('Source directory depth bound exceeded');
    const logical = path.resolve(roots[rootName], relative);
    const key = rootName + '/' + path.relative(roots[rootName], logical).replaceAll(path.sep, '/');
    if (visited.has(key)) return;
    visited.add(key);
    // Empty directory trees also consume time and metadata, even with no files.
    if (visited.size > budget.files * 4 + 1) throw new Error('Source traversal entry bound exceeded');
    const target = ownedPath(roots[rootName], relative);
    const stat = fs.lstatSync(target);
    if (stat.isDirectory()) {
      const directory = fs.opendirSync(target);
      const children = [];
      try {
        let entry;
        while ((entry = directory.readSync()) !== null) {
          if (children.length >= budget.files) throw new Error('Source directory entry bound exceeded');
          children.push(entry.name);
        }
      } finally {
        directory.closeSync();
      }
      for (const name of children.sort()) visit(rootName, path.join(relative, name), depth + 1);
    } else if (stat.isFile()) {
      if (entries.length >= budget.files) throw new Error('Source file count bound exceeded');
      const result = inputDigest(target, Math.min(budget.fileBytes, budget.totalBytes - bytes));
      bytes += result.bytes;
      entries.push([key, result.SHA256]);
    } else {
      throw new Error('Inputs must be regular files or directories');
    }
  };
  for (const input of [...job.inputs, ...contractInputs(job)]) {
    if (!Object.hasOwn(roots, input.root)) throw new Error('Unknown input root');
    visit(input.root, input.path);
  }
  entries.sort((a, b) => a[0].localeCompare(b[0]));
  return digest(JSON.stringify(entries));
}

/* Negative controls need a declared failing phase and clean postconditions.
 * A bare exit 1 can also mean bad CLI flags, missing tools or an earlier crash.
 */
function validateRefusal(check) {
  if (!Number.isInteger(check.exitCode) || check.exitCode < 1 || check.exitCode > 255 ||
      typeof check.artifact !== 'string' || !check.artifact ||
      typeof check.failedPhase !== 'string' || !ID.test(check.failedPhase) ||
      !Array.isArray(check.phases) || check.phases.length === 0 || check.phases.length > 64 ||
      check.phases.some(name => typeof name !== 'string' || !ID.test(name)) ||
      new Set(check.phases).size !== check.phases.length || !check.phases.includes(check.failedPhase)) {
    throw new Error('Refusal evidence requires an exact phase order and exit code');
  }
  if (!check.postconditions || typeof check.postconditions !== 'object' ||
      Array.isArray(check.postconditions) || Object.keys(check.postconditions).length === 0 ||
      Object.keys(check.postconditions).length > 32 ||
      Object.entries(check.postconditions).some(([name, value]) => !/^[a-zA-Z][a-zA-Z0-9_]{0,63}$/.test(name) ||
        !(typeof value === 'boolean' || (Number.isSafeInteger(value) && value >= 0)))) {
    throw new Error('Refusal evidence requires explicit bounded postconditions');
  }
}

function validatePlan(plan) {
  if (plan.schema !== 1 || !Array.isArray(plan.jobs) || plan.jobs.length === 0) throw new Error('Invalid or empty qualification plan');
  const jobs = new Map();
  for (const job of plan.jobs) {
    if (typeof job.id !== 'string' || !ID.test(job.id) || jobs.has(job.id)) throw new Error('Invalid or duplicate job id');
    if (!['test', 'check', 'external'].includes(job.kind)) throw new Error('Unknown qualification kind');
    if (!Array.isArray(job.inputs) || job.inputs.length === 0) throw new Error('Every job needs source inputs');
    if (!Array.isArray(job.needs) || !Array.isArray(job.profiles)) throw new Error('Job dependencies and profiles must be explicit');
    if (job.command !== null && (!Array.isArray(job.command) || !job.command.length || job.command.some(x => typeof x !== 'string'))) throw new Error('Commands must be argv arrays, not shell text');
    if (job.command !== null && (!Array.isArray(job.checks) || !job.checks.length)) throw new Error('Executed jobs need evidence checks');
    if (job.kind === 'test' && job.command !== null && job.checks.every(x => x.type === 'exit')) throw new Error('Tests need structured results or TAP totals');
    if (!Number.isInteger(job.timeoutMs) || job.timeoutMs < 100 || job.timeoutMs > 12 * 60 * 60 * 1000) throw new Error('Invalid job timeout');
    sourceBudget(job);
    const expectedExit = job.expectedExitCode === undefined ? 0 : job.expectedExitCode;
    const refusals = (job.checks || []).filter(check => check.type === 'refusal');
    for (const check of refusals) validateRefusal(check);
    if (!Number.isInteger(expectedExit) || expectedExit < 0 || expectedExit > 255 ||
        (expectedExit !== 0 && (job.kind !== 'check' || job.command === null || refusals.length === 0)) ||
        refusals.some(check => expectedExit === 0 || check.exitCode !== expectedExit)) {
      throw new Error('Nonzero exit expectations require matching check-only refusal evidence');
    }
    for (const report of job.reports || []) {
      if (!/^[a-zA-Z0-9._-]+\.json$/.test(report)) throw new Error('Report names must be JSON basenames');
    }
    if (job.stdoutArtifact && !(job.reports || []).includes(job.stdoutArtifact)) throw new Error('Stdout evidence must be a declared report');
    jobs.set(job.id, job);
  }
  const order = [];
  const visiting = new Set();
  const visited = new Set();
  const visit = id => {
    if (!jobs.has(id)) throw new Error(`Unknown prerequisite: ${id}`);
    if (visiting.has(id)) throw new Error('Qualification dependency cycle');
    if (visited.has(id)) return;
    visiting.add(id);
    for (const dependency of jobs.get(id).needs) visit(dependency);
    visiting.delete(id);
    visited.add(id);
    order.push(id);
  };
  for (const id of jobs.keys()) visit(id);
  for (const id of plan.releaseJobs || []) if (!jobs.has(id)) throw new Error('Unknown release requirement');
  return { jobs, order };
}

/* Wait for close, not exit: descendants may still own output pipes after exit. */
function execute(argv, options) {
  return new Promise((resolve, reject) => {
    if (argv[0].endsWith('.cmd') || argv[0].endsWith('.bat')) return reject(new Error('Use the underlying executable; shell wrappers are not supported'));
    const child = spawn(argv[0], argv.slice(1), {
      cwd: options.cwd, env: options.env, shell: false, windowsHide: true,
      detached: process.platform !== 'win32', stdio: ['ignore', 'pipe', 'pipe'],
    });
    const fd = options.log ? fs.openSync(options.log, 'wx', 0o600) : null;
    const reportFd = options.stdoutArtifact ? fs.openSync(options.stdoutArtifact, 'wx', 0o600) : null;
    let reportBytes = 0;
    const streamHash = crypto.createHash('sha256');
    let bytes = 0;
    let written = 0;
    let tail = Buffer.alloc(0);
    let timedOut = false;
    let error;
    let killTimer;
    let closeTimer;
    const receive = chunk => {
      bytes += chunk.length;
      streamHash.update(chunk);
      const remaining = Math.max(0, LOG_PREFIX - written);
      if (fd !== null && remaining > 0) fs.writeSync(fd, chunk.subarray(0, remaining));
      written += Math.min(remaining, chunk.length);
      tail = Buffer.concat([tail, chunk]).subarray(-LOG_TAIL);
    };
    child.stdout.on('data', receive);
    child.stdout.on('data', chunk => {
      if (reportFd === null) return;
      reportBytes += chunk.length;
      if (reportBytes <= MAX_REPORT) fs.writeSync(reportFd, chunk);
      else {
        error = new Error('Stdout evidence exceeds the size limit'); child.kill();
      }
    });
    child.stderr.on('data', receive);
    child.on('error', failure => {
      error = failure;
    });
    const terminate = signal => {
      if (!Number.isInteger(child.pid)) return;
      if (process.platform === 'win32') {
        const killer = spawn('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' });
        killer.on('error', failure => {
          error ||= failure; child.kill();
        });
      } else {
        try {
          process.kill(-child.pid, signal);
        } catch (failure) {
          if (failure.code !== 'ESRCH') error ||= failure;
        }
      }
    };
    const timer = setTimeout(() => {
      timedOut = true;
      terminate('SIGTERM');
      killTimer = setTimeout(() => terminate('SIGKILL'), 1000);
      closeTimer = setTimeout(() => {
        child.stdout.destroy(); child.stderr.destroy(); child.kill('SIGKILL');
      }, 4000);
    }, options.timeoutMs);
    child.on('close', (code, signal) => {
      clearTimeout(timer); clearTimeout(killTimer); clearTimeout(closeTimer);
      if (fd !== null) {
        if (bytes > LOG_PREFIX) {
          fs.writeSync(fd, '\n[bounded log: omitted middle; final output follows]\n');
          fs.writeSync(fd, tail);
        }
        fs.closeSync(fd);
      }
      if (reportFd !== null) fs.closeSync(reportFd);
      resolve({ code, signal, timedOut, error: error?.message, bytes, truncated: bytes > LOG_PREFIX,
        streamSHA256: streamHash.digest('hex'), tail: tail.toString('utf8') });
    });
  });
}

function requireCases(actual, required = [], exact = false) {
  if (actual.some(name => typeof name !== 'string' || name.length === 0 || name.length > 4096)) throw new Error('Invalid test/route identifier');
  const names = new Set(actual);
  if (names.size !== actual.length) throw new Error('Duplicate test cases');
  for (const name of required) if (!names.has(name)) throw new Error(`Missing required test case: ${name}`);
  if (exact && actual.some(name => !required.includes(name))) throw new Error('Unexpected unregistered test or route');
}

function checkEvidence(check, generation, processResult, roots) {
  check = resolveContract(check, roots, ownedPath);
  if (check.type === 'exit') return;
  if (check.type === 'tap' && check.tapFormat === 'flat') {
    validateFlatTap(check, processResult.tail);
    return;
  }
  if (check.type === 'tap') {
    // The summary is at the end, so bounded logs cannot silently lose totals.
    const totals = {};
    for (const [, key, value] of processResult.tail.matchAll(/^# (tests|pass|fail|cancelled|skipped|todo) (\d+)\s*$/gm)) totals[key] = Number(value);
    if (!Number.isInteger(totals.tests) || totals.tests < (check.minTests || 1) || totals.pass !== totals.tests || ['fail', 'cancelled', 'skipped', 'todo'].some(key => totals[key] !== 0)) throw new Error('Incomplete, skipped or failed TAP suite');
    const names = [...processResult.tail.matchAll(/^ok \d+ - (.+)$/gm)].map(x => x[1]);
    requireCases(names, check.requiredCases, check.exactCases);
    return;
  }
  if (!(check.artifact && fs.existsSync(ownedPath(generation, check.artifact)))) throw new Error('Missing structured evidence');
  const report = readJson(ownedPath(generation, check.artifact));
  if (check.type === 'refusal') {
    validateRefusal(check);
    if (processResult.code !== check.exitCode || processResult.signal ||
        processResult.timedOut || processResult.error ||
        report.schema !== 1 || !Array.isArray(report.phases) ||
        report.phases.length !== check.phases.length) {
      throw new Error('Incomplete or unrelated refusal evidence');
    }
    const failingIndex = check.phases.indexOf(check.failedPhase);
    for (let index = 0; index < check.phases.length; index++) {
      const phase = report.phases[index];
      let status = 'not_run';
      if (index < failingIndex) {
        status = 'passed';
      } else if (index === failingIndex) {
        status = 'failed';
      }
      if (!phase || phase.id !== check.phases[index] || phase.status !== status ||
          (index <= failingIndex && phase.code !== (index === failingIndex ? check.exitCode : 0)) ||
          (index > failingIndex && ([phase.code, phase.startedAt, phase.finishedAt].some(value => value !== null && value !== undefined)))) {
        throw new Error('Refusal did not stop at the declared phase');
      }
    }
    const postconditions = report.postconditions;
    if (!postconditions || typeof postconditions !== 'object' || Array.isArray(postconditions) ||
        Object.keys(postconditions).length !== Object.keys(check.postconditions).length ||
        Object.entries(check.postconditions).some(([name, value]) =>
          !Object.hasOwn(postconditions, name) || postconditions[name] !== value)) {
      throw new Error('Refusal postconditions are missing or disagree');
    }
    return;
  }
  if (check.type === 'cases') {
    if (report.schema !== 1 || !Array.isArray(report.cases) || report.cases.length < (check.minTests || 1)) throw new Error('Empty or invalid case report');
    if (report.cases.some(x => x.status !== 'passed')) throw new Error('Failed, skipped or incomplete case evidence');
    requireCases(report.cases.map(x => x.id), check.requiredCases, check.exactCases);
    if (Array.isArray(report.inventory)) {
      const selected = report.inventory.filter(x => x.selected);
      requireCases(report.inventory.map(x => x.id));
      if (selected.length !== report.cases.length || selected.some(x => !report.cases.some(c => c.id === x.id))) throw new Error('Inventory and executed tests disagree');
      if (report.inventory.some(x => !x.selected && !x.exclusion)) throw new Error('Unexplained test exclusion');
    }
    if (check.requiredFiles) {
      const files = new Set((report.inventory || []).filter(x => x.selected === true).map(x => x.file));
      for (const file of check.requiredFiles) if (!files.has(file)) throw new Error('Required test file was not represented');
    }
    return;
  }
  if (check.type === 'vitest') {
    const cases = (report.testResults || []).flatMap(x => x.assertionResults || []);
    if (cases.length < (check.minTests || 1) || cases.length !== report.numTotalTests || report.numPassedTests !== cases.length || cases.some(x => x.status !== 'passed')) throw new Error('Incomplete or failed Vitest evidence');
    requireCases(cases.map(x => x.fullName), check.requiredCases, check.exactCases);
    return;
  }
  if (check.type === 'browser') {
    validateBrowserEvidence(check, report);
    return;
  }
  throw new Error(`Unknown evidence type: ${check.type}`);
}

function ensureState(state, roots) {
  for (const root of Object.values(roots)) if (inside(root, state)) throw new Error('Keep receipts outside source trees');
  // Reject redirected ancestors before creating anything below them.
  let ancestor = state;
  while (!fs.existsSync(ancestor)) ancestor = path.dirname(ancestor);
  if (fs.realpathSync(ancestor) !== path.resolve(ancestor)) throw new Error('State directory has a symlink ancestor');
  if (!fs.existsSync(state)) {
    fs.mkdirSync(state, { recursive: true, mode: 0o700 });
    fs.writeFileSync(path.join(state, 'owner'), MARKER, { flag: 'wx', mode: 0o600 });
  }
  if (fs.readFileSync(path.join(state, 'owner'), 'utf8') !== MARKER) throw new Error('Refusing an unowned state directory');
}

async function runPlan(plan, options) {
  const { jobs, order } = validatePlan(plan);
  const base = path.resolve(options.base || '.');
  const roots = Object.fromEntries(Object.entries(plan.roots).map(([name, value]) => [name, fs.realpathSync(path.resolve(base, value))]));
  const state = path.resolve(options.state);
  ensureState(state, roots);
  const lock = path.join(state, 'lock.json');
  const nonce = crypto.randomBytes(16).toString('hex');
  fs.writeFileSync(lock, JSON.stringify({ pid: process.pid, nonce, startedAt: new Date().toISOString() }), { flag: 'wx', mode: 0o600 });
  const results = [];
  const failures = [];
  let summary;
  try {
    const wanted = new Set();
    const add = id => {
      if (wanted.has(id)) return; wanted.add(id); for (const dependency of jobs.get(id).needs) add(dependency);
    };
    for (const job of jobs.values()) if (job.profiles.includes(options.profile)) add(job.id);
    if (wanted.size === 0) throw new Error('Profile contains no qualification jobs');
    for (const id of order.filter(x => wanted.has(x))) {
      const job = jobs.get(id);
      const dependencies = job.needs.map(x => results.find(result => result.id === x));
      if (dependencies.some(x => x.status !== 'passed')) {
        results.push({ id, status: 'blocked', reason: 'Prerequisite did not pass',
          blockedBy: dependencies.filter(x => x.status !== 'passed').map(x => x.id) });
        continue;
      }
      if (job.command === null) {
        results.push({ id, status: 'blocked', reason: job.reason || 'External proof is not configured' }); continue;
      }
      let generation;
      let completedProcess;
      let failureStage = 'inventory';
      let input;
      let inputAfter;
      try {
        if (!roots[job.root]) throw new Error('Unknown command root');
        // A stale suite name or conflicting contract must fail before a tool
        // probe or expensive child run. Recheck evidence afterwards as well;
        // the child must never be allowed to change its own coverage contract.
        for (const check of job.checks) resolveContract(check, roots, ownedPath);
        failureStage = 'source-before';
        input = sourceIdentity(job, roots);
        const env = { ...process.env, ...job.env };
        const context = Object.fromEntries((job.envKeys || []).map(key => [key, digest(env[key] || '')]));
        let toolIdentity = { node: process.version, platform: process.platform, arch: process.arch };
        if (job.toolProbe) {
          failureStage = 'tool-probe';
          const probe = await execute(job.toolProbe.map(x => x === '@node' ? process.execPath : x), { cwd: roots[job.root], env, timeoutMs: 15000 });
          if (probe.code !== 0 || probe.timedOut || probe.error) throw new Error('Tool identity probe failed');
          toolIdentity = { ...toolIdentity, probe: probe.streamSHA256 };
        }
        failureStage = 'planning';
        const key = digest(JSON.stringify({ runner: digest(fs.readFileSync(__filename)), contractValidator: digest(fs.readFileSync(require.resolve('./qualification-contract.cjs'))), job, input, context, toolIdentity, dependencies: dependencies.map(x => x.key) }));
        const jobDir = path.join(state, id);
        fs.mkdirSync(jobDir, { recursive: true, mode: 0o700 });
        const previous = fs.readdirSync(jobDir).filter(x => GENERATION.test(x)).sort().reverse();
        const cacheable = job.cache !== false && (job.command[0] === '@node' || Boolean(job.toolProbe));
        let reused;
        for (const name of previous.filter(x => x.startsWith(`${key}-`))) {
          const dir = ownedPath(jobDir, name);
          const receiptFile = path.join(dir, 'receipt.json');
          if (!fs.existsSync(receiptFile)) continue;
          const receipt = readJson(receiptFile);
          if (!cacheable || receipt.status !== 'passed' || receipt.key !== key) continue;
          try {
            for (const artifact of receipt.artifacts) if (digest(fs.readFileSync(ownedPath(dir, artifact.path))) !== artifact.sha256) throw new Error('Evidence changed');
            for (const check of job.checks) checkEvidence(check, dir, receipt.process, roots);
            reused = { ...receipt, reused: true };
            break;
          } catch { /* Invalid evidence is rerun, not repaired into a pass. */ }
        }
        if (reused) {
          results.push(reused); continue;
        }
        generation = ownedPath(jobDir, `${key}-${Date.now()}-${crypto.randomBytes(4).toString('hex')}`);
        fs.mkdirSync(generation, { mode: 0o700 });
        const substitute = value => {
          if (value === '@node') return process.execPath;
          if (value.startsWith('@report/')) {
            const name = value.slice(8);
            if (!(job.reports || []).includes(name)) throw new Error('Undeclared result artifact');
            return ownedPath(generation, name);
          }
          return value;
        };
        for (const [name, value] of Object.entries(job.env || {})) env[name] = substitute(value);
        failureStage = 'execute';
        const startedAt = new Date().toISOString();
        const result = completedProcess = await execute(job.command.map(substitute), { cwd: roots[job.root], env, timeoutMs: job.timeoutMs,
          log: path.join(generation, 'output.log'), stdoutArtifact: job.stdoutArtifact ? ownedPath(generation, job.stdoutArtifact) : undefined });
        // Failed children must not bypass the source guard. Negative controls
        // are only eligible when the input identity is still the one we ran.
        failureStage = 'source-after';
        inputAfter = sourceIdentity(job, roots);
        if (inputAfter !== input) throw Object.assign(new Error('Source changed during qualification'), { processResult: result });
        failureStage = 'process';
        const expectedExit = job.expectedExitCode === undefined ? 0 : job.expectedExitCode;
        if (result.error || result.code !== expectedExit || result.timedOut || result.signal) {
          throw Object.assign(new Error(result.timedOut ? 'Qualification timed out' :
            'Command failed (' + result.code + '): ' + (result.error || result.signal || 'Expected exit ' + expectedExit)),
          { processResult: result });
        }
        failureStage = 'evidence';
        for (const check of job.checks) checkEvidence(check, generation, result, roots);
        failureStage = 'artifacts';
        const artifacts = ['output.log', ...(job.reports || [])].map(file => ({ path: file, sha256: digest(fs.readFileSync(ownedPath(generation, file))) }));
        const receipt = { schema: 1, id, status: 'passed', key, input, inputAfter, startedAt, finishedAt: new Date().toISOString(), toolIdentity, artifacts, process: result, reused: false };
        writeJson(path.join(generation, 'receipt.json'), receipt);
        results.push(receipt);
      } catch (failure) {
        const receipt = { schema: 1, id, status: 'failed', reason: failure.message, failureStage, input, inputAfter, process: failure.processResult || completedProcess, finishedAt: new Date().toISOString() };
        if (generation) writeJson(path.join(generation, 'receipt.json'), receipt);
        results.push(receipt);
      }
      const jobDir = path.join(state, id);
      if (fs.existsSync(jobDir)) {
        const complete = fs.readdirSync(jobDir).filter(x => GENERATION.test(x) && fs.existsSync(path.join(jobDir, x, 'receipt.json')))
          .sort((a, b) => Number(b.split('-')[1]) - Number(a.split('-')[1]));
        // Only tool-owned, completed generations are pruned. No source/build copies.
        for (const name of complete.slice(2)) fs.rmSync(ownedPath(jobDir, name), { recursive: true });
      }
    }
    const passed = results.every(x => x.status === 'passed');
    const releaseReady = passed && Boolean(plan.releaseJobs?.length) && plan.releaseJobs.every(id => results.some(x => x.id === id && x.status === 'passed'));
    summary = { schema: 1, profile: options.profile, passed, releaseReady, results };
    writeJson(path.join(state, 'latest.json'), summary);
  } catch (failure) {
    failures.push(failure);
  }

  // A lost lease is a qualification failure, but must not replace an earlier
  // source/process failure or remove another runner's lock. Keep both causes.
  try {
    if (readJson(lock).nonce !== nonce) throw new Error('Qualification lock ownership changed');
    fs.unlinkSync(lock);
  } catch (failure) {
    failures.push(failure);
    if (summary) {
      summary.passed = false;
      summary.releaseReady = false;
      summary.cleanupFailure = failure.message;
      try {
        writeJson(path.join(state, 'latest.json'), summary);
      } catch (reportFailure) {
        failures.push(reportFailure);
      }
    }
  }
  if (failures.length === 1) throw failures[0];
  if (failures.length > 1) {
    throw new AggregateError(failures, failures[0].message, { cause: failures[0] });
  }
  return summary;
}

/* Full diagnostics remain in receipts/logs; the CLI need not replay their tail. */
function publicSummary(summary) {
  return { ...summary, results: summary.results.map(result => ({
    ...result, process: result.process ? {
      code: result.process.code, signal: result.process.signal,
      timedOut: result.process.timedOut, error: result.process.error,
      bytes: result.process.bytes, truncated: result.process.truncated,
      streamSHA256: result.process.streamSHA256,
    } : undefined,
  })) };
}

if (require.main === module) {
  const args = process.argv.slice(2);
  const option = name => {
    const at = args.indexOf(name); return at < 0 ? undefined : args[at + 1];
  };
  const manifest = option('--manifest');
  if (!manifest) {
    console.error('usage: node qualification-runner.cjs --manifest PLAN --profile PROFILE [--state DIRECTORY]'); process.exitCode = 2;
  } else {
    const file = path.resolve(manifest);
    const state = option('--state') || path.join(os.homedir(), '.codex', 'state', 'qualification', digest(file).slice(0, 16));
    runPlan(readJson(file), { base: path.dirname(file), state, profile: option('--profile') || 'infrastructure' })
      .then(result => {
        process.stdout.write(JSON.stringify(publicSummary(result), null, 2) + '\n'); process.exitCode = result.passed ? 0 : 1;
      })
      .catch(failure => {
        console.error(failure.message); process.exitCode = 1;
      });
  }
}

module.exports = { runPlan, validatePlan, checkEvidence, sourceIdentity, ownedPath, publicSummary };
/* end of qualification-runner.cjs */
