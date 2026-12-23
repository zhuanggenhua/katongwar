// 只验证时间定位与实际导出坐标的投影，不伪造动作或游戏规则。
const test = require('node:test');
const assert = require('node:assert/strict');
require('./viewer.js');
const {frameAt, cameraFor, point, multiply, triangulate, layerOf, drawIsVisible, hiddenOutfitParts, availableClips, originSummary, resolveMeshGeometries} = globalThis.CharacterPreviewMath;
const {referenceFrameAt} = globalThis.CharacterPreviewMath;
const {attackDirectionState, attackDirectionBounds, attackDirectionFrames, prepareAttackDirections, clipTextureIds} = globalThis.CharacterPreviewMath;
const {historicalGpuStatus, previewStatus, historicalEffectInfo} = globalThis.CharacterPreviewMath;

test('原生Float32事件吸附极近的采样边界，真实前帧和子帧仍向下取样', () => {
  const clip = {fps: 60, duration: 2, loop: false, frameCount: 121};
  for (const tick of [28, 49, 70, 91, 97]) {
    assert.equal(frameAt(clip, Math.fround(tick / 60), false), tick);
    assert.equal(frameAt(clip, (tick - 1) / 60, false), tick - 1);
    assert.equal(frameAt(clip, (tick - 0.001) / 60, false), tick - 1);
    assert.equal(frameAt(clip, (tick - 0.00001) / 60, false), tick - 1);
    assert.equal(frameAt(clip, (tick - 0.5) / 60, false), tick - 1);
    assert.equal(frameAt(clip, (tick + 0.5) / 60, false), tick);
  }
  assert.equal(frameAt(clip, -1, false), 0);
  assert.equal(frameAt(clip, 2, false), 120);
  assert.equal(frameAt(clip, 20, false), 120);
  const loop = {fps: 60, duration: 2, loop: true, frameCount: 120};
  assert.equal(frameAt(loop, 2, true), 0);
  assert.equal(frameAt(loop, 4 + 49 / 60, true), 49);
  assert.equal(frameAt(loop, 2, false), 119);
});

function historicalGpuFixture() {
  return {generatedAt: '2026-12-11T08:00:00Z', gpuEffectsStatus: {state: 'historical',
    pendingEffects: ['battle_arrow', 'tower_arrow', 'battle_hit', 'battle_block', 'shockwave'],
    changedDependencies: ['scripts/legion_soldier.gd'], sourceGeneratedAt: '2026-12-09T06:00:00Z', sourceFingerprint: 'old-source'}};
}

test('角色新代保留历史GPU特效时持续显示待采样，不报全量已更新', () => {
  const manifest = historicalGpuFixture();
  const before = structuredClone(manifest);
  const state = previewStatus({generatedAt: manifest.generatedAt}, manifest);
  assert.equal(state.label, '角色已更新 · 5项特效待采样');
  assert.equal(state.notice, '角色已更新；5项战场特效为历史样本，待重新采样');
  assert.equal(state.error, false);
  const status = {gpuEffectsStatus: {...manifest.gpuEffectsStatus, message: '角色已更新，历史特效待重新采样'}, pendingGpuEffects: ['battle_hit']};
  assert.equal(previewStatus(status, manifest).label, '角色已更新 · 1项特效待采样');
  assert.equal(previewStatus(status, manifest).notice, status.gpuEffectsStatus.message);
  assert.deepEqual(manifest, before);
});

test('错误、构建和源变化状态优先于历史提示，current与无状态沿用原文案', () => {
  const manifest = historicalGpuFixture();
  const failed = previewStatus({error: '实际失败', building: true}, manifest);
  assert.equal(failed.label, '素材导出失败'); assert.equal(failed.notice, '素材导出失败：实际失败'); assert.equal(failed.error, true);
  assert.equal(previewStatus({building: true}, manifest).label, '正在后台采样正式素材');
  assert.equal(previewStatus({stale: true}, manifest).label, '检测到源素材变化');
  const current = previewStatus({generatedAt: manifest.generatedAt, gpuEffectsStatus: {state: 'current'}}, manifest);
  assert.match(current.label, /^更新于 /); assert.equal(current.notice, '');
  assert.equal(historicalGpuStatus({gpuEffectsStatus: {state: 'current'}}, manifest), null);
  assert.equal(previewStatus().label, '等待首次导出');
  assert.equal(previewStatus({}, {generatedAt: manifest.generatedAt}).notice, '');
});

test('仅点名的历史特效卡标记旧来源，角色与其它效果不受影响', () => {
  const manifest = historicalGpuFixture();
  for (const id of manifest.gpuEffectsStatus.pendingEffects) {
    const object = {id, kind: 'effect', source: '原来源', origin: '原说明'};
    const before = structuredClone(object);
    const info = historicalEffectInfo(object, manifest);
    assert.equal(info.label, '历史样本·待重新采样');
    assert.equal(info.sourceGeneratedAt, manifest.gpuEffectsStatus.sourceGeneratedAt);
    assert.match(info.description, /历史样本/);
    assert.deepEqual(object, before);
  }
  for (const id of ['spears', 'ruby_rose', 'greatsword_hero', 'ruby_muzzle']) assert.equal(historicalEffectInfo({id}, manifest), null);
  assert.equal(historicalEffectInfo({id: 'battle_hit'}, {gpuEffectsStatus: {state: 'current'}}), null);
  assert.equal(historicalEffectInfo({id: 'battle_hit'}, {}), null);
});

function sampledAttackFixture() {
  const keys = ['right', 'up_right', 'up', 'up_left', 'left', 'down_left', 'down', 'down_right'];
  const bounds = [-40, -100, 80, 50];
  return {id: 'Attack', fps: 60, duration: 1 / 60, loop: false, bounds: [-20, -60, 70, 10],
    frames: [{draws: [{type: 'sprite', texture: 'original', transform: [1, 0, 0, 1, 3, 7]}]}, {draws: []}],
    attackDirections: {mode: 'sampled', source: 'LegionSoldier.apply_attack_direction', bounds,
      variants: Object.fromEntries(keys.map((key, index) => [key, {bounds: [...bounds], frames: [
        {draws: [{type: 'sprite', texture: key, transform: [1, 0, 0, 1, index, 11]}]}, {draws: []},
      ]}]))}};
}

test('定向攻击逐一选择正式八方向采样，原动作帧与时间轴不变', () => {
  const clip = sampledAttackFixture();
  const before = structuredClone(clip);
  prepareAttackDirections(clip);
  for (const [key, variant] of Object.entries(clip.attackDirections.variants)) {
    const frames = attackDirectionFrames(clip, key);
    assert.equal(frames, variant.frames);
    assert.equal(frames[0].draws[0].texture, key);
    for (const time of [0, 1 / 60, 1, 0]) assert.equal(frames[frameAt(clip, time, false)], variant.frames[frameAt(clip, time, false)]);
    assert.equal(attackDirectionState(clip, key, -1).facing, 1);
    assert.match(attackDirectionState(clip, key).label, /定向攻击/);
  }
  assert.equal(attackDirectionFrames(clip, 'original'), clip.frames);
  assert.deepEqual(clip, before);
});

test('定向采样仅使用导出共用镜头，不把采样方向再镜像一次', () => {
  const clip = sampledAttackFixture();
  const state = attackDirectionState(clip, 'left', -1);
  assert.equal(state.facing, 1);
  assert.equal(attackDirectionBounds(clip), clip.bounds);
  assert.equal(attackDirectionBounds(clip, clip.bounds, state.applicable), clip.attackDirections.bounds);
  for (const key of Object.keys(clip.attackDirections.variants)) {
    assert.equal(attackDirectionBounds(clip, clip.bounds, attackDirectionState(clip, key).applicable), clip.attackDirections.bounds);
  }
  const identityFacing = [state.facing, 0, 0, 1, 0, 0];
  const regular = multiply(cameraFor(clip.attackDirections.bounds, 600, 240), identityFacing);
  const mirrored = multiply(cameraFor(clip.attackDirections.bounds, 600, 240, 1, true), identityFacing);
  assert.ok(point(regular, 20, 0)[0] > point(regular, 0, 0)[0]);
  assert.ok(point(mirrored, 20, 0)[0] < point(mirrored, 0, 0)[0]);
});

test('定向采样缺方向、帧数或绘制数据损坏时明确报错，不退回原动作假装生效', () => {
  let clip = sampledAttackFixture(); delete clip.attackDirections.variants.up;
  assert.throws(() => prepareAttackDirections(clip), /方向采样缺失或帧数不符：上/);
  assert.throws(() => attackDirectionState(clip, 'up'), /方向采样缺失/);
  clip = sampledAttackFixture(); clip.attackDirections.variants.left.frames.pop();
  assert.throws(() => prepareAttackDirections(clip), /帧数不符：左/);
  clip = sampledAttackFixture(); clip.attackDirections.variants.up.frames[0] = {draws: null};
  assert.throws(() => prepareAttackDirections(clip), /绘制数据不完整：上/);
  clip = sampledAttackFixture(); clip.attackDirections.bounds = [0, 0, NaN, 1];
  assert.throws(() => prepareAttackDirections(clip), /共用镜头数据不完整/);
  clip = sampledAttackFixture(); clip.attackDirections.variants.up.bounds = [10, 0, 0, 1];
  assert.throws(() => prepareAttackDirections(clip), /方向采样镜头数据不完整：上/);
});

test('定向采样也收集所有引用纹理，解析共享或变体网格并校验缺失引用', () => {
  const clip = sampledAttackFixture();
  clip.meshGeometries = {g0: {vertices: [0, 0, 1, 0, 0, 1]}};
  const common = {type: 'mesh', geometryId: 'g0', texture: 'direction-only'};
  clip.attackDirections.variants.up.frames[0].draws.push(common);
  clip.attackDirections.variants.left.meshGeometries = {g1: {vertices: [0, 0, 2, 0, 0, 2]}};
  const local = {type: 'mesh', geometryId: 'g1', texture: 'left-only'};
  clip.attackDirections.variants.left.frames[0].draws.push(local);
  prepareAttackDirections(clip);
  assert.equal(common.vertices, clip.meshGeometries.g0.vertices);
  assert.equal(local.vertices, clip.attackDirections.variants.left.meshGeometries.g1.vertices);
  assert.deepEqual([...clipTextureIds(clip)].sort(), ['original', ...Object.keys(clip.attackDirections.variants), 'direction-only', 'left-only'].sort());
  const broken = sampledAttackFixture();
  broken.attackDirections.variants.up.frames[0].draws.push({type: 'mesh', geometryId: 'missing'});
  assert.throws(() => prepareAttackDirections(broken), /缺少网格几何：missing/);
});

test('攻击方向消费原生左右映射，上下保留上一面向，不旋转人物', () => {
  const clip = {bounds: [-21, -50, 70, 12], attackDirections: {mode: 'horizontal',
    facings: {right: 1, up_right: 1, up: 0, up_left: -1, left: -1, down_left: -1, down: 0, down_right: 1}}};
  const original = structuredClone(clip);
  for (const selected of ['right', 'up_right', 'down_right']) {
    const state = attackDirectionState(clip, selected, -1);
    assert.equal(state.facing, 1); assert.equal(state.applicable, true);
  }
  for (const selected of ['left', 'up_left', 'down_left']) {
    assert.equal(attackDirectionState(clip, selected).facing, -1);
  }
  const left = attackDirectionState(clip, 'left');
  assert.equal(attackDirectionState(clip, 'up', left.facing).facing, -1);
  assert.equal(attackDirectionState(clip, 'down', 1).facing, 1);
  assert.equal(attackDirectionState(clip, 'up').angle, -90);
  assert.equal(attackDirectionState(clip, 'original', -1).active, false);
  assert.equal(attackDirectionState(clip, 'original', -1).facing, 1);
  assert.deepEqual(clip, original);
});

