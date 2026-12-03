/*
 * Project: Unfathomably qualification tooling
 * File: qualification-cohort.cjs
 * Purpose: Combine explicitly independent checks before starting a test runtime.
 * Responsibilities: Exact coverage, source pins, compatible execution and attribution.
 * Does not infer test independence, close audit rows, deploy or waive release gates.
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { validatePlan, ownedPath, runPlan, publicSummary } = require('./qualification-runner.cjs');
const { contractInputs, resolveContract } = require('./qualification-contract.cjs');

const ID = /^[a-z][a-z0-9._-]{0,63}$/;
const SHA256 = /^[a-f0-9]{64}$/;
// Bound manifests and source hashing without making repository/build copies.
const MAX_DOCUMENT = 2 * 1024 * 1024;
const MAX_JOBS = 1024;
const MAX_ITEMS = 10000;
const MAX_OWNER_BYTES = 8 * 1024 * 1024;
const MAX_SOURCE_BYTES = 64 * 1024 * 1024;
const MAX_TIMEOUT = 12 * 60 * 60 * 1000;
const hash = value => crypto.createHash('sha256').update(value).digest('hex');

function stable(value) {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.keys(value).sort().map(key => [key, stable(value[key])]));
  }
  return value;
}

function identity(value) {
  return hash(JSON.stringify(stable(value)));
}

function filePath(value) {
  if (typeof value !== 'string' || value.length > 4096 ||
      !/^[a-zA-Z0-9._/-]+$/.test(value) || value.startsWith('/') || value.startsWith('-') ||
      value.split('/').some(part => part === '' || part === '.' || part === '..')) {
    throw new Error('Expected a normalized, literal source-file path');
  }
  return value;
}

function names(values, label) {
  if (!Array.isArray(values) || values.length === 0 || values.length > MAX_ITEMS ||
      values.some(value => typeof value !== 'string' || value.length === 0 ||
        value.length > 4096 || (value.includes('\0') || value.includes('\r') || value.includes('\n'))) ||
      new Set(values).size !== values.length) {
    throw new Error('Invalid or duplicate ' + label);
  }
  return values;
}

function sourcePin(pin, roots) {
  if (!pin || !Object.hasOwn(roots, pin.root) || !ID.test(pin.root)) {
    throw new Error('Unknown source-pin root');
  }
  const fields = [pin.SHA256, pin.CurrentSHA256].filter(value => value !== undefined);
  if (!fields.length || fields.some(value => typeof value !== 'string' || !SHA256.test(value)) ||
      fields.some(value => value !== fields[0])) {
    throw new Error('Source pins require an unambiguous SHA256 or CurrentSHA256');
  }
  return { root: pin.root, path: filePath(pin.path), SHA256: fields[0] };
}

function inputKey(input) {
  return input.root + '/' + input.path;
}

/* Resolve inventories independently of child output; never learn expected cases
 * from a test report. Inventory files remain inputs after their checks are merged.
 */
