'use strict';
// 将已验收的公共工具发布为两个项目可以独立恢复的源文件快照。
// 保留本机配置与 node_modules，不替换已有的本地定制。
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const assert = require('node:assert/strict');
const { canonical, configuration, profile } = require('./project.cjs');
const cfg = configuration(path.join(__dirname, 'projects.local.json'));
const names = ['.gitignore', 'package.json', 'package-lock.json', 'server.cjs', 'project.cjs',
  'jobs.cjs', 'backends.cjs', 'inspect.cjs', 'test.cjs', 'verify-projects.cjs', 'README.md', 'release.cjs'];
const digest = text => createHash('sha256').update(text.replace(/\r\n/g,'\n')).digest('hex');
const source = Object.fromEntries(names.map(name => [name,fs.readFileSync(canonical(path.join(__dirname,name)),'utf8')]));
const hashes = Object.fromEntries(names.map(name => [name,digest(source[name])]));
const write = process.argv[2] === '--publish';
const plans = [];
for (const id of ['forest','xubodang']) {
  const project = profile(cfg,id);
  const dir = path.join(canonical(path.join(project.root,'tools','godot-mcp')),'server');
  assert(fs.existsSync(path.join(dir,'..','.gdignore')));
  const index = path.join(dir,'release.json');
  const existing = fs.existsSync(dir);
  if(existing) canonical(dir);
  const previous = existing ? JSON.parse(fs.readFileSync(canonical(index),'utf8')).files : {};
  const extra = existing ? fs.readdirSync(dir).filter(n=>!names.includes(n) && n!=='release.json') : [];
  assert(!extra.length, '快照里有额外文件，先核对归属 '+extra.join(','));
  const changes = [];
  for(const name of names) {
    const target = path.join(dir,name);
    if(!fs.existsSync(target)) {
      assert(!previous[name], '快照文件被移除 '+target);
      changes.push(name);
      continue;
    }
    const old = digest(fs.readFileSync(canonical(target),'utf8'));
    assert.equal(old,previous[name],'快照被独立修改，先合并 '+target);
    if(old!==hashes[name]) changes.push(name);
  }
  plans.push({id,dir,changes,index});
}
for(const {id,dir,changes,index} of plans) {
  if(write && changes.length) {
    if(!fs.existsSync(dir)) fs.mkdirSync(dir);
    for(const name of changes) fs.writeFileSync(path.join(dir,name),source[name]);
    fs.writeFileSync(index, JSON.stringify({version:require('./package.json').version,files:hashes},null,2)+'\n');
  }
  assert.deepEqual(JSON.parse(fs.readFileSync(index,'utf8')).files,hashes);
  for(const name of names) assert.equal(digest(fs.readFileSync(path.join(dir,name),'utf8')),hashes[name]);
  console.log(id, 'verified', names.length, 'files');
}