test('攻击方向按角色原点反射，共用镜头，独立镜像再次翻转', () => {
  const clip = {bounds: [-21, -50, 70, 12], attackDirections: {mode: 'horizontal'}};
  const bounds = attackDirectionBounds(clip, clip.bounds, true);
  assert.deepEqual(bounds, [-70, -50, 70, 12]);
  const facing = [-1, 0, 0, 1, 0, 0];
  const camera = cameraFor(bounds, 600, 240);
  const left = multiply(camera, facing);
  const mirroredLeft = multiply(cameraFor(bounds, 600, 240, 1, true), facing);
  assert.deepEqual(point(left, 0, 0), point(camera, 0, 0));
  assert.ok(point(left, 20, 0)[0] < point(left, 0, 0)[0]);
  assert.ok(point(mirroredLeft, 20, 0)[0] > point(mirroredLeft, 0, 0)[0]);
});

test('原动作默认沿用原镜头，选择实际支持的方向后才共用左右并集', () => {
  const clip = {bounds: [-21, -50, 70, 12], attackDirections: {mode: 'horizontal', facings: {left: -1}}};
  const original = attackDirectionState(clip, 'original');
  assert.equal(attackDirectionBounds(clip), clip.bounds);
  assert.equal(attackDirectionBounds(clip, clip.bounds, original.applicable), clip.bounds);
  const left = attackDirectionState(clip, 'left');
  assert.deepEqual(attackDirectionBounds(clip, clip.bounds, left.applicable), [-70, -50, 70, 12]);
});

test('全周与位移技能沿原轨迹，不把未定向误写成动作缺失', () => {
  const clip = {id: 'petal_burst', bounds: [-12, -80, 260, 20]};
  const state = attackDirectionState(clip, 'up_left', -1);
  assert.equal(state.applicable, false); assert.equal(state.facing, 1);
  assert.equal(state.label, '此动作沿原轨迹；不锁定单一攻击方向');
  assert.equal(attackDirectionBounds(clip), clip.bounds);
  assert.equal(attackDirectionState(clip, 'original').active, false);
  assert.equal(attackDirectionState(clip, 'unknown').active, false);
});

test('待机与非攻击动作明确保留原姿态，方向选择不修改采样', () => {
  for (const id of ['Idle', 'idle', 'Walk', 'move', 'fold_to_rifle', 'reactions/Hit']) {
    const clip = {id, frames: [{draws: []}], bounds: [-10, -50, 10, 0]};
    for (const selected of ['up', 'down', 'left', 'right']) {
      const state = attackDirectionState(clip, selected);
      assert.equal(state.applicable, false);
      assert.equal(state.facing, 1);
      assert.equal(state.label, ['Idle', 'idle'].includes(id)
        ? '待机保持原姿态；方向仅用于攻击' : '此动作保持原姿态；攻击方向不适用');
      assert.equal(attackDirectionFrames(clip, selected), clip.frames);
    }
  }
});

test('各武器攻击同样消费真实方向采样，缺方向时明确说明且不承诺刷新能修复', () => {
  for (const id of ['Attack', 'Jump Attack', 'sweep', 'attack_old', 'attack_new', 'ex_shot', 'rifle_shot']) {
    const clip = {...sampledAttackFixture(), id};
    for (const direction of Object.keys(clip.attackDirections.variants)) {
      assert.equal(attackDirectionFrames(clip, direction), clip.attackDirections.variants[direction].frames);
      assert.equal(attackDirectionState(clip, direction).applicable, true);
      assert.equal(attackDirectionState(clip, direction).facing, 1);
    }
    delete clip.attackDirections;
    assert.equal(attackDirectionState(clip, 'up').label, '此攻击没有可用的方向采样');
    assert.equal(attackDirectionState(clip, 'up').applicable, false);
  }
});

test('网页首次进入武器默认可见，攻击方向默认沿用原动作', () => {
  const fs = require('node:fs');
  const html = fs.readFileSync(require('node:path').join(__dirname, 'index.html'), 'utf8');
  const checkbox = html.match(/<input\b[^>]*id="hide-weapons"[^>]*>/)?.[0];
  assert.ok(checkbox); assert.doesNotMatch(checkbox, /\bchecked\b/);
  assert.match(html, /id="attack-direction"[^>]*role="slider"/);
  assert.match(html, /id="direction-original"[^>]*aria-pressed="true"/);
});

test('原参考按实际曝光取帧，四次射击严格对应源 tick，不按动作百分比重采样', () => {
  const frames = [];
  let tick = 0;
  const add = (sprite, holdTicks) => {frames.push({sprite, tick, holdTicks, url: `/${sprite}.png`}); tick += holdTicks;};
  for (let index = 0; index < 8; index++) add(`rrb404_${String(index).padStart(2, '0')}`, index < 4 ? 3 : 4);
  for (let shot = 0; shot < 4; shot++) for (let index = 8; index <= 12; index++) add(`rrb404_${String(index).padStart(2, '0')}`, index < 12 ? 3 : shot < 3 ? 9 : 6);
  for (let index = 13; index < 20; index++) add(`rrb404_${index}`, 3);
  const reference = {fps: 60, durationTicks: tick, frames};
  assert.equal(tick, 130);
  const original = structuredClone(reference);
  for (const fireTick of [28, 49, 70, 91]) {
    const before = frames[referenceFrameAt(reference, (fireTick - 1) / 60)];
    const firing = frames[referenceFrameAt(reference, fireTick / 60)];
    assert.notEqual(before.sprite, 'rrb404_08');
    assert.equal(firing.sprite, 'rrb404_08');
    assert.equal(firing.tick, fireTick);
    assert.equal(frames[referenceFrameAt(reference, (fireTick + 2) / 60)].sprite, 'rrb404_08');
    assert.equal(frames[referenceFrameAt(reference, (fireTick + 3) / 60)].sprite, 'rrb404_09');
  }
  assert.equal(referenceFrameAt(reference, 0), 0);
  assert.equal(referenceFrameAt(reference, -10), 0);
  assert.equal(frames[referenceFrameAt(reference, 130 / 60)].sprite, 'rrb404_19');
  assert.equal(frames[referenceFrameAt(reference, 1000)].sprite, 'rrb404_19');
  for (const tick of [91, 31, 70, 0, 49, 27]) {
    const selected = frames[referenceFrameAt(reference, tick / 60)];
    assert.ok(selected.tick <= tick && selected.tick + selected.holdTicks > tick);
  }
  assert.deepEqual(reference, original);
  assert.equal(referenceFrameAt({fps: 60, frames: []}, 0), -1);
});

test('共享网格无损还原绘制数据，跨帧共享几何并保留各自变换与材质', () => {
  const geometry = {vertices: [0, 0, 4, 0, 0, 4], uvs: [0, 0, 1, 0, 0, 1], indices: [0, 1, 2], colors: [1, 1, 1, 0.5, 1, 1, 1, 1, 1, 1, 1, 0]};
  const draws = [
    {type: 'mesh', geometryId: 'g0', texture: 'steel', transform: [1, 0, 0, 1, 0, 0], layer: 'character', equipmentRole: 'weapon'},
    {type: 'mesh', geometryId: 'g0', texture: 'paint', transform: [0, 1, -1, 0, 10, 2], color: [1, 0.8, 1, 1]},
  ];
  const original = structuredClone(draws);
  const clip = {meshGeometries: {g0: geometry}, frames: draws.map(draw => ({draws: [draw]}))};
  assert.equal(resolveMeshGeometries(clip), clip);
  for (const [index, draw] of draws.entries()) {
    for (const field of ['vertices', 'uvs', 'indices', 'colors']) assert.equal(draw[field], geometry[field]);
    assert.equal(draw.geometry, geometry);
    for (const [field, value] of Object.entries(original[index])) assert.deepEqual(draw[field], value);
  }
  assert.equal({...draws[0], texture: 'outfit'}.geometry, geometry);
  const inline = {type: 'mesh', ...structuredClone(geometry), transform: [1, 0, 0, 1, 3, 4]};
  const legacy = {frames: [{draws: [inline, {type: 'sprite', texture: 'body'}]}]};
  const before = structuredClone(legacy);
  resolveMeshGeometries(legacy);
  assert.deepEqual(legacy, before);
});

test('几何表缺项或损坏时明确报错，不把未渲染网格当成功', () => {
  const frame = {draws: [{type: 'mesh', geometryId: 'missing'}]};
  assert.throws(() => resolveMeshGeometries({frames: [frame]}), /缺少网格几何/);
  assert.throws(() => resolveMeshGeometries({meshGeometries: {missing: null}, frames: [frame]}), /网格几何格式不完整/);
  assert.throws(() => resolveMeshGeometries({meshGeometries: {missing: {vertices: [], indices: 'broken'}}, frames: [frame]}), /indices/);
});

test('原生循环与非循环末帧保持各自语义', () => {
  const clip = {duration: 1, fps: 10, frames: Array(11), loop: false};
  assert.equal(frameAt(clip, 0, true), 0);
  assert.equal(frameAt(clip, .299999, true), 2);
  assert.equal(frameAt(clip, 1, true), 10);
  assert.equal(frameAt(clip, 2.3, true), 10);
  assert.equal(frameAt({...clip, loop: true}, 1.2, true), 2);
  assert.equal(frameAt({...clip, loop: true}, 1.2, false), 10);
  assert.equal(frameAt({frames: [], fps: 60}, 1, true), -1);
});

test('整段共享包围框固定构图，镜像不改变角色中心', () => {
  const bounds = [-80, -120, 160, 40];
  const normal = cameraFor(bounds, 320, 240, 1, false);
  const mirror = cameraFor(bounds, 320, 240, 1, true);
  assert.deepEqual(point(normal, 40, -40), [160, 120]);
  assert.deepEqual(point(mirror, 40, -40), [160, 120]);
  const left = point(normal, -80, -120), flipped = point(mirror, -80, -120);
  assert.ok(Math.abs(left[0] + flipped[0] - 320) < 1e-8);
  assert.equal(left[1], flipped[1]);
});

test('嵌套旋转缩放与源偏移按原矩阵顺序组合', () => {
  const camera = [2, 0, 0, 2, 100, 80];
  const source = [0, 1, -1, 0, 10, -20];
  const result = point(multiply(camera, source), 3, 5);
  assert.deepEqual(result, [110, 46]);
});

test('凹形多边形三角化保留实际面积，支持顺逆序', () => {
  const polygon = [0, 0, 4, 0, 4, 4, 2, 2, 0, 4];
  for (const vertices of [polygon, [0, 4, 2, 2, 4, 4, 4, 0, 0, 0]]) {
    const triangles = triangulate(vertices);
    assert.equal(triangles.length, 9);
    let area = 0;
    for (let n = 0; n < triangles.length; n += 3) {
      const [a, b, c] = triangles.slice(n, n + 3).map(i => [vertices[i * 2], vertices[i * 2 + 1]]);
      area += Math.abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) / 2;
    }
    assert.equal(area, 12);
  }
});

test('正式导出层声明优先，旧数据只按绘制职责识别', () => {
  assert.equal(layerOf({type: 'mesh', layer: 'character'}), 'character');
  assert.equal(layerOf({type: 'sprite', layer: 'effect'}), 'effect');
  assert.equal(layerOf({type: 'mesh'}), 'effect');
  assert.equal(layerOf({type: 'sprite', node: 'Visual/Body'}), 'character');
});

