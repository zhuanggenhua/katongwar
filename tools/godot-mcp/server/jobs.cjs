'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { spawn } = require('node:child_process');
const { setTimeout: wait } = require('node:timers/promises');
const { engine, ensure, hash, canonical, sameRoot, failure, profile, projectKey } = require('./project.cjs');

function alive(pid) {
  if (!pid) return false;
  try { process.kill(pid, 0); return true; }
  catch (e) { return e.code !== 'ESRCH'; }
}

// SQLite serializes admissions across all stdio servers using this user's temporary directory.
class Ledger {
  constructor() {
    this.dir = path.join(fs.realpathSync.native(os.tmpdir()), 'godot-projects-mcp-v1');
    fs.mkdirSync(this.dir, { recursive: true, mode: 0o700 });
    canonical(this.dir);
    const { DatabaseSync } = require('node:sqlite');
    const dbFile = path.join(this.dir, 'jobs.sqlite');
    if (fs.existsSync(dbFile)) canonical(dbFile);
    this.db = new DatabaseSync(dbFile);
    this.db.exec(
      'PRAGMA busy_timeout=3000;' +
      'CREATE TABLE IF NOT EXISTS jobs (' +
      'id TEXT PRIMARY KEY, root TEXT, request TEXT, digest TEXT, owner INTEGER, ' +
      'started INTEGER, terminal INTEGER DEFAULT 0, cancel INTEGER DEFAULT 0, snapshot TEXT, UNIQUE(root, request));' +
      'CREATE UNIQUE INDEX IF NOT EXISTS exclusive_job ON jobs(root) WHERE terminal=0;'
    );
  }
  update(job, terminal = false) {
    this.db.prepare('UPDATE jobs SET terminal=?, snapshot=? WHERE id=? AND terminal=0')
      .run(Number(terminal), JSON.stringify(job), job.jobId);
    return job;
  }
  status(key, jobId) {
    const row = this.db.prepare('SELECT * FROM jobs WHERE id=? AND root=?').get(jobId, key);
    ensure(row, 'JOB_NOT_FOUND');
    const job = JSON.parse(row.snapshot);
    if (!row.terminal && !alive(row.owner)) {
      // A crash cannot establish the result. Never adopt or kill an unowned process.
      if (alive(job.pid)) return { ...job, state: 'orphaned', ok: false, error: 'OWNER_LOST' };
      return this.update({ ...job, state: 'interrupted', ok: false, error: 'OWNER_LOST' }, true);
    }
    if (!row.terminal) job.elapsedMs = Date.now() - row.started;
    return job;
  }
  active(key) {
    const row = this.db.prepare('SELECT id FROM jobs WHERE root=? AND terminal=0').get(key);
    if (!row) return;
    const job = this.status(key, row.id);
    if (job.state !== 'interrupted') return job;
  }
  existing(key, request, digest) {
    const row = this.db.prepare('SELECT * FROM jobs WHERE root=? AND request=?').get(key, request);
    if (!row) return;
    ensure(row.digest === digest, 'REQUEST_CONFLICT');
    return this.status(key, row.id);
  }
  expire() {
    // Only purge logs created for known terminal jobs. The DB snapshot is never used as a path.
    const rows = this.db.prepare('SELECT id FROM jobs WHERE terminal=1 AND started<? LIMIT 64')
      .all(Date.now() - 86400000);
    for (const { id } of rows) {
      if (!/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/.test(id)) continue;
      const file = path.join(this.dir, id + '.log');
      const info = fs.lstatSync(file, { throwIfNoEntry: false });
      if (info) {
        if (!info.isFile() || info.nlink !== 1) continue;
        try { fs.unlinkSync(file); } catch (e) {
          console.error('Log cleanup deferred:', e.message);
          continue;
        }
      }
      this.db.prepare('DELETE FROM jobs WHERE id=? AND terminal=1').run(id);
    }
  }
  admit(key, digest, job) {
    const db = this.db;
    db.exec('BEGIN IMMEDIATE');
    try {
      this.expire();
      const previous = this.existing(key, job.requestId, digest);
      if (previous) {
        db.exec('COMMIT');
        return previous;
      }
      const busy = this.active(key);
      ensure(!busy, 'BUSY', busy?.jobId);
      db.prepare('INSERT INTO jobs(id,root,request,digest,owner,started,snapshot) VALUES (?,?,?,?,?,?,?)')
        .run(job.jobId, key, job.requestId, digest, process.pid, job.started, JSON.stringify(job));
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
    db.exec('COMMIT');
  }
  cancel(key, id) {
    this.db.prepare('UPDATE jobs SET cancel=1 WHERE root=? AND id=? AND terminal=0').run(key, id);
    return this.status(key, id);
  }
  cancelled(job) {
    return this.db.prepare('SELECT cancel FROM jobs WHERE id=?').get(job.jobId)?.cancel;
  }
}

function summarize(text, code, p, action) {
  const lines = text.split(/\r?\n/);
  const warnings = lines.filter(line => /SCRIPT ERROR:|ERROR:|WARNING:|Leaked instance/.test(line));
  const matches = lines.filter(line => line.startsWith('CHECK_RESULT '));
  let result;
  if (matches.length === 1 && matches[0].length <= 65536) {
    try { result = JSON.parse(matches[0].slice(13)); } catch { /* rejected below */ }
  }
  const valid = result && sameRoot(result.project, p.root) && (result.scene ?? result.main) === action.scene &&
    (result.main === undefined || result.main === p.main) &&
    result.action === action.name &&
    ['ok', 'passed'].every(k => result[k] === undefined || result[k] === true);
  const error = code !== 0 ? 'ENGINE_EXIT' : warnings.length ? 'DIAGNOSTICS' : !valid ? 'INVALID_RESULT' : undefined;
  return { ok: !error, code, error, result: valid ? result : undefined,
    diagnostics: warnings.slice(0, 8).map(line => line.slice(0, 400)), diagnosticCount: warnings.length,
    truncated: warnings.length > 8 };
}

class Jobs {
  constructor(cfg) {
    this.cfg = cfg;
    this.pending = new Map();
    this.running = new Map();
    this.stopping = false;
  }
  get ledger() { return this.store ??= new Ledger(); }

