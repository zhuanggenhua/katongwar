'use strict';
const fs = require('node:fs');
const { Client } = require('@modelcontextprotocol/sdk/client/index.js');
const { StdioClientTransport } = require('@modelcontextprotocol/sdk/client/stdio.js');
const { canonical, sameRoot, ensure, hash } = require('./project.cjs');

async function connect(cfg, p, backend, run) {
  const file = canonical(cfg[backend]);
  const legacy = backend === 'legacy';
  const transport = new StdioClientTransport({
    command: legacy ? process.execPath : file, args: legacy ? [file] : [],
    cwd: p.root, stderr: 'ignore',
    env: { GODOT_PATH: cfg.godot, GODOT_MCP_FEEDBACK: 'off', GODOT_MCP_ALLOWED_DIRS: p.root },
  });
  const client = new Client({ name: 'godot-projects-reader', version: '1.0.0' });
  try {
    await client.connect(transport, { timeout: 5000 });
    return await run(client);
  } catch (e) {
    e.reason ??= 'BACKEND_UNAVAILABLE';
    throw e;
  } finally {
    await client.close().catch(() => {});
  }
}

async function call(client, name) {
  const reply = await client.callTool({ name, arguments: {} }, undefined, { timeout: 5000 });
  const text = reply.content?.[0]?.text || '';
  ensure(!reply.isError, 'LIVE_READ_FAILED', text.slice(0, 300));
  if (name === 'godot_get_version') {
    // The same backend tool falls back to the CLI when disconnected.
    const prefix = 'Godot Engine (Live Editor Connected):';
    ensure(text.startsWith(prefix), 'EDITOR_OFFLINE', text.slice(0, 200));
    return JSON.parse(text.slice(prefix.length));
  }
  return JSON.parse(text);
}

async function identity(client, p, cfg) {
  const info = await call(client, 'godot_get_project_info');
  ensure(sameRoot(info.project_dir, p.root) && info.main_scene === p.main,
    'EDITOR_MISMATCH', JSON.stringify({ observed: info.project_dir, main: info.main_scene }));
  const version = await call(client, 'godot_get_version');
  const engine = [version.major, version.minor, version.patch].join('.');
  ensure(engine === cfg.version && version.status === 'stable', 'EDITOR_MISMATCH', engine);
  return { state: 'matched', project: p.id, main: info.main_scene, engine,
    addon: info.addon_version, build: info.addon_build, protocol: version.protocol };
}

async function readEditor(client, cfg, p, kind) {
  const before = await identity(client, p, cfg);
  if (kind === 'health') return before;
  const data = await call(client, kind === 'tree' ? 'godot_get_scene_tree' : 'godot_get_open_scenes');
  const after = await identity(client, p, cfg);
  ensure(JSON.stringify(before) === JSON.stringify(after), 'EDITOR_MISMATCH', '读取期间编辑器身份发生变化');
  ensure(Buffer.byteLength(JSON.stringify(data)) < 512 * 1024, 'RESPONSE_TOO_LARGE');
  return { editor: after, data };
}

async function editor(cfg, p, kind) {
  try {
    return await connect(cfg, p, 'live', client => readEditor(client, cfg, p, kind));
  } catch (e) {
    const state = e.reason === 'EDITOR_MISMATCH' ? 'mismatch' : 'unavailable';
    const port = e.message.match(/127\.0\.0\.1:(\d+)/)?.[1];
    if (kind === 'health') return { state, port, reason: e.message.slice(0, 240) };
    if (port || !cfg.live) e.reason = 'EDITOR_OFFLINE';
    throw e;
  }
}

const catalogs = new Map();
async function discover(cfg, p, backend, refresh) {
  const file = canonical(cfg[backend]);
  const key = JSON.stringify([p.fingerprint, file, fs.statSync(file).mtimeMs]);
  const cached = catalogs.get(p.key);
  // Never reuse a live catalog across stdio connections.
  if (backend === 'legacy') {
    if (!refresh && cached?.key === key && cached.until > Date.now()) return { ...cached, cached: true };
    catalogs.delete(p.key);
  }
  const tools = await connect(cfg, p, backend, async client => {
    const items = [];
    let cursor;
    for (let page = 0; page < 20; page++) {
      const next = await client.listTools({ cursor }, { timeout: 5000 });
      items.push(...next.tools);
      cursor = next.nextCursor;
      if (!cursor) return items;
    }
    ensure(false, 'CATALOG_TOO_LARGE');
  });
  const result = { tools, key, until: Date.now() + 30000, cached: false };
  if (backend === 'legacy') catalogs.set(p.key, result);
  return result;
}

async function describe(cfg, p, { backend, query, refresh }) {
  let tools, cached = false;
  if (backend === 'project') {
    tools = p.actions.map(({ name, description, scene }) => ({
      name, description, scene,
      inputSchema: { type: 'object', required: ['project', 'action'], additionalProperties: false,
        properties: { project: { const: p.id }, action: { const: name } } },
    }));
  } else {
    ({ tools, cached } = await discover(cfg, p, backend, refresh));
  }
  const raw = JSON.stringify(tools);
  const exact = tools.find(tool => tool.name === query);
  const names = tools.map(tool => tool.name).filter(name => name.includes(query));
  return {
    project: p.id, backend, execution: false, total: tools.length, fullBytes: Buffer.byteLength(raw),
    catalog: hash(raw), cached, ...(backend === 'project' && { via: 'preview' }),
    ...(exact ? { name: exact.name, description: exact.description, inputSchema: exact.inputSchema, scene: exact.scene }
      : { names: names.slice(0, 30), truncated: names.length > 30 }),
  };
}

module.exports = { describe, editor, readEditor };