test('隐藏手持装备覆盖原分件和英雄骨架，并保留胸衣及独立特效', () => {
  const settings = {character: true, effect: true, hideWeapons: true};
  const equipment = [
    'TrainingDummy/Visual/HandRight/Sword',
    'TrainingDummy/Visual/HandLeft/Shield',
    'Soldier/Visual/HandRight/Axe',
    'Soldier/Visual/HandRight/Spear',
    'Soldier/Visual/HandRight/Bow/Bow_Line_Down',
    'Soldier/Visual/HandRight/Bow/Arrow',
    'GreatswordSweepRig/Skeleton2D/Sword/Projection/SlabSword',
  ];
  for (const node of equipment) {
    const draw = {node, layer: 'character'};
    assert.equal(drawIsVisible(draw, settings), false, node);
    assert.equal(drawIsVisible(draw, {...settings, hideWeapons: false}), true, node);
  }
  assert.equal(drawIsVisible({node: 'TrainingDummy/Visual/Body/Chest'}, settings), true);
  assert.equal(drawIsVisible({node: 'Hero/BladeTrail/Front', type: 'mesh'}, settings), true);
  assert.equal(drawIsVisible({node: 'battle_arrow', layer: 'effect'}, settings), true);
});

test('隐藏衣服保留身体底件、头脸和武器', () => {
  const hidden = {character: true, effect: true, hideClothes: true};
  assert.equal(drawIsVisible({node: 'TrainingDummy/Visual/Body/Chest'}, hidden), false);
  assert.equal(drawIsVisible({node: 'Hero/Skeleton2D/Hips/Chest/Clothes'}, hidden), false);
  assert.equal(drawIsVisible({node: 'Hero/Skeleton2D/Hips/Chest/Cape/Mantle'}, hidden), false);
  assert.equal(drawIsVisible({node: 'TrainingDummy/Visual/Body'}, hidden), true);
  assert.equal(drawIsVisible({node: 'Hero/Skeleton2D/Hips/Chest/Body'}, hidden), true);
  assert.equal(drawIsVisible({node: 'Soldier/Visual/Body/Head/Eye'}, hidden), true);
  assert.equal(drawIsVisible({node: 'TrainingDummy/Visual/HandRight/Sword'}, hidden), true);
});

test('隐藏头盔只切换头盔层，保留底头、头发和眼睛', () => {
  const settings = {character: true, hideHelmet: true};
  assert.equal(drawIsVisible({node: 'Soldier/Visual/Body/Head/Helmet'}, settings), false);
  assert.equal(drawIsVisible({node: 'Hero/Skeleton2D/Hips/Chest/Head/Helmet'}, settings), false);
  assert.equal(drawIsVisible({node: 'Soldier/Visual/Body/Head/Hair_Helmet'}, settings), true);
  assert.equal(drawIsVisible({node: 'Soldier/Visual/Body/Head'}, settings), true);
  assert.equal(drawIsVisible({node: 'Hero/Skeleton2D/Hips/Chest/Head/Eyes'}, settings), true);
});

test('试穿只替换选中的装备，并服从显隐开关', () => {
  const settings = {character: true};
  const native = {node: 'TrainingDummy/Visual/HandRight/Sword', outfitSlot: 'weapon'};
  const old = {...native, outfitOld: true};
  const selected = new Set(['weapon']);
  assert.equal(drawIsVisible(native, settings), true);
  assert.equal(drawIsVisible(old, settings), false);
  assert.equal(drawIsVisible(native, settings, selected), false);
  assert.equal(drawIsVisible(old, settings, selected), true);
  assert.equal(drawIsVisible(old, {...settings, hideWeapons: true}, selected), false);
  assert.equal(drawIsVisible({...native, outfitSlot: 'shield'}, settings, selected), true);
  const fittedHelmet = new Set(['helmet']);
  const hair = {node: 'Hero/Skeleton2D/Hips/Chest/Head/Hair', outfitSlot: 'helmet'};
  assert.equal(drawIsVisible(hair, settings, fittedHelmet), false);
  assert.equal(drawIsVisible(hair, {...settings, hideHelmet: true}, fittedHelmet), true);
});

test('试穿反馈只提示被全局开关遮住的已选部件', () => {
  const slots = [{id: 'helmet'}, {id: 'clothes'}, {id: 'shield'}, {id: 'weapon'}];
  const selected = new Set(['helmet', 'shield', 'weapon']);
  const settings = {character: true, hideWeapons: true, hideClothes: true};
  assert.deepEqual(hiddenOutfitParts(slots, selected, settings).map(slot => slot.id), ['shield', 'weapon']);
  assert.deepEqual(hiddenOutfitParts(slots, selected, {...settings, hideWeapons: false}), []);
  assert.deepEqual(hiddenOutfitParts(slots, selected, {...settings, character: false}).map(slot => slot.id), ['helmet', 'shield', 'weapon']);
});

test('角色默认只显示游戏使用动作，保留作者排序；开关可还原完整源库', () => {
  const clips = [
    {id: 'Idle', usage: 'game'}, {id: 'Attack', usage: 'game'}, {id: 'Run', usage: 'game'},
    {id: 'Stun', usage: 'source'}, {id: 'Dance', usage: 'source'}, {id: 'Fishing_Idle', usage: 'source'}
  ];
  const character = {kind: 'character', clips};
  assert.deepEqual(availableClips(character).map(clip => clip.id), ['Idle', 'Attack', 'Run']);
  assert.deepEqual(availableClips(character, true), clips);
  assert.equal(character.clips.length, 6);
});

test('旧缓存缺少用途时不靠动作名推测，包含源库也须有明确用途标记', () => {
  const character = {kind: 'character', clips: [{id: 'Idle'}, {id: 'Stun'}, {id: 'Dance'}]};
  assert.deepEqual(availableClips(character), []);
  assert.deepEqual(availableClips({kind: 'character', clips: [{id: 'idle'}, {id: 'sweep'}]}), []);
  assert.deepEqual(availableClips(character, true), []);
});

test('特效与组合不受角色源动作开关影响', () => {
  for (const kind of ['effect', 'combo']) {
    const object = {kind, clips: [{id: 'impact'}, {id: 'sweep'}]};
    assert.equal(availableClips(object), object.clips);
    assert.equal(availableClips(object, true), object.clips);
  }
});

test('用途标记优先于来源描述，已接入原生动作标为游戏实际使用', () => {
  assert.equal(originSummary('原资源动画（可预览）', 'game').label, '游戏实际使用');
  assert.equal(originSummary('原资源动画（可预览）', 'source').label, '源动作');
});

test('分件试装默认可见，源动作与未知用途仍遵守原筛选', () => {
  const clips = [
    {id: 'idle', usage: 'preview'}, {id: 'Idle', usage: 'game'},
    {id: 'move', usage: 'preview'}, {id: 'Dance', usage: 'source'}, {id: 'unknown'},
  ];
  const character = {kind: 'character', clips};
  assert.deepEqual(availableClips(character).map(clip => clip.id), ['idle', 'Idle', 'move']);
  assert.deepEqual(availableClips(character, true).map(clip => clip.id), ['idle', 'Idle', 'move', 'Dance']);
  assert.equal(originSummary('原生动作采样', 'preview').label, '分件试装');
  assert.equal(originSummary('原生动作采样', 'preview').className, 'unused');
});

const {comparisonClips, combinedBounds, linkedCharacter, selectClip, clipTitle} = globalThis.CharacterPreviewMath;

test('动画下拉只选可见动作，过滤后依次回退到默认、首项或空状态', () => {
  const attack = {id:'Attack', usage:'game'}, idle = {id:'Idle', usage:'game'}, extra = {id:'Dance', usage:'source'};
  const item = {kind:'character', clips:[attack, idle, extra]};
  assert.equal(selectClip(availableClips(item, true), 'Dance', 'Idle'), extra);
  assert.equal(selectClip(availableClips(item), 'Dance', 'Idle'), idle);
  assert.equal(selectClip([attack], 'Dance', 'Idle'), attack);
  assert.equal(selectClip([], 'Dance', 'Idle'), undefined);
  assert.equal(clipTitle({id:'petal_dance_red', name:'花瓣之舞 · 旋风终结'}), '花瓣之舞 · 单体斩切');
});

test('同帧对照只匹配相同动作并维持第二版顺序', () => {
  const item = {kind:'character', clips:[{id:'idle',usage:'preview'}, {id:'move',usage:'preview'}]};
  const reference = {kind:'character', clips:[{id:'move',usage:'preview'}, {id:'idle',usage:'preview'}, {id:'sweep',usage:'game'}]};
  assert.deepEqual(comparisonClips(item,reference).map(pair => [pair.clip.id,pair.referenceClip.id]), [['idle','idle'],['move','move']]);
  const onlyIdle = {...reference, clips:[reference.clips[1]]};
  assert.equal(comparisonClips(item,onlyIdle)[1].referenceClip, undefined);
});

test('同帧两轨共用包围框并保留各自世界坐标', () => {
  const bounds=combinedBounds([[-50,-80,10,4],[-20,-90,60,10]]);
  assert.deepEqual(bounds,[-50,-90,60,10]);
  const camera=cameraFor(bounds,320,240);
  assert.deepEqual(point(camera,5,-40),[160,120]);
  const sameCamera=cameraFor(bounds,320,240);
  assert.deepEqual(point(camera,0,0),point(sameCamera,0,0));
});

test('直达链接只选择素材目录中存在的角色', () => {
  const characters=[{id:'ruby_rose'},{id:'ruby_rose_v2'}];
  assert.equal(linkedCharacter('?item=ruby_rose_v2',characters),'ruby_rose_v2');
  assert.equal(linkedCharacter('?item=unknown',characters),'');
  assert.equal(linkedCharacter('',characters),'');
});


const {normalizeDirectionAngle, dialAngleAt, dialKeyAngle, continuousDirectionFrame, geometryForDraw} = globalThis.CharacterPreviewMath;
function continuousFixture(mirrorWithTarget = true) {
  const clip = sampledAttackFixture();
  const base = [{draws: [{type: 'mesh', texture: 'right', transform: [1,0,0,1,0,0],
    vertices: [0,0,1,0,0,1], uvs: [0,0,1,0,0,1], indices: [0,1,2]}]}, {draws: []}];
  clip.attackDirections.variants.right.frames = base;
  const zero6 = [0,0,0,0,0,0], zeroVertices = [0,0,0,0,0,0];
  clip.attackDirections.continuous = {version: 1, basis: 'cos-sin-sin2', mirrorWithTarget,
    facingThreshold: .13, bounds: [-120,-120,120,120], frames: [{overrides:[{draw:0,
      transform: [[0,0,0,0,3,7], [1,0,0,1,2,0], [0,1,-1,0,0,4], zero6],
      vertices: [[0,0,1,0,0,1], zeroVertices, [0,0,2,0,0,3], zeroVertices]}]}, {overrides:[]}]};
  return clip;
}