function prepareJob(job, roots, resolved) {
  const batch = job.batch;
  if (!batch || typeof batch !== 'object' || Array.isArray(batch) ||
      !ID.test(batch.family) || batch.independent !== true ||
      !['env-files', 'argv-files'].includes(batch.mode)) {
    throw new Error('Batching requires an explicit independent family and file mode');
  }
  if (job.kind !== 'test' || job.command === null || job.checks.length !== 1) {
    throw new Error('Only configured single-contract test jobs can be batched');
  }
  const check = resolved || job.checks[0];
  if (job.checks[0].inventory && !resolved) throw new Error('Coverage inventory must be resolved before batching');
  if (!['cases', 'tap', 'vitest'].includes(check.type) ||
      check.exactCases !== true) throw new Error('Batch checks require exact structured coverage');
  const cases = names(check.requiredCases, 'required cases');
  if (check.minTests !== undefined && (!Number.isInteger(check.minTests) ||
      check.minTests < 1 || check.minTests > cases.length)) {
    throw new Error('Test minimum conflicts with exact coverage');
  }
  const files = names(batch.files, 'test files').map(filePath);
  if (check.type === 'cases' && identity([...(check.requiredFiles || [])].sort()) !== identity([...files].sort())) {
    throw new Error('Structured coverage must bind every selected test file');
  }
  if (!Array.isArray(batch.pins) || batch.pins.length === 0 || batch.pins.length > MAX_ITEMS) {
    throw new Error('Every batch requires bounded source pins');
  }
  const pins = batch.pins.map(pin => sourcePin(pin, roots));
  const pinMap = new Map();
  for (const pin of pins) {
    if (pinMap.has(inputKey(pin))) throw new Error('Duplicate source pin');
    pinMap.set(inputKey(pin), pin);
  }
  const inputs = [...job.inputs, ...contractInputs(job)].map(input => {
    if (!input || !Object.hasOwn(roots, input.root)) throw new Error('Unknown input root');
    const normalized = { root: input.root, path: filePath(input.path) };
    if (!pinMap.has(inputKey(normalized))) throw new Error('Unpinned batch input: ' + inputKey(normalized));
    return normalized;
  });
  for (const file of files) {
    if (!inputs.some(input => input.root === job.root && input.path === file)) {
      throw new Error('Selected test file is not a pinned command-root input');
    }
  }
  if (pins.some(pin => !inputs.some(input => inputKey(input) === inputKey(pin)))) {
    throw new Error('Source pin is not a declared batch input');
  }

  const env = { ...(job.env || {}) };
  let command = [...job.command];
  if (batch.mode === 'env-files') {
    if (typeof batch.fileEnv !== 'string' || !/^[A-Z][A-Z0-9_]{0,127}$/.test(batch.fileEnv)) {
      throw new Error('Invalid test-file environment selector');
    }
    let selected;
    try {
      selected = JSON.parse(env[batch.fileEnv]);
    } catch {
      throw new Error('Test-file selector is not JSON');
    }
    if (identity(selected) !== identity(files)) throw new Error('Environment selector and declared files disagree');
    delete env[batch.fileEnv];
  } else {
    if (batch.fileEnv !== undefined) throw new Error('Argument batches must not declare an environment selector');
    if (command.length <= files.length ||
        identity(command.slice(-files.length)) !== identity(files)) {
      throw new Error('Argument batch must end in its exact declared file list');
    }
    command = command.slice(0, -files.length);
  }
  const fixedCheck = { ...check };
  for (const field of ['inventory', 'requiredCases', 'requiredFiles', 'minTests']) delete fixedCheck[field];
  const template = { ...job, command, env, checks: [fixedCheck],
    needs: [...job.needs].sort(), profiles: [...job.profiles].sort() };
  for (const field of ['id', 'batch', 'inputs', 'timeoutMs']) delete template[field];
  const key = identity({ family: batch.family, mode: batch.mode, fileEnv: batch.fileEnv, template });
  return { job, batch, check, cases, files, pins, inputs, key };
}

/* A batch is opt-in. Different commands, tool probes, credentials, profiles,
 * prerequisites or policies remain separate even when a family label matches.
 */
