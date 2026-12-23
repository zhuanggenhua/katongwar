'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const run = require('node:util').promisify(require('node:child_process').execFile);

const hash = value => createHash('sha256').update(value).digest('hex');
const identity = file => process.platform === 'win32' ? file.toLowerCase() : file;
function ensure(ok, error, message = error) {
  if (!ok) throw Object.assign(new Error(message), { reason: error });
}
function failure(e, fallback = 'INTERNAL_ERROR') {
  return { ok: false, error: e.reason || fallback, message: String(e.message).slice(0, 350) };
}
function canonical(file) {
  ensure(typeof file === 'string' && path.isAbsolute(file), 'INVALID_PATH');
  const absolute = path.resolve(file);
  ensure(fs.existsSync(absolute), 'NOT_FOUND', absolute);
  const real = fs.realpathSync.native(absolute);
  ensure(identity(real) === identity(absolute), 'REDIRECTED_PATH', absolute);
  return real;
}
function sameRoot(file, root) {
  try { return identity(canonical(file)) === identity(root); } catch { return false; }
}
function resource(root, uri) {
  ensure(typeof uri === 'string' && uri.startsWith('res://'), 'INVALID_PATH');
  const parts = uri.slice(6).split('/');
  for (const segment of parts) {
    ensure(segment && !segment.startsWith('.') && !/[. ]$|[\\:*?"<>|\x00-\x1f]/.test(segment), 'INVALID_PATH', uri);
  }
  const file = canonical(path.join(root, ...parts));
  ensure(fs.statSync(file).isFile(), 'INVALID_PATH', uri);
  return file;
}
function read(file, limit = 16 * 1024 * 1024) {
  ensure(fs.statSync(file).size <= limit, 'FILE_TOO_LARGE', file);
  return fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '');
}
function json(file) {
  try { return JSON.parse(read(canonical(file), 256 * 1024)); }
  catch (e) { if (e instanceof SyntaxError) ensure(false, 'INVALID_JSON', file); throw e; }
}
function configuration(file) {
  const cfg = json(file);
  const ids = Object.keys(cfg.projects || {});
  ensure(ids.length && ids.every(id => /^[a-z][a-z0-9_-]{0,63}$/.test(id)), 'INVALID_PROJECTS');
  ensure(ids.every(id => path.isAbsolute(cfg.projects[id].path)), 'INVALID_PATH');
  const paths = ids.map(id => identity(path.resolve(cfg.projects[id].path)));
  ensure(new Set(paths).size === paths.length, 'DUPLICATE_PROJECT');
  // Godot's Windows console wrapper launches another executable. Own the actual process.
  cfg.godot = cfg.godot.replace(/_console\.exe$/i, '.exe');
  cfg.version ??= '4.7.2';
  return cfg;
}
const projectKey = (cfg, id) => hash(identity(path.resolve(cfg.projects[id].path)));

function profile(cfg, id) {
  const { path: directory, main } = cfg.projects[id];
  const root = canonical(directory);
  const source = read(resource(root, 'res://project.godot'));
  ensure(!fs.existsSync(path.join(root, 'override.cfg')) && !fs.existsSync(path.join(root, 'project.binary')),
    'UNVERIFIED_OVERRIDE', '含独立项目配置覆盖，须核对实际入口');
  const app = source.split(/^\[application\]\s*$/m)[1]?.split(/^\[/m)[0] || '';
  const entries = [...app.matchAll(/^run\/main_scene\s*=\s*"([^"]+)"\s*$/gm)];
  ensure(entries.length === 1 && main === entries[0][1], 'ENTRY_MISMATCH', '请核对 project.godot 和本机 main');
  const base = 'res://tools/godot-mcp/';
  const raw = read(resource(root, base + 'manifest.json'), 256 * 1024);
  let manifest;
  try { manifest = JSON.parse(raw); } catch { ensure(false, 'INVALID_MANIFEST'); }
  const actions = manifest?.actions;
  ensure(manifest?.id === id && manifest.main === main, 'MANIFEST_MISMATCH');
  ensure(Array.isArray(actions) && actions.length && actions.length <= 64, 'INVALID_MANIFEST');
  const files = new Map();
  const include = (uri, extension) => {
    ensure(typeof uri === 'string' && uri.endsWith(extension), 'INVALID_MANIFEST');
    if (!files.has(uri)) files.set(uri, hash(read(resource(root, uri))));
  };
  include(main, '.tscn');
  const names = new Set();
  for (const item of actions) {
    const { name, description, scene, script, dependencies = [] } = item || {};
    ensure(typeof name === 'string' && /^[a-z][a-z0-9._-]{0,95}$/.test(name) && !names.has(name) &&
      typeof description === 'string' && description.trim() && description.length <= 500 &&
      typeof script === 'string', 'INVALID_MANIFEST');
    names.add(name);
    include(scene, '.tscn');
    include(base + script, '.gd');
    ensure(Array.isArray(dependencies) && dependencies.length <= 128, 'INVALID_MANIFEST');
    for (const uri of dependencies) {
      ensure(typeof uri === 'string', 'INVALID_MANIFEST');
      include(uri, uri.endsWith('.gd') ? '.gd' : '.tscn');
    }
  }
  const fingerprint = hash(JSON.stringify([id, root, cfg.version, cfg.godot, hash(source), hash(raw), ...files]));
  const approved = actions.map(({ name, description, script, scene, dependencies = [] }) =>
    ({ name, description, script, scene, dependencies }));
  return { id, root, main, base, fingerprint, actions: approved, key: projectKey(cfg, id) };
}

async function engine(cfg) {
  const file = canonical(cfg.godot);
  const { stdout } = await run(file, ['--version'], { windowsHide: true, timeout: 5000, maxBuffer: 4096 })
    .catch(e => ensure(false, 'ENGINE_UNAVAILABLE', e.message));
  const version = stdout.trim();
  ensure(version.startsWith(cfg.version + '.stable.'), 'ENGINE_MISMATCH', version);
  return version;
}

module.exports = { ensure, failure, hash, canonical, sameRoot, resource, read, configuration, profile, projectKey, engine };