test('圆盘保留任意角度，中心死区不跳转，键盘微调不吸附八向', () => {
  const bounds = {left:10,top:20,width:100,height:100};
  const radians = 13.7 * Math.PI / 180;
  assert.ok(Math.abs(dialAngleAt(60+40*Math.cos(radians),70+40*Math.sin(radians),bounds,0)-13.7)<1e-10);
  assert.equal(dialAngleAt(61,70,bounds,13.7),13.7);
  assert.equal(normalizeDirectionAngle(-90),270);
  assert.equal(normalizeDirectionAngle(720),0);
  assert.equal(dialKeyAngle(359,'ArrowRight'),0);
  assert.equal(dialKeyAngle(.2,'ArrowLeft'),359.2);
  assert.ok(Math.abs(dialKeyAngle(13.7,'ArrowDown',true)-23.7)<1e-10);
  assert.equal(dialKeyAngle(13.7,'Home'),0);
  assert.equal(dialKeyAngle(13.7,'End'),359);
  assert.equal(dialKeyAngle(13.7,'Space'),null);
  for (const key of ['altKey','ctrlKey','metaKey']) assert.equal(dialKeyAngle(13.7,'ArrowLeft',false,{[key]:true}),null);
});

test('连续模型只求当前帧源系数，保留源数据和原时间轴', () => {
  const clip = continuousFixture(false); prepareAttackDirections(clip);
  const before = structuredClone(clip);
  const degrees = 13.7, angle=degrees*Math.PI/180;
  const state = attackDirectionState(clip,degrees);
  assert.equal(state.applicable,true); assert.equal(state.continuous,true); assert.equal(state.angle,degrees);
  const {frame,facing}=continuousDirectionFrame(clip,degrees,0);
  assert.equal(facing,1);
  const actual=frame.draws[0];
  assert.ok(Math.abs(actual.transform[0]-Math.cos(angle))<1e-10);
  assert.ok(Math.abs(actual.transform[1]-Math.sin(angle))<1e-10);
  assert.ok(Math.abs(actual.transform[4]-(3+2*Math.cos(angle)))<1e-10);
  assert.ok(Math.abs(actual.vertices[2]-(1+2*Math.sin(angle)))<1e-10);
  assert.equal(actual.texture,'right'); assert.equal(actual.indices,clip.attackDirections.variants.right.frames[0].draws[0].indices);
  assert.equal(attackDirectionBounds(clip,clip.bounds,true),clip.attackDirections.continuous.bounds);
  assert.deepEqual(continuousDirectionFrame(clip,0,0).frame,continuousDirectionFrame(clip,360,0).frame);
  assert.deepEqual(continuousDirectionFrame(clip,31.25,1).frame,{draws:[]});
  assert.deepEqual(clip,before);
  assert.equal(attackDirectionFrames(clip,'original'),clip.frames);
});

test('连续角度使用源面向阈值与上一面向，独立镜像不改变逻辑角', () => {
  const clip = continuousFixture(); prepareAttackDirections(clip);
  const result=continuousDirectionFrame(clip,166.3,0);
  assert.equal(result.facing,-1);
  const sourceAngle=(180-166.3)*Math.PI/180;
  assert.ok(Math.abs(result.frame.draws[0].transform[0]-Math.cos(sourceAngle))<1e-10);
  assert.equal(attackDirectionState(clip,90,-1).facing,-1);
  assert.equal(attackDirectionState(clip,90,1).facing,1);
  assert.equal(continuousDirectionFrame(clip,90,0,-1).facing,-1);
  clip.attackDirections.continuous.facingThreshold=1/120;
  assert.equal(attackDirectionState(clip,89, -1).facing,1);
  clip.attackDirections.continuous.facingThreshold=.13;
  assert.equal(attackDirectionState(clip,89,-1).facing,-1);
  const matrix=result.frame.draws[0].transform;
  const regular=multiply(cameraFor(clip.attackDirections.continuous.bounds,600,300),[-1,0,0,1,0,0]);
  const mirror=multiply(cameraFor(clip.attackDirections.continuous.bounds,600,300,1,true),[-1,0,0,1,0,0]);
  assert.ok(Math.abs(point(multiply(regular,matrix),0,0)[0]+point(multiply(mirror,matrix),0,0)[0]-600)<1e-10);
});

test('连续方向缺失或损坏时明确报告，不能退回最近八向', () => {
  const old=sampledAttackFixture();
  assert.equal(attackDirectionState(old,13.7).applicable,false);
  assert.match(attackDirectionState(old,13.7).label,/连续方向数据/);
  assert.equal(attackDirectionFrames(old,13.7),old.frames);
  assert.throws(()=>continuousDirectionFrame(old,13.7,0),/连续方向数据/);
  let bad=continuousFixture();bad.attackDirections.continuous.frames.pop();
  assert.throws(()=>prepareAttackDirections(bad),/连续方向数据结构/);
  bad=continuousFixture();bad.attackDirections.continuous.frames[0].overrides[0].draw=99;
  assert.throws(()=>prepareAttackDirections(bad),/绘制索引/);
  bad=continuousFixture();bad.attackDirections.continuous.frames[0].overrides[0].vertices[0].push(NaN);
  assert.throws(()=>prepareAttackDirections(bad),/vertices系数/);
  bad=continuousFixture();bad.attackDirections.continuous.version=2;
  assert.throws(()=>prepareAttackDirections(bad),/版本不支持/);
  const idle={id:'Idle',frames:[{draws:[]}]};
  assert.equal(attackDirectionState(idle,13.7).label,'待机保持原姿态；方向仅用于攻击');
});

test('共享几何缓存命中后仍使用当前角度刀光顶点，UV/索引/缓冲复用', () => {
  const clip=continuousFixture(false); prepareAttackDirections(clip);
  const base=clip.attackDirections.variants.right.frames[0].draws[0];
  base.geometry={vertices:base.vertices,uvs:base.uvs,indices:base.indices};
  const cache=new WeakMap(); const native=geometryForDraw(base,null,cache);
  const one=continuousDirectionFrame(clip,13.7,0).frame.draws[0];
  const two=continuousDirectionFrame(clip,91.2,0).frame.draws[0];
  const g1=geometryForDraw(one,null,cache),g2=geometryForDraw(two,null,cache);
  assert.equal(g1.vertices,one.vertices);assert.equal(g2.vertices,two.vertices);
  assert.notDeepEqual(g1.vertices,g2.vertices);
  assert.equal(g1.buffer,native.buffer);assert.equal(g2.indices,native.indices);assert.equal(g1.uvs,native.uvs);
  assert.equal(geometryForDraw(base,null,cache),native);
  assert.equal(native.vertices,base.vertices);
});

