'use strict';
const path = require('node:path');
const { version, name } = require('./package.json');
if (process.argv[2] === '--version') {
  console.log(version);
  return;
}

const Ajv = require('ajv');
const { Server } = require('@modelcontextprotocol/sdk/server/index.js');
const { StdioServerTransport } = require('@modelcontextprotocol/sdk/server/stdio.js');
const { ListToolsRequestSchema, CallToolRequestSchema } = require('@modelcontextprotocol/sdk/types.js');
const { configuration, ensure, failure, profile, projectKey, engine } = require('./project.cjs');
const { Jobs } = require('./jobs.cjs');
const { editor, describe } = require('./backends.cjs');
const { inspect, batch } = require('./inspect.cjs');

const cfg = configuration(process.env.GODOT_PROJECTS_CONFIG || path.join(__dirname, 'projects.local.json'));
const jobs = new Jobs(cfg);
const choices = values => ({ type: 'string', enum: values });
const string = maxLength => ({ type: 'string', minLength: 1, maxLength });
const object = (properties, required) => ({ type: 'object', properties, required, additionalProperties: false });
const tool = (name, description, params = {}, required = []) => ({
  name, description, annotations: { readOnlyHint: !['check', 'cancel'].includes(name), openWorldHint: false },
  inputSchema: object({ project: choices(Object.keys(cfg.projects)), ...params }, ['project', ...required]),
});
const bool = { type: 'boolean' };
const action = string(96), jobId = string(64);
const read = {
  kind: choices(['project', 'scene', 'resource', 'find', 'editor', 'tree']),
  path: string(512), query: { type: 'string', maxLength: 128 },
};
const tools = [
  tool('health', '核对主场景、用例、引擎、当前作业和实时编辑器绑定。'),
  tool('describe', '按名称搜索工具，精确名称返回签名。project 查项目用例，空查询列出前 30 项。只发现，不执行。',
    { backend: choices(['legacy', 'live', 'project']), query: read.query, refresh: bool }, ['backend', 'query']),
  tool('inspect', 'project 读清单，scene 读场景声明（默认主场景），resource 查 res:// 文件元数据，find 按 query 搜索资源。editor 和 tree 实时读取打开的场景和当前节点树。',
    read, ['kind']),
  tool('batch', '同工程顺序批量 inspect，最多 8 项。failFast 在失败后跳过剩余项。',
    { items: { type: 'array', minItems: 1, maxItems: 8, items: object(read, ['kind']) }, failFast: bool }, ['items']),
  tool('preview', '验证登记用例，签发本连接 90 秒内有效的一次性检查票据。', { action }, ['action']),
  tool('check', '运行已预演的无界面检查。推荐 async=true，用 job 查进度。重发原请求沿用 requestId，独立运行使用新值。',
    { action, ticket: string(64), requestId: string(128), async: bool,
      timeoutMs: { type: 'integer', minimum: 100, maximum: 120000, default: 35000 } }, ['action', 'ticket']),
  tool('job', '按项目和任务号读取检查进度、结果及临时日志位置。', { jobId }, ['jobId']),
  tool('cancel', '仅取消指定项目的对应检查。', { jobId }, ['jobId']),
];
const ajv = new Ajv({ ownProperties: true });
const validators = new Map(tools.map(tool => [tool.name, ajv.compile(tool.inputSchema)]));

async function dispatch(name, args) {
  const validate = validators.get(name);
  ensure(validate?.(args), 'INVALID_ARGUMENT', validate ? ajv.errorsText(validate.errors) : 'unknown tool');
  const key = projectKey(cfg, args.project);
  // Keep results and cancellation accessible even if the manifest is edited mid-run.
  if (name === 'job') return jobs.ledger.status(key, args.jobId);
  if (name === 'cancel') return jobs.cancel(key, args.jobId);
  if (name === 'check') return jobs.check(args);
  const p = profile(cfg, args.project);
  switch (name) {
    case 'health':
      return { project: p.id, path: p.root, main: p.main, fingerprint: p.fingerprint,
        engine: await engine(cfg), editor: await editor(cfg, p, 'health'),
        available: p.actions.map(a => a.name), active: jobs.ledger.active(key) || null };
    case 'describe': return describe(cfg, p, args);
    case 'inspect': return { project: p.id, ...await inspect(cfg, p, args) };
    case 'batch': return batch(cfg, p, args);
    case 'preview': return jobs.preview(p, args.action);
  }
}

const server = new Server({ name, version }, { capabilities: { tools: {} } });
server.setRequestHandler(ListToolsRequestSchema, async () => ({ tools }));
server.setRequestHandler(CallToolRequestSchema, async ({ params }) => {
  let data;
  try { data = await dispatch(params.name, params.arguments || {}); }
  catch (e) { data = failure(e); }
  return { isError: data.ok === false, content: [{ type: 'text', text: JSON.stringify(data) }] };
});
for (const signal of ['SIGTERM', 'SIGINT']) {
  process.once(signal, async () => { await jobs.shutdown(); await server.close(); });
}
process.stdin.once('end', () => jobs.shutdown());
server.connect(new StdioServerTransport()).catch(e => { console.error(e); process.exitCode = 1; });