  async preview(p, name) {
    const action = p.actions.find(a => a.name === name);
    ensure(action, 'ACTION_MISMATCH');
    const version = await engine(this.cfg);
    for (const [ticket, plan] of this.pending) if (plan.expires <= Date.now()) this.pending.delete(ticket);
    ensure(this.pending.size < 256, 'TOO_MANY_PREVIEWS');
    const ticket = randomUUID();
    this.pending.set(ticket, { fingerprint: p.fingerprint, name, version, expires: Date.now() + 90000 });
    return { project: p.id, path: p.root, main: p.main, scene: action.scene, action: name, description: action.description,
      script: p.base + action.script, dependencies: action.dependencies,
      fingerprint: p.fingerprint, mode: 'headless', editorWrites: false,
      engine: version, ticket, expiresIn: 90 };
  }

  async check({ project, action, ticket, async: background, requestId = randomUUID(), timeoutMs = 35000 }) {
    const key = projectKey(this.cfg, project);
    const digest = hash(JSON.stringify([project, action, ticket, timeoutMs]));
    const previous = this.ledger.existing(key, requestId, digest);
    if (previous) return { ...previous, deduplicated: true };
    const plan = this.pending.get(ticket);
    ensure(plan && plan.name === action, 'STALE_OR_WRONG_PROJECT');
    const version = await engine(this.cfg);
    const p = profile(this.cfg, project);
    const concurrent = this.ledger.existing(key, requestId, digest);
    if (concurrent) return { ...concurrent, deduplicated: true };
    ensure(!this.stopping && this.pending.has(ticket) && plan.fingerprint === p.fingerprint &&
      plan.version === version && plan.expires > Date.now(), 'STALE_OR_WRONG_PROJECT');
    const jobId = randomUUID();
    const job = { project, action, requestId, jobId, state: 'running', started: Date.now(), timeoutMs,
      engine: version, fingerprint: p.fingerprint, log: path.join(this.ledger.dir, jobId + '.log') };
    const duplicate = this.ledger.admit(key, digest, job);
    if (duplicate) return { ...duplicate, deduplicated: true };
    this.pending.delete(ticket);
    const task = this.execute(job, p, p.actions.find(a => a.name === action));
    this.running.set(jobId, task);
    task.finally(() => this.running.delete(jobId)).catch(e => console.error(e.message));
    return background ? { ...job } : task;
  }