test('圆盘在预览区右上绝对定位，原工具条不留离散方向下拉框', () => {
  const fs=require('node:fs'),path=require('node:path');
  const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
  const css=fs.readFileSync(path.join(__dirname,'style.css'),'utf8');
  assert.match(html,/<main>\s*<aside id="direction-panel"/);
  assert.doesNotMatch(html,/<select id="attack-direction"/);
  assert.match(css,/\.direction-panel\{position:absolute;top:[^;]+;right:/);
  assert.match(html,/aria-label="攻击方向圆盘"/);
});


function dynamicMeshFixture() {
  const clip=continuousFixture(false);
  const bodyA={type:'sprite',node:'bodyA',transform:[1,0,0,1,0,0]},bodyB={type:'sprite',node:'bodyB',transform:[1,0,0,1,0,0]};
  clip.attackDirections.variants.right.frames[0].draws=[bodyA,{type:'mesh',node:'oldTrail',vertices:[0,0],transform:[1,0,0,1,0,0]},bodyB];
  const z=[0,0,0,0,0,0,0,0];
  const quad=(vertices,moving=false)=>({vertices:[vertices,z,moving?[0,5,0,5,0,5,0,5]:z,z],
    uvs:[0,0,1,0,1,1,0,1],colors:[1,1,1,.2,1,1,1,.3,1,1,1,.4,1,1,1,.5],indices:[0,1,2,0,2,3]});
  const template=node=>({type:'mesh',node,texture:'trail-only',transform:[1,0,0,1,0,0],color:[1,1,1,1],layer:'effect'});
  clip.attackDirections.continuous.frames[0]={overrides:[],dynamicMeshes:[{remove:[1],cutoff:-2,
    rear:{template:template('Rear'),insert:0},front:{template:template('Front'),insert:1},
    segments:[quad([0,-4,1,-4,1,-3,0,-3],true),quad([0,0,1,0,1,1,0,1])]}]};
  return clip;
}

test('动态刀光按源阈值逐整quad分层，保留源年龄顺序和前后插槽', () => {
  const clip=dynamicMeshFixture();prepareAttackDirections(clip);const before=structuredClone(clip);
  const zero=continuousDirectionFrame(clip,0,0).frame.draws;
  assert.deepEqual(zero.map(draw=>draw.node),['Rear','bodyA','Front','bodyB']);
  assert.equal(zero[0].vertices.length,8);assert.equal(zero[2].vertices.length,8);
  const up=continuousDirectionFrame(clip,90,0).frame.draws;
  assert.deepEqual(up.map(draw=>draw.node),['bodyA','Front','bodyB']);
  assert.equal(up[1].vertices.length,16);assert.equal(up[1].indices.length,12);
  assert.deepEqual(up[1].indices,[0,1,2,0,2,3,4,5,6,4,6,7]);
  assert.equal(up[1].vertices[1],1);assert.equal(up[1].vertices[9],0);
  assert.equal(up[1].colors[3],.2);assert.equal(up[1].colors[19],.2);
  assert.deepEqual(up[1].uvs,[0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1]);
  const cache=new WeakMap();const g0=geometryForDraw(zero[0],null,cache);const g1=geometryForDraw(up[1],null,cache);
  assert.equal(g0.indices.length,6);assert.equal(g1.indices.length,12);assert.equal(g1.vertices,up[1].vertices);
  assert.deepEqual(clip,before);assert.ok(clipTextureIds(clip).has('trail-only'));
});

test('动态刀光层序使用相同core槽时先Rear再Front，阈值边界归Front', () => {
  const clip=dynamicMeshFixture();
  const group=clip.attackDirections.continuous.frames[0].dynamicMeshes[0];
  group.front.insert=0;group.cutoff=-3;
  prepareAttackDirections(clip);
  const draws=continuousDirectionFrame(clip,0,0).frame.draws;
  assert.deepEqual(draws.map(draw=>draw.node),['Front','bodyA','bodyB']);
  assert.equal(draws[0].vertices.length,16);
  group.cutoff=-2;
  assert.deepEqual(continuousDirectionFrame(clip,0,0).frame.draws.map(draw=>draw.node),['Rear','Front','bodyA','bodyB']);
});

test('动态刀光合同损坏时拒绝层序和quad假成功', () => {
  let clip=dynamicMeshFixture();clip.attackDirections.continuous.frames[0].dynamicMeshes[0].remove.push(1);
  assert.throws(()=>prepareAttackDirections(clip),/移除索引/);
  clip=dynamicMeshFixture();clip.attackDirections.continuous.frames[0].dynamicMeshes[0].front.insert=3;
  assert.throws(()=>prepareAttackDirections(clip),/层序越界/);
  clip=dynamicMeshFixture();clip.attackDirections.continuous.frames[0].dynamicMeshes[0].segments[0].vertices[2][0]=NaN;
  assert.throws(()=>prepareAttackDirections(clip),/quad不完整/);
  clip=dynamicMeshFixture();clip.attackDirections.continuous.frames[0].dynamicMeshes[0].rear.template.geometryId='old';
  assert.throws(()=>prepareAttackDirections(clip),/层序不完整/);
});


const {DIRECTION_DEBUG_POINTS,directionDebugFrame,projectDirectionDebug,directionDebugPointGroups}=globalThis.CharacterPreviewMath;
function debugFixture(){
 const clip=continuousFixture(true),z=[0,0];
 const original={parent:[1,2],pivot:[3,4],mountedPivot:[3,-6],nativeGrip:[5,6],grip:[7,8],weaponOrigin:[9,10]};
 const coefs=Object.fromEntries(DIRECTION_DEBUG_POINTS.map(({key})=>[key,[original[key],z,z,z]]));
 clip.directionDebug={version:1,binding:{weapon:'Visual/HandRight/Sword',parent:'Visual/HandRight',frame:'Visual',mode:'rest_grip',localGrip:[-34,-.5],verticalOffset:[0,-10]},
  frames:[original,original],continuous:{version:1,basis:'cos-sin-sin2',mirrorWithTarget:true,facingThreshold:.13,frames:[coefs,coefs]}};
 return clip;
}

test('定向锚点按当前帧原值/源模型求值，原动作和原draws不变',()=>{
 const clip=debugFixture(),before=structuredClone(clip);
 const raw=directionDebugFrame(clip,'original',0);
 assert.equal(raw.available,true);assert.equal(raw.targetAngle,null);assert.equal(raw.binding.mode,'rest_grip');
 assert.deepEqual(raw.points,clip.directionDebug.frames[0]);
 const actual=directionDebugFrame(clip,13.7,0);
 assert.equal(actual.available,true);assert.equal(actual.targetAngle,13.7);assert.equal(actual.facing,1);
 assert.deepEqual(actual.points,raw.points);
 const next=directionDebugFrame(clip,180,1);
 for(const info of DIRECTION_DEBUG_POINTS)assert.deepEqual(next.points[info.key],[-raw.points[info.key][0],raw.points[info.key][1]]);
 assert.deepEqual(clip,before);
});

test('左身锚点只反射一次，目标箭头仍朝世界目标；全局镜像仅改画面',()=>{
 const clip=debugFixture();
 const result=directionDebugFrame(clip,180,0);
 assert.equal(result.facing,-1);assert.deepEqual(result.points.grip,[-7,8]);
 const bounds=[-100,-100,100,100],settings={zoom:1,mirror:false};
 const normal=projectDirectionDebug(result,bounds,600,300,settings,1);
 assert.deepEqual(normal.screenPoints.grip,point(cameraFor(bounds,600,300),-7,8));
 assert.ok(normal.target.to[0]<normal.target.from[0]);
 const mirrored=projectDirectionDebug(result,bounds,600,300,{zoom:1,mirror:true},1);
 assert.ok(mirrored.target.to[0]>mirrored.target.from[0]);
 assert.deepEqual(mirrored.points,result.points);
 for(const info of DIRECTION_DEBUG_POINTS)assert.ok(Math.abs(normal.screenPoints[info.key][0]+mirrored.screenPoints[info.key][0]-600)<1e-10);
 const up=projectDirectionDebug(directionDebugFrame(clip,270,0),bounds,600,300,settings,1);
 assert.ok(up.target.to[1]<up.target.from[1]);
});

test('定向锚点遵守各自源面向阈值、上下迟滞和DPR缩放，不另造相机',()=>{
 const clip=debugFixture();
 assert.equal(directionDebugFrame(clip,90,0,-1).facing,-1);
 assert.equal(directionDebugFrame(clip,90,0,1).facing,1);
 assert.equal(directionDebugFrame(clip,89,0,-1).facing,-1);
 clip.attackDirections.continuous.facingThreshold=1/120;
 clip.directionDebug.continuous.facingThreshold=1/120;
 assert.equal(directionDebugFrame(clip,89,0,-1).facing,1);
 const raw=directionDebugFrame(clip,13.7,0),bounds=[-100,-100,100,100];
 const one=projectDirectionDebug(raw,bounds,400,200,{zoom:1.2,mirror:false},1);
 const two=projectDirectionDebug(raw,bounds,800,400,{zoom:1.2,mirror:false},2);
 for(const info of DIRECTION_DEBUG_POINTS)assert.deepEqual(two.screenPoints[info.key],one.screenPoints[info.key].map(value=>value*2));
 assert.ok(Math.abs(Math.hypot(two.target.to[0]-two.target.from[0],two.target.to[1]-two.target.from[1])-60)<1e-10);
});

test('缺失/坏锚点独立提示，不把未方向画面伪装成已定向',()=>{
 assert.match(directionDebugFrame({frames:[{draws:[]}]},13.7,0).reason,/尚无定向锚点/);
 let clip=debugFixture();delete clip.directionDebug.frames[0].mountedPivot;
 assert.equal(directionDebugFrame(clip,'original',0).available,false);
 clip=debugFixture();clip.directionDebug.continuous.frames[0].grip[1]=[NaN,0];
 assert.equal(directionDebugFrame(clip,13.7,0).available,false);
 clip=debugFixture();delete clip.attackDirections.continuous;
 const raw=directionDebugFrame(clip,13.7,0);
 assert.equal(raw.available,true);assert.match(raw.note,/方向未施加/);assert.equal(raw.targetAngle,null);
 assert.deepEqual(raw.points,clip.directionDebug.frames[0]);
});

test('共点只合并标识，六点源坐标和明显补偿段保持独立',()=>{
 const clip=debugFixture(),raw=directionDebugFrame(clip,'original',0);
 raw.points.nativeGrip=[3,4];raw.points.grip=[3,-6];
 const result=projectDirectionDebug(raw,[-100,-100,100,100],400,200,{zoom:1,mirror:false},1);
 const groups=directionDebugPointGroups(result.screenPoints);
 assert.ok(groups.some(group=>group.items.some(item=>item.key==='pivot')&&group.items.some(item=>item.key==='nativeGrip')));
 assert.notDeepEqual(result.screenPoints.pivot,result.screenPoints.mountedPivot);
 assert.deepEqual(raw.points.pivot,[3,4]);assert.deepEqual(raw.points.mountedPivot,[3,-6]);
});

test('锚点开关默认关闭，叠层只读且不创建额外播放器',()=>{
 const fs=require('node:fs'),path=require('node:path');const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');
 const checkbox=html.match(/<input\b[^>]*id="direction-debug"[^>]*>/)?.[0];
 assert.ok(checkbox);assert.doesNotMatch(checkbox,/\bchecked\b/);
 const css=fs.readFileSync(path.join(__dirname,'style.css'),'utf8');
 assert.match(css,/\.direction-debug-canvas\{position:absolute;inset:0;z-index:2;pointer-events:none\}/);
 assert.equal((html.match(/id="timeline"/g)||[]).length,1);
});


test('切片载入入口立即清空旧调试位图与详情，失败/不可见期间无旧点',()=>{
 const {clearDirectionDebugView}=globalThis.CharacterPreviewMath;
 let width=600,bitmap='old-action-markers';
 const canvas={hidden:false};Object.defineProperty(canvas,'width',{get:()=>width,set:value=>{width=value;bitmap='';}});
 const view={debugCanvas:canvas,debugLegend:{hidden:false},debugStatus:{hidden:false,textContent:'old status'},
  debugInfo:{hidden:false,textContent:'old binding'},canvas:{oldImage:'preserve'},time:1.23};
 clearDirectionDebugView(view);
 assert.equal(bitmap,'');assert.equal(width,600);
 for(const key of ['debugCanvas','debugLegend','debugStatus','debugInfo'])assert.equal(view[key].hidden,true);
 assert.equal(view.debugStatus.textContent,'');assert.equal(view.debugInfo.textContent,'');
 assert.deepEqual(view.canvas,{oldImage:'preserve'});assert.equal(view.time,1.23);
 const fs=require('node:fs'),path=require('node:path'),source=fs.readFileSync(path.join(__dirname,'viewer.js'),'utf8');
 const load=source.slice(source.indexOf('    async load(info) {'),source.indexOf('    renderReferences(info) {'));
 assert.ok(load.indexOf('clearDirectionDebugView(this)')>0);
 assert.ok(load.indexOf('clearDirectionDebugView(this)')<load.indexOf('if (!this.visible)'));
 assert.ok(load.indexOf('clearDirectionDebugView(this)')<load.indexOf('await this.app.store.getClip(info)'));
 assert.match(source,/b.mode==='native_grip'\?'跟随原生握点':'绑定握点'/);
});

test('定向锚点使用完整名称，多个重合点也能分别辨认', () => {
  assert.deepEqual(DIRECTION_DEBUG_POINTS.map(point=>point.label),
    ['父节点原点','补偿前转轴','补偿后转轴','原动画握点','定向后握点','武器根节点']);
});
test('两版花瓣突进保持同样的原轨迹提示', () => {
  for (const angle of [90, 143.5, 270]) {
    assert.deepEqual(attackDirectionState({id:'petal_burst_flow'},angle),
      attackDirectionState({id:'petal_burst'},angle));
  }
});

test('花瓣突进特写在螺旋前退出，保留镜像、地面锚点与时间轴边界', () => {
  const {burstShot} = globalThis.CharacterPreviewMath;
  const frame = {draws:[{node:'Head/Eyes',transform:[1,0,0,1,390,80]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,503,111]}]};
  const shot = (tick,sign=1) => burstShot(tick,frame,[sign,0,0,1,0,0],480,228);
  assert.equal(shot(0),null);
  assert.equal(shot(239),null);
  assert.equal(shot(40).portrait,1);
  assert.equal(shot(73).portrait,0);
  for (let i=20;i<=204;i++) {
    const a=shot(i).camera,b=shot(i,-1).camera;
    assert.ok(Math.abs(a[4]+b[4]-480)<1e-6);
    assert.equal(a[0],-b[0]);
  }
  assert.equal(shot(165).punch,1);
  assert.equal(shot(171).punch,0);
});

test('突进尘浪、斩光分别锁定起点和接触点，镜像与逐帧回放不改时序', () => {
  const {burstLayers} = globalThis.CharacterPreviewMath;
  const frames=[{draws:[
    {node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,383,111]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,503,111]}]}];
  const fx=(t,sign=1)=>burstLayers(t,frames,[sign,0,0,1,sign===1?0:960,0]);
  assert.equal(fx(88),null);
  assert.equal(fx(95).impact,0);
  assert.equal(fx(96).launch,1);
  assert.deepEqual(fx(96).contact,[503,80]);
  assert.deepEqual(fx(96,-1).origin,[577,111]);
  assert.equal(fx(124).launch,0);
  assert.deepEqual(Array.from({length:175},(_,i)=>i).filter(t=>fx(t)?.impact===1),[96,122,129,136,143,150,157,165]);
  assert.equal(fx(175),null);
  assert.deepEqual(fx(96).origin,[383,111]);
});

test('穿身气浪从起点推进，经过假人后衰减，倒放不依赖上一帧', () => {
  const {burstWaveAt} = globalThis.CharacterPreviewMath;
  assert.equal(burstWaveAt(89),null);
  assert.equal(burstWaveAt(124),null);
  const contact=burstWaveAt(96);
  assert.ok(contact.height>.8 && contact.front<120);
  assert.ok(burstWaveAt(100).front>120);
  for(let tick=91;tick<124;tick++) {
    const wave=burstWaveAt(tick);
    assert.ok(wave.front>burstWaveAt(tick-1).front);
    assert.ok(wave.opacity>0 && wave.opacity<=1);
  }
  assert.ok(burstWaveAt(123).opacity<.1);
  assert.deepEqual(burstWaveAt(96),contact);
});

test('露比立绘只用于默认造型，隐藏或试穿时仍显示实时骨骼', () => {
  const {useBurstPortrait}=globalThis.CharacterPreviewMath;
  assert.equal(useBurstPortrait({}),true);
  assert.equal(useBurstPortrait({hideWeapons:true}),false);
  assert.equal(useBurstPortrait({hideClothes:true}),false);
  assert.equal(useBurstPortrait({},new Set(['clothes'])),false);
  assert.equal(useBurstPortrait({},new Set(['helmet'])),false);
  assert.equal(useBurstPortrait({hideHelmet:true},new Set(['helmet'])),true);
});