function assemblePlan(plan, resolvedChecks = {}) {
  if (!plan || !plan.roots || typeof plan.roots !== 'object' || Array.isArray(plan.roots) ||
      Object.entries(plan.roots).some(([key, value]) => !ID.test(key) || typeof value !== 'string' || !value) ||
      !Array.isArray(plan.jobs) || plan.jobs.length > MAX_JOBS) throw new Error('Invalid cohort roots or job bound');
  validatePlan(plan);
  const groups = new Map();
  const pins = new Map();
  for (const job of plan.jobs.filter(item => item.batch !== undefined)) {
    const prepared = prepareJob(job, plan.roots, resolvedChecks[job.id]);
    if (!groups.has(prepared.key)) groups.set(prepared.key, []);
    groups.get(prepared.key).push(prepared);
    for (const pin of prepared.pins) {
      const previous = pins.get(inputKey(pin));
      if (previous && previous.SHA256 !== pin.SHA256) throw new Error('Conflicting source versions: ' + inputKey(pin));
      pins.set(inputKey(pin), pin);
    }
  }
  const jobs = plan.jobs.filter(job => job.batch === undefined).map(job => structuredClone(job));
  const coverage = [];
  const cohorts = [];
  const aliases = new Map(jobs.map(job => [job.id, job.id]));
  const originalIds = new Set(plan.jobs.map(job => job.id));
  let requestedCaseSlots = 0;
  let executedCaseSlots = 0;
  for (const [key, members] of groups) {
    const first = members[0];
    const id = members.length === 1 ? first.job.id : 'cohort-' + key.slice(0, 20);
    if (members.length > 1 && originalIds.has(id)) throw new Error('Cohort job identity collision');
    const files = [...new Set(members.flatMap(member => member.files))].sort();
    const cases = new Map();
    const inputs = new Map();
    const timeoutMs = members.reduce((total, member) => total + member.job.timeoutMs, 0);
    if (timeoutMs > MAX_TIMEOUT) throw new Error('Combined cohort exceeds the runtime budget');
    for (const member of members) {
      const owner = identity([...member.files].sort());
      for (const name of member.cases) {
        if (cases.has(name) && cases.get(name) !== owner) {
          throw new Error('Overlapping case identity has different file ownership');
        }
        cases.set(name, owner);
      }
      for (const input of member.inputs) inputs.set(inputKey(input), input);
      aliases.set(member.job.id, id);
      requestedCaseSlots += member.cases.length;
      coverage.push({ job: member.job.id, cohort: id, family: member.batch.family,
        requiredCases: [...member.cases], requiredFiles: [...member.files], state: 'not_run' });
    }
    const requiredCases = [...cases.keys()].sort();
    executedCaseSlots += requiredCases.length;
    const check = { ...first.check, requiredCases, minTests: requiredCases.length, exactCases: true };
    delete check.inventory;
    if (check.type === 'cases') check.requiredFiles = files;
    const merged = { ...structuredClone(first.job), id, timeoutMs,
      inputs: [...inputs.values()].sort((a, b) => inputKey(a).localeCompare(inputKey(b))), checks: [check] };
    delete merged.batch;
    if (first.batch.mode === 'env-files') {
      merged.env[first.batch.fileEnv] = JSON.stringify(files);
    } else {
      merged.command = first.job.command.slice(0, -first.files.length).concat(files);
    }
    jobs.push(merged);
    cohorts.push({ id, jobs: members.map(member => member.job.id), files, cases: requiredCases });
  }
  for (const job of jobs) {
    job.needs = [...new Set(job.needs.map(id => aliases.get(id)))];
    if (job.needs.includes(job.id)) throw new Error('Batching cannot remove a prerequisite boundary');
  }
  const combined = { ...structuredClone(plan), jobs,
    releaseJobs: [...new Set((plan.releaseJobs || []).map(id => aliases.get(id)))] };
  validatePlan(combined);
  const payload = { schema: 1, kind: 'unfathomably-cohort-plan', state: 'planned',
    plan: combined, pins: [...pins.values()].sort((a, b) => inputKey(a).localeCompare(inputKey(b))),
    coverage, cohorts, stats: { jobsBefore: plan.jobs.length, jobsAfter: jobs.length,
      processesSaved: plan.jobs.length - jobs.length, requestedCaseSlots, executedCaseSlots,
      repeatedCaseSlotsSaved: requestedCaseSlots - executedCaseSlots,
      distinctCaseIds: new Set(coverage.flatMap(item => item.requiredCases)).size },
    deploymentPerformed: false, overallGoalComplete: false };
  return { ...payload, bundleSHA256: identity(payload) };
}

function verifyBundle(bundle) {
  if (!bundle || bundle.schema !== 1 || bundle.kind !== 'unfathomably-cohort-plan' ||
      bundle.state !== 'planned') throw new Error('Not a planned cohort bundle');
  const { bundleSHA256, ...payload } = bundle;
  if (typeof bundleSHA256 !== 'string' || !SHA256.test(bundleSHA256) ||
      identity(payload) !== bundleSHA256) throw new Error('Cohort bundle identity changed');
  validatePlan(bundle.plan);
}

function rootsFor(plan, base) {
  return Object.fromEntries(Object.entries(plan.roots).map(([key, value]) => {
    const requested = path.resolve(base, value);
    const actual = fs.realpathSync(requested);
    const normalize = item => process.platform === 'win32' ? item.toLowerCase() : item;
    if (normalize(actual) !== normalize(requested)) throw new Error('Source-root redirection is not supported');
    return [key, actual];
  }));
}

/* Pins are a trusted local planning witness, not a cryptographic attestation.
 * Check them around the entire runner, including cached job evidence.
 */
function verifySourcePins(bundle, roots) {
  verifyBundle(bundle);
  let total = 0;
  for (const item of bundle.pins) {
    const pin = sourcePin(item, roots);
    const file = ownedPath(roots[pin.root], pin.path);
    const stat = fs.lstatSync(file);
    total += stat.size;
    if (!stat.isFile() || stat.size > MAX_OWNER_BYTES || total > MAX_SOURCE_BYTES) {
      throw new Error('Source pin is not a bounded regular file');
    }
    if (hash(fs.readFileSync(file)) !== pin.SHA256) throw new Error('Source pin changed: ' + inputKey(pin));
  }
}

