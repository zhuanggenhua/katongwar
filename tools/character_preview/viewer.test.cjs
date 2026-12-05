// 只验证时间定位与实际导出坐标的投影，不伪造动作或游戏规则。
const test = require('node:test');
const assert = require('node:assert/strict');
require('./viewer.js');
const {frameAt, cameraFor, point, multiply, triangulate, layerOf, availableClips, originSummary} = globalThis.CharacterPreviewMath;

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