test('花瓣之舞：特写、回旋、两次命中和首尾固定镜头', () => {
  const {danceShot}=globalThis.CharacterPreviewMath;
  const frame={draws:[
    {node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,383,111]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,487,111]}
  ]};
  const shot=(t,sign=1,art=true,zoom=1)=>danceShot(t,frame,[sign*zoom,0,0,zoom,sign<0?480:0,0],480,228,art,zoom);
  assert.deepEqual(shot(0).camera,shot(281).camera);
  assert.equal(shot(224).afterglow,1);
  assert.equal(shot(281).afterglow,0);
  assert.equal(shot(12).portrait,0);
  assert.equal(shot(12,1,false).portrait,0);
  assert.equal(shot(78).punch,0);
  assert.ok(shot(150).punch>0);
  for(let i=184;i<=281;i++){
    assert.equal(shot(i).stage,0);
    assert.deepEqual(shot(i).camera,[1.25,0,0,1.25,-60,-28.5]);
  }
  assert.equal(shot(234).punch,0);
  assert.equal(shot(78,1,true,2).camera[3],shot(78).camera[3]*2);
  for(let i=1;i<277;i++){
    assert.ok(Math.abs(shot(i).contact[0]+shot(i,-1).contact[0]-480)<1e-6);
  }
});

test('单体斩切独立剪辑，保留原采样和假人反应，去除回旋拖尾',()=>{
  const {singleCutClip}=globalThis.CharacterPreviewMath;
  const base={frames:Array.from({length:282},(_,tick)=>({draws:
    ['Hero/Body','Hero/PetalBurstVFX/Wind/Arc','Target'].map(node=>({node,tick,transform:[1,0,0,1,0,0]}))}))};
  const clip=singleCutClip(base);
  assert.equal(clip.frames.length,114);
  assert.equal(clip.duration,113/60);
  assert.deepEqual(clip.events.map(e=>Math.round(e.time*60)),[15,30,48,60,65,69,72,80,82,98,104]);
  assert.equal(clip.frames[30].draws[0].tick,150);
  assert.equal(clip.frames[42].draws[0].tick,162);
  assert.equal(clip.frames[82].pose,224);
  assert.ok(clip.frames.slice(0,80).every(f=>f.draws.length===2));
  assert.equal(base.frames[131].draws[0].transform[4],0);
  for(let i=21;i<=72;i++)assert.equal(clip.frames[i].pose,94+2*(i-20));
  assert.deepEqual(clip.frames.slice(72,81).map(f=>f.pose),[198,201,205,208,211,214,218,221,222]);
  assert.equal(clip.frames.at(-1).pose,281);
});

test('末圈先顺转再从下方逆向回摆，保持反握至回切',()=>{
  const nodes=['Sword/Lever/Art0','Sword/EdgeEnd/Art0','Sword/Tip','Hips/Chest/Head/Face','Hips/Chest/Body','Hips/Chest/Head/Eyes'];
  const draws=nodes.map((name,i)=>({node:'Hero/BoneSweep/Skeleton2D/'+name,
    transform:[1,0,0,1,...[[0,0],[-45,5],[45,15],[0,-6],[0,0],[6,-6]][i]]}));
  const {frames}=globalThis.CharacterPreviewMath.singleCutClip({frames:Array(282).fill({draws})});
  assert.deepEqual(frames[21].draws,draws);
  // 翻面可改变朝向，不能压扁刀头。所有采样检查两条轴和三个定位点的间距。
  const distance=(a,b)=>Math.hypot(a[4]-b[4],a[5]-b[5]);
  for(const [i,frame] of frames.entries()){
    const parts=draws.slice(0,3).map(src=>frame.draws.find(d=>d.node===src.node).transform);
    for(const [k,m] of parts.entries()){
      assert.ok(Math.abs(Math.hypot(m[0],m[1])-1)<1e-6,'横轴 '+i);
      assert.ok(Math.abs(Math.hypot(m[2],m[3])-1)<1e-6,'纵轴 '+i);
      assert.ok(Math.abs(m[0]*m[2]+m[1]*m[3])<1e-6,'剪切 '+i);
      const j=(k+1)%3;
      assert.ok(Math.abs(distance(m,parts[j])-distance(draws[k].transform,draws[j].transform))<1e-6,'分件间距 '+i);
    }
  }
  const hand=i=>frames[i].draws[0].transform;
  const tail=i=>frames[i].draws[1].transform;
  const side=i=>hand(i)[0]*hand(i)[3]-hand(i)[1]*hand(i)[2];
  for(let i=56;i<108;i++){
    assert.ok(Math.abs(Math.hypot(hand(i)[4]-tail(i)[4],hand(i)[5]-tail(i)[5])-Math.hypot(45,5))<1e-6);
    assert.ok(Math.abs(Math.abs(side(i))-1)<1e-6);
    if(i>=65 && i<=101)assert.ok(side(i)<-.999);
  }
  assert.ok(hand(60)[4]<tail(60)[4] && hand(60)[5]>tail(60)[5]);
  const angle=i=>Math.atan2(hand(i)[5]-tail(i)[5],hand(i)[4]-tail(i)[4])*180/Math.PI;
  for(const [i,degrees] of [[58,144],[60,144],[63,74],[65,74],[67,26],[69,-18],[72,-22]]){
    assert.ok(Math.abs(angle(i)-degrees)<1e-5,'回摆角度 '+i);
  }
  for(let i=57;i<108;i++){
    const delta=angle(i)-angle(i-1);
    assert.ok(Math.abs(delta)<30,'相邻采样不可跳转 '+i);
    if(i<=58 || i>101)assert.ok(delta>=-1e-6);
    if(i>58 && i<=72)assert.ok(delta<=1e-6,'低位逆向回摆 '+i);
    if(i>72 && i<=101)assert.ok(Math.abs(delta)<1e-6);
    if(i<=67)assert.ok(hand(i)[5]>tail(i)[5],'镰头不得绕过头顶 '+i);
  }
  assert.ok(hand(72)[4]>tail(72)[4] && hand(72)[5]<tail(72)[5]);
  // The middle of the rear handle stays at the authored hand position,
  // even as the whole assembly recoils. No enlargement of the blade.
  for(const [i,x,y] of [[72,19,-8],[80,19,-8],[82,13,-8],[85,-2,-11],[101,0,-9]]){
    assert.ok(Math.abs((hand(i)[4]+tail(i)[4])/2-x)<1e-6);
    assert.ok(Math.abs((hand(i)[5]+tail(i)[5])/2-y)<1e-6);
  }
  assert.ok(hand(72)[4]>39);
  assert.equal(hand(65)[4],7);
  for(const [i,degrees,sign] of [[0,-180,-1],[14,-111,-1],[48,113,1],[55,130,1],
    [105,53,-1],[108,67,1],[112,136,1],[113,149,-1]]){
    assert.ok(Math.abs(Math.sin((angle(i)-degrees)*Math.PI/360))<1e-6,'镰杆朝向 '+i);
    assert.equal(Math.sign(side(i)),sign,'弯刃所在侧 '+i);
  }
  const facing=i=>frames[i].draws.find(d=>d.node.endsWith('/Head/Face')).transform[0];
  assert.equal(facing(7),1);
  for(let i=8;i<=17;i++)assert.equal(facing(i),-1);
  assert.equal(facing(18),1);
  assert.deepEqual(hand(14).slice(4),[13,-13]);
  assert.deepEqual(frames[14].draws,frames[15].draws);
  assert.equal(frames[14].draws.at(-1).node.endsWith('/Head/Eyes'),true);
  for(let i=32;i<=58;i++){
    const delta=(angle(i)-angle(i-1)+360)%360;
    assert.ok(delta>0 && delta<=30,'旋镰连续性 '+i);
  }
  assert.deepEqual(draws[0].transform,[1,0,0,1,0,0]);
  for(const frame of frames.slice(72,102)){
    const [grip,butt,tip,,,eyes]=frame.draws.map(d=>d.transform.slice(4));
    assert.ok(Math.abs(Math.hypot(tip[0]-butt[0],tip[1]-butt[1])-Math.hypot(90,10))<1e-6);
    assert.ok(eyes[0]<0);
    if(frame.pose===245){assert.ok(tip[1]<grip[1] && grip[1]<butt[1]);}
  }
  const pose=frames[98].draws;
  assert.ok(pose[2].transform[5]<pose[0].transform[5] && pose[1].transform[5]>pose[0].transform[5]);
});

test('回旋层跟随施放者刃口，接敌前展开、两圈之间连续，退场后不进入架镰',()=>{
  const {spinPhase}=globalThis.CharacterPreviewMath;
  const frame={draws:[{node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,432,111]},
    {node:'Hero/BotFronBlade2/Art0',transform:[1,0,0,1,487,93]}]};
  const at=i=>spinPhase(i,frame);
  assert.equal(at(20),null);
  assert.ok(at(23).coverage<at(30).coverage);
  assert.equal(at(30).angle,0);
  assert.ok(at(39).coverage>.9);
  assert.ok(at(48).coverage>at(30).coverage);
  assert.ok(at(58).alpha<at(48).alpha);
  assert.equal(at(59),null);
  assert.equal(spinPhase(30,{draws:[]}),null);
  frame.draws[1].transform[4]=432;frame.draws[1].transform[5]=137;
  assert.equal(at(34).angle,Math.PI/2);
});

test('双旋接敌锁根，架镰不挪步，保留后坐位移与世界命中特效',()=>{
  const {singleCutClip}=globalThis.CharacterPreviewMath;
  const nodes=['Hero/BoneSweep/Skeleton2D/Shadow','Hero/Body','Hero/PetalBurstVFX/Wind/Rose0','Target'];
  const base={frames:Array.from({length:282},(_,t)=>({draws:nodes.map((node,k)=>({
    node,transform:[1,0,0,1,k>=2?487:(t<=222?t:222-3*(t-222))+k,111]
  }))}))};
  const frames=singleCutClip(base).frames;
  const x=(i,k)=>frames[i].draws.find(d=>d.node===nodes[k]).transform[4];
  for(let i=30;i<=80;i++){
    assert.equal(x(i,0),150);assert.equal(x(i,1),151);assert.equal(x(i,3),487);
  }
  assert.equal(x(82,0),144);assert.equal(x(82,2),487);
});

test('特写独占 46 拍，结束后才继续原动作，全部事件可往返定位',()=>{
  const {danceClock,dancePresentationTime}=globalThis.CharacterPreviewMath;
  const clip={frameCount:282,fps:60,duration:281/60};
  const played=[];
  for(let i=0;i<=327;i++){
    const {source,cut}=danceClock(i/60);
    const pose=frameAt(clip,source,false);
    if(cut>0 && cut<46)assert.equal(pose,14);
    if(played.at(-1)!==pose)played.push(pose);
  }
  assert.deepEqual(played,Array.from({length:282},(_,i)=>i));
  for(const tick of [0,12,14,15,23,42,78,114,150,222,224,281])
    assert.equal(frameAt(clip,danceClock(dancePresentationTime(tick/60)).source,false),tick);
});

test('花瓣之舞玻璃共用断边，只有最外圈是单边，逐帧回看不重排',()=>{
  const {fracturePane}=globalThis.CharacterPreviewMath;
  const pane=fracturePane(), edges=new Map();
  assert.deepEqual(pane,fracturePane());
  for(const {vertices} of pane) vertices.forEach((p,i)=>{
    const key=[p,vertices[(i+1)%vertices.length]].map(v=>v.join(',')).sort().join('|');
    edges.set(key,(edges.get(key)||0)+1);
  });
  assert.equal([...edges.values()].filter(n=>n===1).length,21);
  assert.ok([...edges.values()].every(n=>n<=2));
});

