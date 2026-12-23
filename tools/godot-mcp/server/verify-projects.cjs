'use strict';
// 真实工程契约检查。只读现有编辑器，不启动或关闭用户的编辑器。
// 默认跑三项无界面检查。--live 仅核验两个已经打开的编辑器。
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { setTimeout: wait } = require('node:timers/promises');
const assert = require('node:assert/strict');
const { Client } = require('@modelcontextprotocol/sdk/client/index.js');
const { StdioClientTransport } = require('@modelcontextprotocol/sdk/client/stdio.js');
const cfg = require('./projects.local.json');
const serverPath = path.join(__dirname, 'server.cjs');
const registration = process.env.VERIFY_CODEX_REGISTRATION && JSON.parse(process.env.VERIFY_CODEX_REGISTRATION);
const command = registration?.transport || { command: process.execPath, args: [serverPath] };
if (registration) {
  assert.equal(registration.enabled, true);
  assert.equal(command.type, 'stdio');
  assert.equal(path.resolve(command.command), process.execPath);
  assert.deepEqual(command.args.map(x => path.resolve(x)), [serverPath]);
}
const clients = [];
async function open() {
  const c = new Client({name:'projects-acceptance',version:'1.0.0'});
  clients.push(c);
  await c.connect(new StdioClientTransport({command:command.command, args:command.args, stderr:'inherit'}));
  return async (name, args, error) => {
    const answer = await c.callTool({name, arguments:args});
    const data = JSON.parse(answer.content[0].text);
    if (error) {
      assert(answer.isError);
      assert.equal(data.error,error,JSON.stringify(data));
    } else {
      assert(!answer.isError, JSON.stringify(data));
    }
    return data;
  };
}
async function main() {
  const a = await open(), b = await open();
  const advertised = (await clients[0].listTools()).tools.map(t=>t.name);
  console.log('launch', registration?.name || 'direct', advertised.join(','));
  const projects = ['forest','xubodang'];
  const live = process.argv.includes('--live');
  for (const project of projects) {
    const h = await a('health',{project});
    console.log(project, h.main, h.engine, h.available, h.editor);
    assert.equal(path.resolve(h.path), path.resolve(cfg.projects[project].path));
    assert.equal(h.main, cfg.projects[project].main);
    const reads = await a('batch',{project,items:[{kind:'project'}, {kind:'scene'}]});
    assert.equal(reads.failed,0);
    assert(reads.results[1].data.count>0);
    if (live) {
      assert.equal(h.editor.state, 'matched');
      for (const kind of ['editor','tree']) {
        const response = await b('inspect',{project,kind});
        assert.equal(response.editor.project,project);
        const actual = response.data.active_scene ?? response.data.scene_path;
        console.log('editor',project,kind,actual, Object.keys(response.data));
        assert.equal(actual,h.main);
      }
    }
  }
  if (live) return;
  const forest = {project:'forest',action:'east_march.flank'};
  const classic = {project:'xubodang',action:'classic.round'};
  const host = {project:'xubodang',action:'host.lifecycle'};
  const [flank, round, gf, other] = await Promise.all([a('preview',forest), b('preview',classic),
    a('preview',host), b('preview',forest)]);
  await a('check',{...classic,ticket:flank.ticket},'STALE_OR_WRONG_PROJECT');
  await a('preview',{...forest,action:classic.action},'ACTION_MISMATCH');
  await a('batch',{project:'forest',items:[{kind:'project',project:'xubodang'}]},'INVALID_ARGUMENT');
  const req = {...forest,ticket:flank.ticket,async:true,requestId:randomUUID()};
  const f = await a('check',req);
  assert.equal(f.state,'running');
  const again = await b('check',req);
  assert(again.deduplicated && again.jobId===f.jobId);
  await b('job',{project:'xubodang',jobId:f.jobId},'JOB_NOT_FOUND');
  await b('check',{...forest,ticket:other.ticket,async:true},'BUSY');
  const x = await b('check',{...classic,ticket:round.ticket,async:true});
  console.log('cross-project ticket, wrong action, nested target, job isolation, dedup, lock passed');
  async function finish(client, job) {
    const seen = new Set();
    do {
      await wait(120);
      job = await client('job',{project:job.project,jobId:job.jobId});
      if (job.progress) seen.add(job.progress.phase);
    } while(job.state==='running');
    console.log(job.action,job.state,job.elapsedMs,Array.from(seen), job.result);
    assert.equal(job.state,'succeeded',JSON.stringify(job));
    return job.result;
  }
  const [war, duel] = await Promise.all([finish(b,f),finish(a,x)]);
  assert(war.shared>0 && war.hits.every(n=>n>0) && war.mode==='F3');
  assert(duel.turn_after===duel.turn_before+1 && duel.phase==='SELECT');
  const g = await a('check',{...host,ticket:gf.ticket,async:true});
  assert.equal((await finish(b,g)).passed,true);
  for(const backend of ['live','legacy','project']){
    const query = backend==='project'?host.action:backend==='live'?'godot_game_scenario':'';
    const menu=await b('describe',{project:'xubodang',backend,query});
    console.log('catalog',backend,menu.total, menu.name||'');
    assert(menu.total>0 && (!query || menu.inputSchema));
  }
}
main().then(()=>console.log('PASS')).catch(e=>{console.error(e);process.exitCode=1;})
  .finally(()=>Promise.allSettled(clients.map(c=>c.close())));

