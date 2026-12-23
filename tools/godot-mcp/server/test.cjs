'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const { randomUUID } = require('node:crypto');
const { Client } = require('@modelcontextprotocol/sdk/client/index.js');
const { StdioClientTransport } = require('@modelcontextprotocol/sdk/client/stdio.js');
const { configuration } = require('./project.cjs');
const { readEditor } = require('./backends.cjs');
const { summarize } = require('./jobs.cjs');

const write = (file, data) => fs.writeFileSync(file, typeof data === 'string' ? data : JSON.stringify(data));
const scene = 'res://main.tscn';

function fixture(base, id) {
  const root = path.join(base, id);
  const dir = path.join(root, 'tools/godot-mcp');
  fs.mkdirSync(dir, { recursive: true });
  write(path.join(root, 'project.godot'),
    'config_version=5\n[application]\nconfig/name="MCP isolated test"\nrun/main_scene="' + scene + '"\n');
  write(path.join(root, 'main.tscn'), '[gd_scene format=3]\n[node name="Main" type="Node"]\n');
  write(path.join(root, 'dependency.gd'), 'extends Node\n');
  const actions = ['quick', 'slow', 'warn'].map(kind => {
    const script = kind + '.gd';
    write(path.join(dir, script), [
      'extends SceneTree',
      'func _initialize() -> void:',
      '\tprint("CHECK_PROGRESS ", JSON.stringify({"phase":"ready"}))',
      kind === 'slow' ? '\tOS.delay_msec(8000)' : '\tOS.delay_msec(30)',
      kind === 'warn' ? '\tpush_warning("test warning")' : '',
      '\tprint("CHECK_RESULT ", JSON.stringify({"project":ProjectSettings.globalize_path("res://"),"scene":"res://main.tscn","action":"' + id + '.' + kind + '"}))',
      '\tquit(0)',
    ].join('\n'));
    return { name: id + '.' + kind, description: '隔离测试', scene, script, dependencies: ['res://dependency.gd'] };
  });
  write(path.join(dir, 'manifest.json'), { id, main: scene, actions });
  return { path: root, main: scene };
}

async function connect(dir, cfg) {
  const client = new Client({ name: 'integration-test', version: '1.0.0' });
  const transport = new StdioClientTransport({
    command: process.execPath, args: [path.join(__dirname, 'server.cjs')], cwd: dir,
    env: { GODOT_PROJECTS_CONFIG: cfg, TEMP: dir, TMP: dir, TMPDIR: dir },
  });
  await client.connect(transport);
  assert.equal((await client.listTools()).tools.length, 8);
  const call = async (name, args, error) => {
    const res = await client.callTool({ name, arguments: args });
    const value = JSON.parse(res.content[0].text);
    assert.equal(!!res.isError, !!error, JSON.stringify(value));
    assert.equal(value.error, error, JSON.stringify(value));
    return value;
  };
  return { client, call };
}

function cleanup(dir) {
  assert.equal(path.dirname(dir), fs.realpathSync.native(os.tmpdir()));
  assert.match(path.basename(dir), /^godot-mcp-test-[a-zA-Z0-9]{6}$/);
  assert.equal(fs.realpathSync.native(dir), dir);
  for (const item of fs.readdirSync(dir, { recursive: true, withFileTypes: true })) {
    assert(!item.isSymbolicLink());
  }
  fs.rmSync(dir, { recursive: true });
}