async function runBundle(bundle, options) {
  const roots = rootsFor(bundle.plan, path.resolve(options.base || '.'));
  verifySourcePins(bundle, roots);
  const summary = await runPlan(bundle.plan, options);
  verifySourcePins(bundle, roots);
  const cohortCoverage = bundle.coverage.map(item => {
    const result = summary.results.find(row => row.id === item.cohort);
    return { ...item, state: result ? result.status : 'not_run',
      receiptKey: result?.key, sourceIdentity: result?.input, reused: result?.reused === true };
  });
  return { ...summary, bundleSHA256: bundle.bundleSHA256, planningStats: bundle.stats,
    cohortCoverage, deploymentPerformed: false, overallGoalComplete: false };
}

function readDocument(file) {
  if (!path.isAbsolute(file)) throw new Error('Manifest and bundle paths must be absolute');
  const stat = fs.lstatSync(file);
  if (!stat.isFile() || stat.isSymbolicLink() || stat.size > MAX_DOCUMENT) throw new Error('Invalid bounded manifest');
  return JSON.parse(fs.readFileSync(file, 'utf8'));
}

function writeBundle(file, bundle, roots) {
  if (!path.isAbsolute(file)) throw new Error('Bundle output must be absolute');
  const parent = fs.realpathSync(path.dirname(file));
  const target = path.join(parent, path.basename(file));
  for (const root of Object.values(roots)) {
    const relative = path.relative(root, target);
    if (relative === '' || (!relative.startsWith('..' + path.sep) && relative !== '..' && !path.isAbsolute(relative))) {
      throw new Error('Keep cohort artifacts outside source roots');
    }
  }
  const text = JSON.stringify(bundle, null, 2) + '\n';
  if (Buffer.byteLength(text) > MAX_DOCUMENT) throw new Error('Cohort bundle exceeds its size limit');
  // Exclusive creation is intentional: interrupted/older plans cannot be replaced.
  fs.writeFileSync(target, text, { flag: 'wx', mode: 0o600 });
}

function parseArguments(argv) {
  const mode = argv[0];
  let allowed = [];
  if (mode === 'plan') {
    allowed = ['--manifest', '--output', '--base'];
  } else if (mode === 'run') {
    allowed = ['--bundle', '--profile', '--state', '--base'];
  }
  if (!allowed.length) throw new Error('Expected plan or run mode');
  const options = {};
  for (let i = 1; i < argv.length; i += 2) {
    const name = argv[i];
    if (!allowed.includes(name) || Object.hasOwn(options, name) ||
        typeof argv[i + 1] !== 'string' || !argv[i + 1] || argv[i + 1].startsWith('--')) {
      throw new Error('Invalid, duplicate or incomplete cohort argument');
    }
    options[name] = argv[i + 1];
  }
  const required = mode === 'plan' ? ['--manifest', '--output'] : ['--bundle', '--profile', '--state'];
  if (required.some(name => !options[name])) throw new Error('Missing cohort argument');
  return { mode, options };
}

async function main(argv) {
  const { mode, options } = parseArguments(argv);
  if (mode === 'plan') {
    const plan = readDocument(options['--manifest']);
    const base = path.resolve(options['--base'] || path.dirname(options['--manifest']));
    const roots = rootsFor(plan, base);
    const resolved = Object.fromEntries(plan.jobs.filter(job => job.batch !== undefined).map(job => {
      if (!job.checks || job.checks.length !== 1) throw new Error('Batch requires one exact coverage contract');
      return [job.id, resolveContract(job.checks[0], roots, ownedPath)];
    }));
    const bundle = assemblePlan({ ...plan, roots }, resolved);
    verifySourcePins(bundle, roots);
    writeBundle(options['--output'], bundle, roots);
    return { state: 'planned', bundleSHA256: bundle.bundleSHA256, ...bundle.stats,
      deploymentPerformed: false, overallGoalComplete: false };
  }
  const bundle = readDocument(options['--bundle']);
  const result = await runBundle(bundle, { profile: options['--profile'],
    state: options['--state'], base: options['--base'] || path.dirname(options['--bundle']) });
  return publicSummary(result);
}

if (require.main === module) {
  main(process.argv.slice(2)).then(result => {
    process.stdout.write(JSON.stringify(result, null, 2) + '\n');
    if (result.passed === false) process.exitCode = 1;
  }).catch(failure => {
    console.error(failure.message); process.exitCode = 1;
  });
}

module.exports = { assemblePlan, verifyBundle, verifySourcePins, runBundle, parseArguments, main };
/* end of qualification-cohort.cjs */