test('花瓣之舞特写保持约五倍头宽，双方同一地面、同一缩放，退场恢复战斗机位',()=>{
  const {dancePortraitRect,danceShot}=globalThis.CharacterPreviewMath;
  const frame={draws:[
    {node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,386,111]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,487,111]}
  ]};
  for(const [w,h] of [[405,228],[304,228],[990,228],[308,228],[462,260],[756,425],[240,228],[952,526]]){
    const {x,y,width,height,angle}=dancePortraitRect(w,h,1199/1312,22);
    const u=height/1312;
    const eyeX=x+513*u,eyeY=y+392*u;
    const stage=Math.min(w,h*1.88);
    const normalized=X=>.5+(X-w/2)/stage;
    assert.ok(Math.abs(normalized(eyeX)-.25)<.025);
    assert.ok(Math.abs(eyeY/h-.27)<.03);
    assert.ok(Math.abs(width/height-1199/1312)<1e-6);
    for(const sign of [1,-1]){
      const at=cut=>danceShot(14,frame,[sign,0,0,1,sign<0?w:0,0],w,h,true,1,cut);
      const shot=at(22), view=shot.camera;
      const [hx,hy]=point(view,386,111), [tx,ty]=point(shot.opponentView,487,111);
      const local=X=>sign>0?X:w-X;
      assert.ok(Math.abs(normalized(local(hx))-.32)<.015);
      assert.ok(Math.abs(normalized(local(tx))-.70)<.015);
      // Compare visible head outlines, not the unequal body proportions.
      const headRatio=500*u/(46.5*view[3]);
      assert.ok(headRatio>4.8 && headRatio<5.2);
      assert.equal(view[3],shot.opponentView[3]);
      assert.ok(Math.abs(hy-ty)<1e-6);
      assert.ok(hy/h>.82 && hy/h<.88);
      // Project the low eye, blade crest, face and shaft end in the held pose.
      const lowerEye=eyeY+u*(65*Math.sin(angle)+20*Math.cos(angle));
      const bladeTop=hy-76*view[3], buttEnd=hy+35*view[3];
      assert.ok(bladeTop>lowerEye+22*u && buttEnd<h);
      assert.ok(local(hx)-6*view[3]>eyeX && local(hx)<eyeX+235*u);
      assert.ok(hy-26*view[3]>eyeY+100*u);
      assert.equal(at(37).portrait,1);
      assert.equal(at(46).portrait,0);
      assert.deepEqual(at(0).camera,at(46).camera);
      assert.deepEqual(at(46).opponentView,at(46).camera);
      const off=danceShot(14,frame,[sign,0,0,1,sign<0?w:0,0],w,h,false,1,22);
      assert.deepEqual(off.camera,at(0).camera);
      assert.deepEqual(off.camera,off.opponentView);
      for(let i=1;i<46;i++){
        assert.deepEqual(at(i).camera,view);
        assert.deepEqual(at(i).opponentView,shot.opponentView);
      }
    }
  }
});

test('花瓣之舞用两方原生脚影校准同一条地面线，缩放与镜像不引入高差',()=>{
  const {danceShot}=CharacterPreviewMath;
  const feet=[[385.72223,111],[486.94,110.94]];
  const frame={draws:feet.map(([x,y],i)=>({
    node:i?'Dummy/Visual/Shadow':'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,x,y]
  }))};
  for(const sign of [1,-1])for(const zoom of [.4,1,1.5,2])for(let cut=1;cut<46;cut++){
    const {camera,opponentView}=danceShot(14,frame,[sign,0,0,1,0,0],730,411,true,zoom,cut);
    const [x,y]=point(camera,...feet[0]),[u,v]=point(opponentView,...feet[1]);
    assert.ok(Math.abs(y-v)<1e-6);
    assert.deepEqual(camera.slice(0,4),opponentView.slice(0,4));
    assert.ok((u-x)*sign>0);
  }
});

test('旋风终结的回切保留屏幕退距，固定假人不随跟拍漂移', () => {
  const {danceShot}=globalThis.CharacterPreviewMath;
  const sample=x=>({draws:[
    {node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,x,111]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,486.94,111]}
  ]});
  const frames={222:sample(443),224:sample(440),227:sample(427),234:sample(422)};
  for(const sign of [1,-1]) for(const zoom of [.7,1,1.5]){
    const at=t=>danceShot(t,frames[t],cameraFor([320,17,553,162],479,228,zoom,sign<0),479,228,true,zoom);
    const end=at(234),start=at(222);
    for(const [tick,delta] of [[224,3],[227,16],[234,21]]){
      const shot=at(tick);
      assert.deepEqual(shot.contact,start.contact);
      const dx=point(shot.camera,443-delta,111)[0]-point(start.camera,443,111)[0];
      assert.ok(Math.abs(dx+sign*delta*start.camera[3])<1e-6);
    }
    assert.deepEqual(at(234),end);
  }
});

test('三招分别绑定独立特写，旧卡不继承新卡演出',()=>{
  const {portraitFor}=globalThis.CharacterPreviewMath;
  assert.deepEqual(['petal_burst_flow','petal_dance_red','red_reaper','petal_dance'].map(portraitFor),
    ['ruby_burst','ruby_dance','ruby_reaper',undefined]);
});

test('月下连发按演出帧推进，短顿只冻结姿势，翻身后最后一发加重',()=>{
  const {reaperMoonBeat:beat,reaperMoonPose:pose,reaperTime}=CharacterPreviewMath;
  const src=f=>reaperTime((202+f)/60,true)*60;
  const close=(a,b)=>assert.ok(Math.abs(a-b)<1e-6);
  let last=201;
  for(let f=0;f<214;f++){
    const t=src(f), sampled=pose(t);
    close(beat(t).clock,f);
    assert.ok(sampled>=last-1e-6 && sampled<=t+1e-6);
    last=sampled;
  }
  for(const f of [19,45,71,92,118,147,164,209]){
    const fire=beat(src(f));
    close(fire.age,0);
    assert.ok(fire.shake>0 && fire.recoil>0);
    close(pose(src(f+1)),src(f));
    if(f<209){
      close(pose(src(f+7)),src(f+7));
      close(beat(src(f+12)).shake,0);
    }
  }
  close(pose(282),280);
  close(CharacterPreviewMath.reaperSourceTick(285/60-1e-10),285);
  close(CharacterPreviewMath.reaperSourceTick(284.8/60),284.8);
  assert.ok(beat(280).recoil>beat(src(19)).recoil);
  close(beat(src(110)).push,0);
  close(beat(src(114)).push,1);
  assert.equal(beat(285),null);
  assert.equal(pose(285),285);
});

test('月下发射点来自动作挂点，离刃后独立，固定机位和镜像不串位',()=>{
  const {reaperShot}=CharacterPreviewMath;
  const make=x=>({draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,517,111]},
    {node:'Hero/Weapon/bolts1/Art0',transform:[1,0,0,1,x,28]}]});
  for(const fixed of [false,true]){
    const at=sign=>reaperShot(282,make(576),[sign,0,0,1,sign<0?680:0,0],680,420,true,1,0,fixed,make(502));
    const a=at(1),b=at(-1);
    assert.deepEqual(a.moon.tracer,point(a.camera,502,28));
    assert.ok(Math.abs(a.moon.origin[0]+b.moon.origin[0]-680)<1e-6);
    assert.equal(a.moon.origin[1],b.moon.origin[1]);
    if(fixed){
      assert.deepEqual(a.camera,[1,0,0,1,0,0]);
      assert.deepEqual(a.moon.tracer,a.moon.origin);
    }else{
      assert.ok(a.moon.origin[0]>a.moon.tracer[0] && a.moon.origin[1]<a.moon.tracer[1]);
    }
  }
});

test('月下镜头和原片在同一帧硬切，云层独立连续移动',()=>{
  const {reaperMoonBeat,reaperTime,reaperReferenceAt,filmFrameAt,reaperShot}=CharacterPreviewMath;
  const times=Array.from({length:124},(_,i)=>Number((42.612785+i*.033333).toFixed(6)));
  const frames=times.map(time=>({time}));
  const used=new Set();
  for(let f=0;f<230;f++){
    const t=reaperTime((202+f)/60,true)*60;
    const seconds=reaperReferenceAt(t).seconds;
    const index=filmFrameAt(frames,seconds);
    if(index>=0)used.add(index);
    if(f>=214)continue;
    const beat=reaperMoonBeat(t);
    assert.equal(beat.push,f>=113?1:0);
    if(index>=0)assert.equal(times[index]>=times[56],Boolean(beat.push));
    if(f===112 || f===113){
      const fixed=reaperShot(t,{draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,517,111]}]},[1,0,0,1,0,0],680,420,true,1,0,true);
      assert.equal(fixed.push,0);
      assert.deepEqual(fixed.moon.cloud,beat.cloud);
    }
    if(f>0){
      const prev=reaperMoonBeat(reaperTime((201+f)/60,true)*60);
      assert.ok(beat.cloud.x<prev.cloud.x && beat.cloud.angle>prev.cloud.angle);
    }
  }
  assert.equal(used.size,times.length);
});

test('月下翻身保持支点，切镜、固定机位与镜像均在出斩后才下落',()=>{
  const {reaperShot,reaperLift}=CharacterPreviewMath;
  const frame={draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,517,111]}]};
  for(const sign of [-1,1])for(const fixed of [false,true]){
    for(let t=202;t<=285;t++){
      const s=reaperShot(t,frame,[sign,0,0,1,0,0],680,420,true,1,0,fixed);
      assert.equal(reaperLift(t),53);
      assert.ok(Math.abs((s.contact[1]-s.camera[5])/s.camera[3]-29)<1e-6);
      assert.ok(Math.abs((s.contact[0]-s.camera[4])/s.camera[0]-517)<1e-6);
    }
  }
  assert.ok(reaperLift(286)<53);
  assert.equal(reaperLift(305),0);
});

test('红色死神：闭眼蓄力、人物空帧、月下和收势共用原采样时钟',()=>{
  const {reaperShot}=globalThis.CharacterPreviewMath;
  const frame={draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,517,111]}]};
  const at=(t,sign=1,art=true)=>reaperShot(t,frame,[sign,0,0,1,sign<0?480:0,0],480,240,art);
  assert.equal(at(0),null);
  assert.equal(at(30).portrait,1);
  assert.equal(at(30,1,false).portrait,0);
  assert.equal(at(75).portrait,0);
  assert.equal(at(180).night,1);
  assert.equal(at(521),null);
  for(let t=1;t<423;t++){
    assert.ok(Math.abs(at(t).contact[0]+at(t,-1).contact[0]-480)<1e-6);
  }
});

test('花瓣之舞原片跟随单体斩切，特写插入与换握边界不串段',()=>{
  const at=CharacterPreviewMath.danceReferenceAt;
  const times=[...Array.from({length:14},(_,i)=>at(i,0)),
    ...Array.from({length:47},(_,i)=>at(14,i)),
    ...Array.from({length:99},(_,i)=>at(i+15,46))];
  assert.ok(times.every((x,i)=>!i || x.seconds>times[i-1].seconds));
  assert.equal(at(14,24).phase,'特写');
  assert.equal(at(30,0).phase,'横切');
  assert.equal(at(48,46).seconds,29.47);
  assert.equal(at(48,0).phase,'回旋');
  assert.equal(at(60,46).phase,'换握');
  assert.equal(at(64,0).seconds,30.57);
  assert.equal(at(65,0).seconds,30.63);
  assert.equal(at(69,0).seconds,30.83);
  assert.equal(at(72,0).seconds,30.88);
  assert.equal(at(113,46).phase,'终结');
});

