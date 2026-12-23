'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { resource, read, hash, ensure, failure } = require('./project.cjs');
const { editor } = require('./backends.cjs');

const asset = /\.(tscn|tres|scn|res|gd|gdshader|png|jpg|webp|svg|ogg|wav|glb|gltf|ttf|otf)$/i;
function find(root, query = '') {
  const pending = [root], matches = [];
  let scanned = 0;
  const needle = query.toLowerCase();
  while (pending.length) {
    const dir = pending.pop();
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.name.startsWith('.') || entry.name === 'node_modules' || entry.isSymbolicLink()) continue;
      const file = path.join(dir, entry.name);
      if (++scanned > 50000 || matches.length === 100) return { matches, scanned, truncated: true };
      if (entry.isDirectory()) pending.push(file);
      if (!entry.isFile() || !asset.test(entry.name)) continue;
      const uri = 'res://' + path.relative(root, file).split(path.sep).join('/');
      if (uri.toLowerCase().includes(needle)) matches.push(uri);
    }
  }
  return { matches, scanned, truncated: false };
}

// Read only declaration headers. Do not evaluate Godot expressions, scripts or inherited scenes.
function metadata(root, uri, scene) {
  const file = resource(root, uri);
  ensure(scene ? uri.endsWith('.tscn') : asset.test(uri), 'UNSUPPORTED_RESOURCE');
  const bytes = fs.statSync(file).size;
  ensure(bytes <= 32 * 1024 * 1024, 'FILE_TOO_LARGE');
  const data = { path: uri, bytes, sha256: hash(fs.readFileSync(file)) };
  if (!/\.(tscn|tres)$/.test(uri)) return data;
  const declarations = [];
  let count = 0;
  for (const line of read(file, 32 * 1024 * 1024).split(/\r?\n/)) {
    const match = /^\[(gd_scene|gd_resource|ext_resource|node|sub_resource|connection)\b/.exec(line);
    if (!match || ++count > 150) continue;
    const item = { kind: match[1] };
    for (const attr of line.matchAll(/ (name|id|type|path|parent|instance|from|to|signal|method|uid)=("(?:\\.|[^"\\])*"|ExtResource\("[^"]*"\)|\d+)/g)) {
      item[attr[1]] = attr[2].replace(/^"|"$/g, '').slice(0, 260);
    }
    declarations.push(item);
  }
  return { ...data, declarations, count, truncated: count > declarations.length };
}

async function inspect(cfg, p, { kind, path: uri, query }) {
  ensure(!uri || ['scene', 'resource'].includes(kind), 'INVALID_ARGUMENT');
  ensure(query === undefined || kind === 'find', 'INVALID_ARGUMENT');
  switch (kind) {
    case 'project':
      return { main: p.main, path: p.root, fingerprint: p.fingerprint, actions: p.actions };
    case 'find': return find(p.root, query);
    case 'scene': return metadata(p.root, uri || p.main, true);
    case 'resource':
      ensure(uri, 'INVALID_ARGUMENT', 'resource 需要 res:// 路径');
      return metadata(p.root, uri, false);
    case 'editor':
    case 'tree': return editor(cfg, p, kind);
    default: ensure(false, 'INVALID_ARGUMENT');
  }
}

async function batch(cfg, p, { items, failFast }) {
  const results = [];
  let stop = false;
  for (const item of items) {
    if (stop) results.push({ state: 'skipped' });
    else {
      try {
        const data = await inspect(cfg, p, item);
        results.push({ state: 'succeeded', data });
      } catch (e) {
        results.push({ state: 'failed', ...failure(e) });
        stop = failFast;
      }
    }
  }
  return { project: p.id, results, parallelApplied: false, failed: results.filter(r => r.state === 'failed').length };
}
module.exports = { inspect, batch };