test('隔离工程 / 真实 Godot 和 stdio SDK', async t => {
  const local = configuration(path.join(__dirname, 'projects.local.json'));
  const dir = fs.mkdtempSync(path.join(fs.realpathSync.native(os.tmpdir()), 'godot-mcp-test-'));
  const clients = [];
  t.after(async () => {
    await Promise.all(clients.map(c => c.close()));
    cleanup(dir);
  });
  const file = path.join(dir, 'test.json');
  const a = fixture(dir, 'a'), b = fixture(dir, 'b');
  write(file, { godot: local.godot, version: local.version, projects: { a, b } });
  const first = await connect(dir, file);
  clients.push(first.client);
  const second = await connect(dir, file);
  clients.push(second.client);
  const x = first.call, y = second.call;
  const project = 'a', quick = { project, action: 'a.quick' }, slow = { project, action: 'a.slow' };
  const plan = async spec => ({ ...spec, ticket: (await x('preview', spec)).ticket, requestId: randomUUID() });

  await t.test('编辑器失配立即拒绝，二次校验失败时丢弃读取结果（模拟桥接返回）', async () => {
    const cfg = { version: '4.7.2' };
    const p = { id: project, root: a.path, main: scene };
    const version = 'Godot Engine (Live Editor Connected):\n' +
      JSON.stringify({ major: 4, minor: 7, patch: 2, status: 'stable' });
    const info = root => JSON.stringify({ project_dir: root, main_scene: scene, addon_version: '0.17.0' });
    const calls = [];
    function mock(...responses) {
      return { async callTool({ name }) {
        calls.push(name);
        return { content: [{ text: responses.shift() }] };
      } };
    }
    await assert.rejects(readEditor(mock(info(b.path)), cfg, p, 'tree'), { reason: 'EDITOR_MISMATCH' });
    assert.deepEqual(calls, ['godot_get_project_info']);
    await assert.rejects(readEditor(mock(info(a.path), 'Godot Engine (Headless CLI):'), cfg, p, 'tree'),
      { reason: 'EDITOR_OFFLINE' });
    await assert.rejects(readEditor(mock(info(a.path), version, '{}', info(b.path)), cfg, p, 'tree'),
      { reason: 'EDITOR_MISMATCH' });
    const live = await readEditor(mock(info(a.path), version, '{}', info(a.path), version), cfg, p, 'editor');
    assert.equal(live.editor.state, 'matched');
  });

  await t.test('结果须唯一，所属项目、入口、检查名称和断言状态须一致', () => {
    const p = { root: a.path, main: scene };
    const assess = lines => summarize(lines, 0, p, { scene, name: 'a.quick' });
    const line = fields => 'CHECK_RESULT ' + JSON.stringify({ project: a.path, action: 'a.quick', scene, ...fields });
    for (const invalid of [{ project: b.path }, { scene: 'res://other.tscn' }, { passed: false },
      { action: 'a.slow' }, { action: undefined }, { main: 'res://other.tscn' }]) {
      assert.equal(assess(line(invalid)).error, 'INVALID_RESULT');
    }
    assert.equal(assess(line() + '\n' + line()).error, 'INVALID_RESULT');
    assert.equal(assess('CHECK_RESULT invalid').error, 'INVALID_RESULT');
  });

  await t.test('严格参数、离线查询及批量故障归属', async () => {
    const health = await x('health', { project });
    assert.equal(health.editor.state, 'unavailable');
    assert.equal(health.active, null);
    await x('inspect', { project, kind: 'editor' }, 'EDITOR_OFFLINE');
    await x('inspect', { project, kind: 'resource', path: 'res://../b/main.tscn' }, 'INVALID_PATH');
    await x('preview', { ...quick, path: 'redirect' }, 'INVALID_ARGUMENT');
    await x('preview', { project, action: 'b.quick' }, 'ACTION_MISMATCH');
    await x('batch', { project, items: [{ kind: 'project', project: 'b' }] }, 'INVALID_ARGUMENT');
    const schema = await x('describe', { project, backend: 'project', query: 'a.quick' });
    assert.equal(schema.inputSchema.properties.project.const, project);
    const batch = await x('batch', { project, failFast: true,
      items: [{ kind: 'scene' }, { kind: 'find', query: 'slow' }, { kind: 'resource' }, { kind: 'tree' }] });
    assert.equal(batch.results[0].data.declarations[1].name, 'Main');
    assert.equal(batch.results[1].data.matches.length, 1);
    assert.deepEqual(batch.results.slice(2).map(r => r.state), ['failed', 'skipped']);
  });

  await t.test('清单、脚本、入口和跨工程票据检查', async () => {
    const script = path.join(a.path, 'tools/godot-mcp/quick.gd');
    const manifest = path.join(a.path, 'tools/godot-mcp/manifest.json');
    const entry = path.join(a.path, 'project.godot');
    for (const target of [manifest, script, entry, path.join(a.path, 'dependency.gd')]) {
      const preview = await plan(quick);
      const content = fs.readFileSync(target, 'utf8');
      fs.appendFileSync(target, '\n');
      await x('check', preview, 'STALE_OR_WRONG_PROJECT');
      write(target, content);
    }
    const body = fs.readFileSync(manifest, 'utf8');
    write(manifest, body.replace('quick.gd', '../quick.gd'));
    await x('preview', quick, 'INVALID_PATH');
    write(manifest, body.replace('res://dependency.gd', 'res://../b/dependency.gd'));
    await x('preview', quick, 'INVALID_PATH');
    write(manifest, body.replace('quick.gd', 'warn.gd'));
    await x('check', await plan({ project, action: 'a.quick' }), 'DIAGNOSTICS');
    write(manifest, body.replace('warn.gd', 'quick.gd'));
    await x('check', await plan({ project, action: 'a.warn' }), 'INVALID_RESULT');
    write(manifest, body);
    const preview = await plan(quick);
    await x('check', { ...preview, project: 'b', action: 'b.quick' }, 'STALE_OR_WRONG_PROJECT');
    await y('check', preview, 'STALE_OR_WRONG_PROJECT');
    const result = await x('check', preview);
    assert.equal(result.state, 'succeeded');
    assert.equal(result.result.scene, scene);
    assert(fs.existsSync(result.log) && result.log.startsWith(dir));
    assert.equal((await y('check', preview)).jobId, result.jobId);
    await x('check', { ...preview, requestId: randomUUID() }, 'STALE_OR_WRONG_PROJECT');
    await x('check', { ...preview, action: 'a.slow' }, 'REQUEST_CONFLICT');
  });

  await t.test('并发重发、跨客户端互斥、跨工程并行、跨客户端取消', async () => {
    const args = { ...await plan(slow), async: true };
    const pair = await Promise.all([x('check', args), x('check', args)]);
    assert.equal(pair[0].jobId, pair[1].jobId);
    const { jobId } = pair[0];
    await y('job', { project: 'b', jobId }, 'JOB_NOT_FOUND');
    await y('cancel', { project: 'b', jobId }, 'JOB_NOT_FOUND');
    const other = { ...quick, ticket: (await y('preview', quick)).ticket };
    await y('check', other, 'BUSY');
    await x('check', await plan({ project: 'b', action: 'b.quick' }));
    const running = await y('job', { project, jobId });
    assert.equal(running.state, 'running');
    assert.equal(running.progress?.phase, 'ready');
    assert.equal((await y('cancel', { project, jobId }, 'CANCELLED')).state, 'cancelled');
    await x('job', { project, jobId }, 'CANCELLED');
    await y('check', other);
  });

  await t.test('检查超时和警告均不能计为成功', async () => {
    await x('check', { ...await plan(slow), timeoutMs: 350 }, 'TIMEOUT');
    const warning = await x('check', await plan({ project, action: 'a.warn' }), 'DIAGNOSTICS');
    assert(warning.diagnosticCount > 0);
  });

  await t.test('清除过期终态与对应日志，保留未登记的文件', async () => {
    const { DatabaseSync } = require('node:sqlite');
    const previous = await x('check', await plan(quick));
    const folder = path.dirname(previous.log);
    const custom = path.join(folder, 'other.log');
    write(custom, 'keep');
    const db = new DatabaseSync(path.join(folder, 'jobs.sqlite'));
    try { db.prepare('UPDATE jobs SET started=0 WHERE id=?').run(previous.jobId); }
    finally { db.close(); }
    await x('check', await plan(quick));
    await x('job', { project, jobId: previous.jobId }, 'JOB_NOT_FOUND');
    assert(!fs.existsSync(previous.log));
    assert(fs.existsSync(custom));
  });
});