test('花瓣之舞立绘全程从右向左，先快后慢再加速，前景脚点不跟着滑',()=>{
  const {dancePortraitRect,danceShot}=CharacterPreviewMath;
  const frame={draws:[{node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,200,100]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,490,110]}]};
  const rect=c=>dancePortraitRect(980,551,1199/1312,c);
  const holds=[3,8,24,32,43];
  for(const [i,c] of holds.entries()){
    assert.ok(Math.abs(rect(c).x-rect(24).x-[37,9,0,-5,-30][i])<.1);
    assert.equal(rect(c).y,rect(24).y);
  }
  for(let c=1;c<46;c++){
    assert.ok(rect(c).x<=rect(c-1).x);
    const shot=danceShot(14,frame,[1,0,0,1,0,0],980,551,true,1,c);
    assert.deepEqual(point(shot.camera,200,100),[980*.31,551*.852]);
    assert.equal(point(shot.opponentView,490,110)[1],551*.852);
  }
});

test('终结斩白芯先退，第88帧保留红斩面，第93帧余瓣独立退场',()=>{
  const light=globalThis.CharacterPreviewMath.finisherLight;
  assert.equal(light(1).white,1);
  assert.ok(light(5).white<.5 && light(5).red===1);
  assert.equal(light(10).red+light(10).wash,0);
  assert.ok(light(10).petals>.5);
  assert.equal(light(16).petals,0);
});

test('红色死神按实机推镜时长展开定格，源姿势可逆，原片止于转场',()=>{
  const {reaperTime,reaperReferenceAt}=CharacterPreviewMath;
  for(let t=0;t<=521;t++){
    assert.ok(Math.abs(reaperTime(reaperTime(t/60),true)-t/60)<1e-7);
    assert.ok(reaperReferenceAt(t).seconds<=reaperReferenceAt(t+1).seconds);
  }
  assert.equal(Math.round(reaperTime(234/60)*60),365);
  assert.equal(Math.round(reaperTime(521/60)*60),652);
  assert.equal(reaperReferenceAt(202).seconds,42.6);
  assert.equal(reaperReferenceAt(285).seconds,46.479413);
  assert.equal(reaperReferenceAt(521).seconds,49.12);
  assert.equal(reaperReferenceAt(393).rate,0);
});

test('三招五版按各自动作时码取已出现的原片截图，正放回拖都不提前换图',()=>{
  const {filmTime,filmFrameAt}=CharacterPreviewMath;
  const frames=[{time:26.12},{time:26.15},{time:26.19}];
  assert.deepEqual([26.10,26.12,26.18,26.19,26.14].map(t=>filmFrameAt(frames,t)),[-1,0,1,2,0]);
  for(const [id,end] of Object.entries({petal_dance_red:113,petal_dance:281,petal_burst:292,petal_burst_flow:292,red_reaper:521})){
    for(let i=1;i<=end;i++)assert.ok(filmTime(id,i,0)>=filmTime(id,i-1,0));
  }
  assert.equal(filmTime('petal_burst_flow',96),1.99);
  assert.equal(filmTime('petal_dance_red',14,26),26.667);
  assert.equal(filmTime('red_reaper',521),49.12);
});

test('压镰、斜闪、转白和月景均按原片实拍时点匹配，不混用起势与峰值',()=>{
  for(const [frame,seconds] of [[125,41.466],[142,41.700],[161,42],[173,42.2],[203,42.6]]){
    const at=CharacterPreviewMath.reaperReferenceAt(frame-1);
    assert.equal(at.seconds,seconds);
    assert.equal(CharacterPreviewMath.filmTime('red_reaper',frame-1),seconds);
  }
});

test('回身上挑沿用压镰接触点，随目标上移，镜像与缩放仍绑定目标',()=>{
  const {reaperShot,reaperImpactAt}=CharacterPreviewMath;
  const frame={draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,120,90]}]};
  for(const fixed of [false,true])for(const zoom of [.6,1,1.6]){
    const at=(t,sign=1)=>reaperShot(t,frame,[sign*zoom,0,0,zoom,sign>0?0:680,0],680,420,true,zoom,0,fixed);
    assert.equal(reaperImpactAt(at(124)),null);
    let last=80;
    for(let t=136;t<202;t++){
      const shot=at(t), [x,y]=shot.riseContact;
      const height=(y-shot.camera[5])/shot.camera[3];
      assert.ok(Math.abs(x+at(t,-1).riseContact[0]-680)<1e-6);
      assert.equal(x,shot.contact[0]);
      assert.ok(height<=last+1e-6);
      if(t===136)assert.ok(Math.abs(height-80)<1e-6);
      if(t>=144)assert.ok(Math.abs(y-shot.contact[1])<1e-6);
      last=height;
    }
  }
});

test('红色死神蓄力时合眼并放平整把镰刀，人物挂点不改写，跃起恢复原姿态',()=>{
  const {reaperWindup}=CharacterPreviewMath;
  const part=(node,x,y)=>({node:'Hero/'+node,transform:[1,0,0,1,x,y]});
  const draws=[part('Skeleton2D/Sword/Lever/Art0',388,97),part('Skeleton2D/Sword/EdgeEnd/Art0',436,91),
    part('Chest/Head/Face',382,82),{...part('Chest/Head/Eyes',390,85),type:'sprite',
      sourceRect:[0,0,55,32],destRect:[-27.5,-16,55,32]},
    {node:'Dummy/Visual/Eye',transform:[1,0,0,1,512,82]}];
  const before=JSON.stringify(draws);
  for(let t=13;t<=50;t++){
    const [a,b,face,eyes,target]=reaperWindup(draws,t);
    assert.ok(Math.abs(a.transform[5]-b.transform[5])<1e-6);
    assert.ok(Math.abs(a.transform[5]-101.2)<1e-6);
    assert.ok(Math.abs(b.transform[4]-a.transform[4]-Math.hypot(48,6))<1e-6);
    assert.ok(face.transform[5]>82 && eyes.sourceRect[3]<10);
    assert.equal(target,draws[4]);
  }
  assert.equal(reaperWindup(draws,51)[3].sourceRect[3],32);
  for(const t of [0,57,93,224,285])assert.equal(reaperWindup(draws,t),draws);
  assert.equal(JSON.stringify(draws),before);
});

test('红色死神立绘独立推进，双方同地面，镜像与窄视口保留边距',()=>{
  const {reaperShot,reaperPortraitRect}=CharacterPreviewMath;
  const frame={draws:[{node:'Hero/Skeleton2D/Shadow',transform:[1,0,0,1,383,111]},
    {node:'Dummy/Visual/Shadow',transform:[1,0,0,1,517,110.94]}]};
  for(const [w,h] of [[756,460],[320,228],[1280,450]]){
    const portrait=t=>reaperPortraitRect(w,h,1.5,t);
    assert.ok(portrait(16).eyeX>portrait(41).eyeX && portrait(16).width<portrait(41).width);
    for(const sign of [1,-1]){
      const at=t=>reaperShot(t,frame,[sign,0,0,1,0,0],w,h,true);
      for(let i=15;i<=43;i++){
        const shot=at(i);
        const [hx,hy]=point(shot.camera,383,111),[tx,ty]=point(shot.opponentView,517,110.94);
        assert.ok(Math.abs(hy-ty)<1e-6);
        assert.ok((tx-hx)*sign>0 && tx>w*.20 && tx<w*.80);
        assert.ok(Math.abs(hx-point(at(15).camera,383,111)[0])<1e-6);
      }
      assert.equal(at(56).portrait,0);
      assert.equal(at(96).opponentView,undefined);
    }
  }
});

test('红色死神固定镜头不移动，飞踢与压镰分开定位',()=>{
  const {reaperShot,reaperImpactAt}=CharacterPreviewMath;
  const camera=[2,0,0,2,3,4];
  const frame={draws:[{node:'Dummy/Visual/Shadow',transform:[1,0,0,1,120,0]}]};
  const at=t=>reaperShot(t,frame,camera,800,360,true,1,0,true);

  assert.equal(at(30).portrait,0);
  assert.deepEqual(at(94).camera,camera);
  assert.equal(reaperImpactAt(at(93)),null);
  assert.deepEqual(reaperImpactAt(at(100)),{pivot:at(100).contact,age:6});
  assert.deepEqual(at(124).riseContact,[243,-16]);
  for(let t=101;t<136;t++)assert.equal(reaperImpactAt(at(t)),null);
  assert.equal(reaperImpactAt(at(132)),null);
  assert.equal(at(136).lift,0);
  assert.ok(at(141).lift>20);
  assert.equal(reaperImpactAt(at(152)),null);
  assert.equal(at(56).portrait,0);
  assert.ok(at(173).lift>at(164).lift);
});

test('飞踢时保持原角色层序并置于盾牌前，退出后恢复',()=>{
  const {reaperLayers}=CharacterPreviewMath;
  const draws=['Hero/Mantle','Hero/Clothes','Target/Shield','Hero/Sword'].map(node=>({node}));
  assert.deepEqual(reaperLayers(draws,94),[draws[2],draws[0],draws[1],draws[3]]);
  const other=draws.slice(1);
  for(const tick of [77,109])assert.equal(reaperLayers(other,tick),other);
});

test('旋镰网格在刀口处贴合采样，跨角度边界连续，侧视保留深度',()=>{
  const {ribbonMesh,spinPhase}=CharacterPreviewMath;
  const mesh=(angle,yaw=0,tick=48)=>{
    const frame={draws:[{node:'H/Skeleton2D/Shadow',transform:[1,0,0,1,0,18]},
      {node:'H/BotFronBlade2/Art0',transform:[1,0,0,1,48*Math.cos(angle),38.4*Math.sin(angle)]}]};
    const buffer=new Float32Array(161*10);
    ribbonMesh(spinPhase(tick,frame),tick,yaw,buffer);
    return buffer;
  };
  for(const a of [0,.8,2.9,-1.6]){
    const v=mesh(a);
    assert.ok(Math.abs((v[140]+v[145])*.5-48*Math.cos(a))<.0001);
    assert.ok(Math.abs((v[141]+v[146])*.5-38.4*Math.sin(a))<.0001);
    const depths=v.filter((_,i)=>i%5===2);
    assert.ok(Math.min(...depths)<-20 && Math.max(...depths)>20);
    assert.deepEqual(v,mesh(a));
    assert.notDeepEqual(v,mesh(a,1.19));
  }
  const left=mesh(Math.PI),right=mesh(-Math.PI);
  assert.ok(left.every((x,i)=>Math.abs(x-right[i])<.001));
});
test('旋镰序列使用相同材质，半速采样保持接触帧与上一张曝光',()=>{
  const {ribbonSample,ribbonInk}=CharacterPreviewMath;
  for(let i=21;i<=58;i++){
    assert.equal(ribbonSample(i,'live'),i);
    assert.equal(ribbonSample(i,'sheet60'),i);
    assert.equal(ribbonSample(i,'sheet'),Math.floor(i/2)*2);
  }
  const ink=ribbonInk();
  assert.equal(ink.length,512*128*4);
  assert.deepEqual(ink,ribbonInk());
  for(const c of [0,1,2])assert.ok(new Set(ink.filter((_,i)=>i%4===c)).size>180);
});