  async execute(job, p, action) {
    const start = performance.now();
    let child, timer, cause, spawnError, done;
    const stop = reason => {
      cause ??= reason;
      if (child && child.exitCode === null && !child.killed) child.kill('SIGKILL');
    };
    try {
      const args = ['--headless', '--path', p.root, '--script', p.base + action.script, '--fixed-fps', '60',
        '--quit-after', '700', '--log-file', job.log, '--', '--no-mcp'];
      child = spawn(this.cfg.godot, args, { cwd: p.root, windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] });
      done = new Promise(resolve => {
        child.on('error', e => { spawnError = e; });
        child.once('close', resolve);
      });
      job.pid = child.pid;
      let stdout = '', stderr = '', tail = '';
      const append = (chunk, out) => {
        if (cause) return;
        if (out) stdout += chunk;
        else stderr += chunk;
        if (stdout.length + stderr.length > 4000000) return stop('OUTPUT_LIMIT');
        if (out) {
          const lines = (tail + chunk).split(/\r?\n/);
          tail = lines.pop();
          for (const line of lines) {
            if (!line.startsWith('CHECK_PROGRESS ') || line.length > 1024) continue;
            try { job.progress = JSON.parse(line.slice(15)); } catch { continue; }
            try { this.ledger.update(job); }
            catch (e) { spawnError = e; stop('LEDGER_ERROR'); }
          }
        }
      };
      child.stdout.setEncoding('utf8').on('data', chunk => append(chunk, true));
      child.stderr.setEncoding('utf8').on('data', chunk => append(chunk, false));
      this.ledger.update(job);
      timer = setInterval(() => {
        try {
          if (this.stopping || this.ledger.cancelled(job)) stop('CANCELLED');
          else if (performance.now() - start >= job.timeoutMs) stop('TIMEOUT');
        } catch (e) { spawnError = e; stop('LEDGER_ERROR'); }
      }, 75);
      const code = await done;
      if (spawnError) throw spawnError;
      if (performance.now() - start >= job.timeoutMs) cause ??= 'TIMEOUT';
      const report = summarize(stdout + '\n' + stderr, code, p, action);
      if (cause) Object.assign(report, { ok: false, error: cause, result: undefined });
      Object.assign(job, report);
      job.state = cause === 'CANCELLED' ? 'cancelled' : cause === 'TIMEOUT' ? 'timed_out' : report.ok ? 'succeeded' : 'failed';
    } catch (e) {
      stop('RUN_FAILED');
      await done;
      Object.assign(job, { state: 'failed' }, failure(e, cause));
    } finally {
      clearInterval(timer);
    }
    job.elapsedMs = Math.round(performance.now() - start);
    return this.ledger.update(job, true);
  }

  async cancel(key, id) {
    let job = this.ledger.cancel(key, id);
    for (let i = 0; i < 40 && job.state === 'running'; i++) {
      await wait(50);
      job = this.ledger.status(key, id);
    }
    return { ...job, cancelRequested: true };
  }

  shutdown() {
    this.stopping = true;
    return Promise.allSettled(this.running.values());
  }
}

module.exports = { Jobs, summarize };
