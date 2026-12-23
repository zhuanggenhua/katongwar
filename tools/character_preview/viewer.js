/* 正式工程采样的只读播放器。作者数据、共享时钟与绘制各自持有生命周期。 */
(() => {
  'use strict';
  const IDENTITY = [1, 0, 0, 1, 0, 0];
  const WHITE = [1, 1, 1, 1];
  const clamp = (n, min, max) => Math.min(max, Math.max(min, n));
  const durationOf = clip => Math.max(0, Number(clip.duration) || 0);
  const fpsOf = clip => Math.max(1, Number(clip.fps) || 60);

  function frameAt(clip, time, repeat) {
    const count = clip.frames?.length ?? clip.frameCount ?? 0;
    if (!count) return -1;
    const duration = durationOf(clip);
    let local = Math.max(0, time);
    if (repeat && clip.loop && duration > 0) local %= duration;
    else local = Math.min(local, duration);
    const tick = local * fpsOf(clip);
    const nearest = Math.round(tick);
    // 原生事件时刻可能经过Float32；只吸附极近的采样边界，不改真实子帧。
    const index = Math.abs(tick - nearest) < 5e-6 ? nearest : Math.floor(tick);
    return clamp(index, 0, count - 1);
  }

  // 原帧使用作者的曝光 tick；不能按候选帧数或动画百分比重新分配时长。
  function referenceFrameAt(reference, time) {
    const frames = reference.frames || [];
    if (!frames.length) return -1;
    const tick = Math.max(0, Math.floor((Math.max(0, Number(time) || 0) + 1e-9) * fpsOf(reference)));
    for (let index = frames.length - 1; index >= 0; index--) {
      if (tick >= Number(frames[index].tick)) return index;
    }
    return 0;
  }

  function cameraFor(bounds, width, height, zoom = 1, mirror = false) {
    const [x0, y0, x1, y1] = bounds;
    const scale = Math.min(width / Math.max(24, x1 - x0), height / Math.max(24, y1 - y0)) * .78 * zoom;
    const sx = scale * (mirror ? -1 : 1);
    return [sx, 0, 0, scale, width / 2 - (x0 + x1) / 2 * sx, height / 2 - (y0 + y1) / 2 * scale];
  }

  function point(matrix, x, y) {
    return [matrix[0] * x + matrix[2] * y + matrix[4], matrix[1] * x + matrix[3] * y + matrix[5]];
  }

  function multiply(a, b) {
    return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1],
      a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
      a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]];
  }

  const attackDirectionLabels = {right: '右', up_right: '右上', up: '上', up_left: '左上',
    left: '左', down_left: '左下', down: '下', down_right: '右下'};
  const attackDirectionAngles = {right: 0, up_right: -45, up: -90, up_left: -135,
    left: 180, down_left: 135, down: 90, down_right: 45};
  function attackDirectionFrames(clip, selected = 'original') {
    if (selected === 'original' || typeof selected === 'number' || clip.attackDirections?.mode !== 'sampled') return clip.frames;
    const variant = clip.attackDirections.variants?.[selected];
    if (!variant || !Array.isArray(variant.frames) || variant.frames.length !== clip.frames.length) {
      throw new Error(`方向采样缺失或帧数不符：${attackDirectionLabels[selected] || selected}`);
    }
    return variant.frames;
  }
  function normalizeDirectionAngle(value) {
    const number = Number(value);
    if (number === 0) return 0;
    return number >= 0 && number < 360 ? number : ((number % 360) + 360) % 360;
  }
  function dialAngleAt(x, y, bounds, previous = 0) {
    const dx = x - bounds.left - bounds.width / 2;
    const dy = y - bounds.top - bounds.height / 2;
    // 中心没有方向；避免按下或经过圆心时箭头突然翻转。
    return Math.hypot(dx, dy) < Math.min(bounds.width, bounds.height) * .1
      ? normalizeDirectionAngle(previous) : normalizeDirectionAngle(Math.atan2(dy, dx) * 180 / Math.PI);
  }
  function dialKeyAngle(angle, key, shift = false, modifiers = {}) {
    if (modifiers.altKey || modifiers.ctrlKey || modifiers.metaKey) return null;
    const step = shift ? 10 : 1;
    if (key === 'Home') return 0;
    if (key === 'End') return 359;
    if (['ArrowRight', 'ArrowDown'].includes(key)) return normalizeDirectionAngle(angle + step);
    if (['ArrowLeft', 'ArrowUp'].includes(key)) return normalizeDirectionAngle(angle - step);
    return null;
  }
  function continuousDirectionModel(clip) {
    const model = clip.attackDirections?.continuous;
    if (!model || model.version !== 1 || model.basis !== 'cos-sin-sin2') return null;
    return model;
  }
  function evaluateDirectionCoefficients(coefficients, angle) {
    const cosine = Math.cos(angle), sine = Math.sin(angle), sine2 = sine * sine;
    return coefficients[0].map((value, index) => value + coefficients[1][index] * cosine
      + coefficients[2][index] * sine + coefficients[3][index] * sine2);
  }
  function continuousDirectionFrame(clip, degrees, index, previousFacing = 1) {
    const model = continuousDirectionModel(clip);
    if (!model) throw new Error('此攻击尚无连续方向数据；请刷新素材');
    const source = attackDirectionFrames(clip, 'right')[index];
    const sample = model.frames[index];
    if (!source || !sample) throw new Error('连续方向采样帧缺失');
    const theta = normalizeDirectionAngle(degrees) * Math.PI / 180;
    const threshold = model.facingThreshold ?? .13;
    const cosine = Math.cos(theta);
    const facing = model.mirrorWithTarget
      ? cosine < -threshold ? -1 : cosine > threshold ? 1 : previousFacing < 0 ? -1 : 1
      : 1;
    const localAngle = facing < 0 ? Math.PI - theta : theta;
    const draws = source.draws.slice();
    for (const override of sample.overrides) {
      const base = source.draws[override.draw];
      const draw = {...base, directionBase: base};
      if (override.transform) draw.transform = evaluateDirectionCoefficients(override.transform, localAngle);
      if (override.vertices) {
        draw.vertices = evaluateDirectionCoefficients(override.vertices, localAngle);
        draw.directionDynamicVertices = true;
      }
      draws[override.draw] = draw;
    }
    return {frame: {draws: applyDynamicDirectionMeshes(draws, sample.dynamicMeshes || [], localAngle)}, facing};
  }
  function applyDynamicDirectionMeshes(draws, groups, angle) {
    if (!groups.length) return draws;
    const remove = new Set(groups.flatMap(group => group.remove));
    const core = draws.filter((draw, index) => !remove.has(index));
    const insertions = [];
    for (const group of groups) {
      const buckets = {rear: null, front: null};
      for (const segment of group.segments) {
        const vertices = evaluateDirectionCoefficients(segment.vertices, angle);
        // 分层条件和阈值由正式特效导出，不在网页另造刀光时间或深度规则。
        const side = (vertices[5] + vertices[7]) / 2 < group.cutoff ? 'rear' : 'front';
        const mesh = buckets[side] ||= {...group[side].template, vertices: [], uvs: [], colors: [], indices: []};
        const offset = mesh.vertices.length / 2;
        mesh.vertices.push(...vertices); mesh.uvs.push(...segment.uvs); mesh.colors.push(...segment.colors);
        mesh.indices.push(...segment.indices.map(index => index + offset));
      }
      for (const side of ['rear', 'front']) if (buckets[side]) insertions.push({slot: group[side].insert, draw: buckets[side]});
    }
    const result = [];
    for (let slot = 0; slot <= core.length; slot++) {
      for (const item of insertions) if (item.slot === slot) result.push(item.draw);
      if (slot < core.length) result.push(core[slot]);
    }
    return result;
  }
  function validateContinuousDirection(clip) {
    const model = clip.attackDirections?.continuous;
    if (model === undefined) return;
    if (!continuousDirectionModel(clip)) throw new Error('连续方向数据版本不支持');
    const source = attackDirectionFrames(clip, 'right');
    if (!Array.isArray(model.frames) || model.frames.length !== source.length
      || typeof model.mirrorWithTarget !== 'boolean'
      || model.facingThreshold !== undefined && (!Number.isFinite(model.facingThreshold) || model.facingThreshold < 0 || model.facingThreshold >= 1)
      || model.bounds !== undefined && !validBounds(model.bounds)) throw new Error('连续方向数据结构不完整');
    for (let sampleIndex = 0; sampleIndex < source.length; sampleIndex++) {
      const sample = model.frames[sampleIndex];
      if (!sample || !Array.isArray(sample.overrides)) throw new Error('连续方向采样帧缺失');
      const removed = new Set();
      if (sample.dynamicMeshes !== undefined && !Array.isArray(sample.dynamicMeshes)) throw new Error('连续方向动态网格组不完整');
      for (const group of sample.dynamicMeshes || []) {
        if (!group || !Number.isFinite(group.cutoff) || !Array.isArray(group.remove)
          || !Array.isArray(group.segments)) throw new Error('连续方向动态网格组不完整');
        for (const index of group.remove) {
          if (!Number.isInteger(index) || index < 0 || index >= source[sampleIndex].draws.length || removed.has(index)) throw new Error('连续方向动态网格移除索引不完整');
          removed.add(index);
        }
        for (const side of ['rear', 'front']) {
          const target = group[side];
          if (!target || !Number.isInteger(target.insert) || target.insert < 0 || !target.template
            || target.template.type !== 'mesh' || target.template.geometryId !== undefined || target.template.geometry !== undefined
            || !Array.isArray(target.template.transform) || target.template.transform.length !== 6
            || target.template.transform.some(value => !Number.isFinite(value))) throw new Error('连续方向动态网格层序不完整');
        }
        for (const segment of group.segments) {
          if (!segment || !Array.isArray(segment.vertices) || segment.vertices.length !== 4
            || segment.vertices.some(row => !Array.isArray(row) || row.length !== 8 || row.some(value => !Number.isFinite(value)))
            || !Array.isArray(segment.uvs) || segment.uvs.length !== 8 || segment.uvs.some(value => !Number.isFinite(value))
            || !Array.isArray(segment.colors) || segment.colors.length !== 16 || segment.colors.some(value => !Number.isFinite(value))
            || !Array.isArray(segment.indices) || segment.indices.length !== 6 || segment.indices.some(value => !Number.isInteger(value) || value < 0 || value > 3)) {
            throw new Error('连续方向动态网格quad不完整');
          }
        }
      }
      const coreCount = source[sampleIndex].draws.length - removed.size;
      for (const group of sample.dynamicMeshes || []) for (const side of ['rear', 'front']) {
        if (group[side].insert > coreCount) throw new Error('连续方向动态网格层序越界');
      }
      const seen = new Set();
      for (const override of sample.overrides) {
        if (!override || !Number.isInteger(override.draw) || override.draw < 0
          || override.draw >= source[sampleIndex].draws.length || seen.has(override.draw)) throw new Error('连续方向绘制索引不完整');
        seen.add(override.draw);
        if (!override.transform && !override.vertices) throw new Error('连续方向缺少系数');
        for (const field of ['transform', 'vertices']) {
          if (!override[field]) continue;
          const length = field === 'transform' ? 6 : source[sampleIndex].draws[override.draw].vertices?.length;
          if (!Number.isInteger(length) || field === 'vertices' && length % 2
            || !Array.isArray(override[field]) || override[field].length !== 4
            || override[field].some(row => !Array.isArray(row) || row.length !== length || row.some(value => !Number.isFinite(value)))) {
            throw new Error(`连续方向${field}系数不完整`);
          }
        }
      }
    }
  }
  const DIRECTION_DEBUG_POINTS = [
    {key:'parent', label:'父节点原点', color:'#59d7e0'},
    {key:'pivot', label:'补偿前转轴', color:'#ffb75e'},
    {key:'mountedPivot', label:'补偿后转轴', color:'#ff78b1'},
    {key:'nativeGrip', label:'原动画握点', color:'#8d9fff'},
    {key:'grip', label:'定向后握点', color:'#81e595'},
    {key:'weaponOrigin', label:'武器根节点', color:'#ff7366'},
  ];
  const validDebugPoint = value => Array.isArray(value) && value.length === 2 && value.every(Number.isFinite);
  function directionDebugFrame(clip, selected = 'original', index = 0, previousFacing = 1) {
    const debug = clip.directionDebug;
    if (!debug) return {available:false, reason:'此动作尚无定向锚点数据'};
    const binding = debug.binding;
    if (debug.version !== 1 || !binding || !['rest_grip','native_grip'].includes(binding.mode)
      || !['weapon','parent','frame'].every(key => typeof binding[key] === 'string')
      || !validDebugPoint(binding.localGrip) || !validDebugPoint(binding.verticalOffset)) {
      return {available:false, reason:'定向锚点配置不完整'};
    }
    const original = debug.frames?.[index];
    if (!original || DIRECTION_DEBUG_POINTS.some(({key}) => !validDebugPoint(original[key]))) {
      return {available:false, reason:'当前帧没有完整定向锚点'};
    }
    const isNumber = typeof selected === 'number' && Number.isFinite(selected);
    const legacy = Object.hasOwn(attackDirectionAngles, selected);
    const state = attackDirectionState(clip, selected, previousFacing);
    const active = isNumber ? state.continuous === true : legacy && state.applicable;
    let points, facing = 1, targetAngle = null;
    if (active) {
      const model = debug.continuous;
      const sample = model?.frames?.[index];
      if (!model || model.version !== 1 || model.basis !== 'cos-sin-sin2'
        || typeof model.mirrorWithTarget !== 'boolean' || !sample
        || DIRECTION_DEBUG_POINTS.some(({key}) => !Array.isArray(sample[key]) || sample[key].length !== 4
          || sample[key].some(row => !validDebugPoint(row)))) {
        return {available:false, reason:'此角度尚无完整定向锚点数据'};
      }
      const threshold = model.facingThreshold ?? .13;
      if (!Number.isFinite(threshold) || threshold < 0 || threshold >= 1) return {available:false, reason:'定向锚点面向配置不完整'};
      targetAngle = normalizeDirectionAngle(isNumber ? selected : attackDirectionAngles[selected]);
      const theta = targetAngle * Math.PI / 180, cosine = Math.cos(theta);
      facing = model.mirrorWithTarget ? cosine < -threshold ? -1 : cosine > threshold ? 1 : previousFacing < 0 ? -1 : 1 : 1;
      if (isNumber && facing !== state.facing) return {available:false, reason:'锚点与画面的面向配置不一致'};
      const effective = facing < 0 ? Math.PI - theta : theta;
      points = Object.fromEntries(DIRECTION_DEBUG_POINTS.map(({key}) => {
        const value = evaluateDirectionCoefficients(sample[key], effective);
        return [key, [value[0] * facing, value[1]]];
      }));
    } else points = Object.fromEntries(DIRECTION_DEBUG_POINTS.map(({key}) => [key, original[key].slice()]));
    return {available:true, binding, points, facing, targetAngle,
      note:selected !== 'original' && !active ? '方向未施加，仅显示原锚点' : ''};
  }
  function clearDirectionDebugView(view) {
    view.debugCanvas.hidden=true;
    // 重置这张只读调试画布的位图，不触碰角色画布或播放时钟，也不创建2D上下文。
    view.debugCanvas.width=view.debugCanvas.width;
    view.debugLegend.hidden=true;
    view.debugStatus.hidden=true;view.debugStatus.textContent='';
    view.debugInfo.hidden=true;view.debugInfo.textContent='';
  }
  function projectDirectionDebug(debug, bounds, width, height, settings, dpr = 1) {
    if (!debug.available) return debug;
    // points已经是实际reference逻辑坐标，不能再叠加角色facing反射。
    const camera = cameraFor(bounds, width, height, settings.zoom, settings.mirror);
    const points = Object.fromEntries(DIRECTION_DEBUG_POINTS.map(({key}) => [key, point(camera, ...debug.points[key])]));
    let target = null;
    if (debug.targetAngle !== null) {
      const radians = debug.targetAngle * Math.PI / 180;
      const vector = [camera[0]*Math.cos(radians)+camera[2]*Math.sin(radians),camera[1]*Math.cos(radians)+camera[3]*Math.sin(radians)];
      const length = Math.hypot(...vector);
      if (length > 0) target = {from:points.grip, to:[points.grip[0]+vector[0]/length*30*dpr,points.grip[1]+vector[1]/length*30*dpr]};
    }
    return {...debug, screenPoints:points, target};
  }
  function directionDebugPointGroups(points, dpr = 1) {
    const groups = [];
    for (const info of DIRECTION_DEBUG_POINTS) {
      const position = points[info.key];
      const group = groups.find(value => Math.hypot(value.point[0]-position[0],value.point[1]-position[1]) <= 4*dpr);
      if (group) group.items.push(info);
      else groups.push({point:position,items:[info]});
    }
    return groups;
  }
  function attackDirectionState(clip, selected = 'original', previousFacing = 1) {
    if (typeof selected === 'number' && Number.isFinite(selected)) {
      const angle = normalizeDirectionAngle(selected);
      const profile = clip.attackDirections;
      const model = continuousDirectionModel(clip);
      if (model) {
        const cosine = Math.cos(angle * Math.PI / 180), threshold = model.facingThreshold ?? .13;
        const facing = model.mirrorWithTarget
          ? cosine < -threshold ? -1 : cosine > threshold ? 1 : previousFacing < 0 ? -1 : 1 : 1;
        return {active: true, applicable: true, facing, label: `目标：${angle.toFixed(1)}° · 连续定向攻击`, angle, continuous: true};
      }
      if (profile?.mode === 'sampled') return {active: true, applicable: false, facing: 1,
        label: '此攻击尚无连续方向数据；请刷新素材', angle};
      const state = attackDirectionState(clip, 'right', previousFacing);
      return {...state, applicable: false, facing: 1, angle,
        label: profile?.mode === 'horizontal' ? '此攻击仅有左右方向数据，尚无连续方向' : state.label};
    }
    if (selected === 'original' || !Object.hasOwn(attackDirectionLabels, selected)) {
      return {active: false, applicable: false, facing: 1, label: '', angle: 0};
    }
    const profile = clip.attackDirections;
    if (profile?.mode === 'sampled') {
      attackDirectionFrames(clip, selected);
      return {active: true, applicable: true, facing: 1,
        label: `目标：${attackDirectionLabels[selected]} · 定向攻击`, angle: attackDirectionAngles[selected]};
    }
    const facing = profile?.facings?.[selected];
    if (profile?.mode !== 'horizontal' || ![-1, 0, 1].includes(facing)) {
      const label = ['Idle', 'idle'].includes(clip.id)
        ? '待机保持原姿态；方向仅用于攻击'
        : ['whirlwind', 'petal_burst', 'petal_burst_flow', 'petal_dance', 'petal_dance_red', 'red_reaper'].includes(clip.id)
          ? '此动作沿原轨迹；不锁定单一攻击方向'
          : ['Attack', 'Jump Attack', 'Double Attack', 'sweep', 'attack_old', 'attack_new', 'ex_shot', 'rifle_shot'].includes(clip.id)
            ? '此攻击没有可用的方向采样'
            : '此动作保持原姿态；攻击方向不适用';
      return {active: true, applicable: false, facing: 1, label, angle: 0};
    }
    return {active: true, applicable: true, facing: facing || (previousFacing < 0 ? -1 : 1),
      label: `目标：${attackDirectionLabels[selected]} · 原动画仅左右`, angle: attackDirectionAngles[selected]};
  }
  function attackDirectionBounds(clip, bounds = clip.bounds, enabled = false) {
    if (!enabled) return bounds;
    if (clip.attackDirections?.mode === 'sampled') return clip.attackDirections.continuous?.bounds || clip.attackDirections.bounds;
    if (clip.attackDirections?.mode !== 'horizontal') return bounds;
    return [Math.min(bounds[0], -bounds[2]), bounds[1], Math.max(bounds[2], -bounds[0]), bounds[3]];
  }

  const validBounds = bounds => Array.isArray(bounds) && bounds.length === 4 && bounds.every(Number.isFinite) && bounds[0] <= bounds[2] && bounds[1] <= bounds[3];
  function prepareAttackDirections(clip) {
    const profile = clip.attackDirections;
    if (profile?.mode !== 'sampled') return clip;
    if (!validBounds(profile.bounds)) throw new Error('定向攻击共用镜头数据不完整');
    for (const direction of Object.keys(attackDirectionLabels)) {
      const frames = attackDirectionFrames(clip, direction);
      const variant = profile.variants[direction];
      if (!validBounds(variant.bounds)) throw new Error(`方向采样镜头数据不完整：${attackDirectionLabels[direction]}`);
      for (const frame of frames) {
        if (!frame || !Array.isArray(frame.draws) || frame.draws.some(draw => !draw || typeof draw !== 'object' || Array.isArray(draw))) {
          throw new Error(`方向采样绘制数据不完整：${attackDirectionLabels[direction]}`);
        }
      }
      resolveMeshGeometries({frames, meshGeometries: variant.meshGeometries || clip.meshGeometries});
    }
    validateContinuousDirection(clip);
    return clip;
  }
  function clipTextureIds(clip) {
    const ids = new Set();
    const groups = [clip.frames];
    if (clip.attackDirections?.mode === 'sampled') {
      for (const direction of Object.keys(attackDirectionLabels)) groups.push(attackDirectionFrames(clip, direction));
    }
    for (const frames of groups) for (const frame of frames) for (const draw of frame.draws || []) if (draw.texture) ids.add(draw.texture);
    for (const frame of clip.attackDirections?.continuous?.frames || []) for (const group of frame.dynamicMeshes || []) {
      for (const side of ['rear', 'front']) if (group[side]?.template?.texture) ids.add(group[side].template.texture);
    }
    return ids;
  }
  function historicalGpuStatus(status = {}, manifest = null) {
    const info = status.gpuEffectsStatus || manifest?.gpuEffectsStatus;
    if (info?.state !== 'historical') return null;
    const pendingEffects = Array.isArray(status.pendingGpuEffects) ? status.pendingGpuEffects : info.pendingEffects;
    if (!Array.isArray(pendingEffects) || !pendingEffects.length) return null;
    return {...info, pendingEffects: [...new Set(pendingEffects)]};
  }
  function previewStatus(status = {}, manifest = null) {
    if (status.error) return {label: '素材导出失败', notice: `素材导出失败：${status.error}`, error: true};
    if (status.building) return {label: '正在后台采样正式素材', notice: '正在后台更新素材，当前预览仍可查看。完成后会自动载入。', error: false};
    if (status.stale) return {label: '检测到源素材变化', notice: '正式工程的素材已变化。点击“刷新素材”即可更新预览，无需启动编辑器。', error: false};
    const historical = historicalGpuStatus(status, manifest);
    if (historical) return {label: `角色已更新 · ${historical.pendingEffects.length}项特效待采样`,
      notice: historical.message || `角色已更新；${historical.pendingEffects.length}项战场特效为历史样本，待重新采样`, error: false};
    const generated = status.generatedAt || manifest?.generatedAt;
    return {label: generated ? `更新于 ${new Date(generated).toLocaleTimeString('zh-CN', {hour: '2-digit', minute: '2-digit'})}` : '等待首次导出', notice: '', error: false};
  }
  function historicalEffectInfo(object, manifest) {
    const historical = historicalGpuStatus({}, manifest);
    if (!historical?.pendingEffects.includes(object.id)) return null;
    return {label: '历史样本·待重新采样', sourceGeneratedAt: historical.sourceGeneratedAt,
      description: '此项保留经核验的历史样本，尚未按当前工程重新采样。'};
  }

  // 耳切保留 Polygon2D 的凹形轮廓；不能用三角扇填掉凹口。
  function triangulate(vertices) {
    const count = vertices.length / 2;
    if (count < 3) return [];
    const cross = (a, b, c) => (vertices[b * 2] - vertices[a * 2]) * (vertices[c * 2 + 1] - vertices[a * 2 + 1]) - (vertices[b * 2 + 1] - vertices[a * 2 + 1]) * (vertices[c * 2] - vertices[a * 2]);
    let area = 0;
    for (let i = 0; i < count; i++) {
      const j = (i + 1) % count;
      area += vertices[i * 2] * vertices[j * 2 + 1] - vertices[j * 2] * vertices[i * 2 + 1];
    }
    const sign = area >= 0 ? 1 : -1;
    const remaining = Array.from({length: count}, (_, i) => i);
    const result = [];
    let attempts = count * count;
    while (remaining.length > 3 && attempts-- > 0) {
      let removed = false;
      for (let i = 0; i < remaining.length; i++) {
        const a = remaining[(i + remaining.length - 1) % remaining.length];
        const b = remaining[i];
        const c = remaining[(i + 1) % remaining.length];
        if (cross(a, b, c) * sign <= 1e-8) continue;
        const occupied = remaining.some(p => p !== a && p !== b && p !== c && cross(a, b, p) * sign >= -1e-8 && cross(b, c, p) * sign >= -1e-8 && cross(c, a, p) * sign >= -1e-8);
        if (occupied) continue;
        result.push(a, b, c);
        remaining.splice(i, 1);
        removed = true;
        break;
      }
      if (!removed) throw new Error('多边形无法三角化，请检查导出的顶点顺序或重复点');
    }
    if (remaining.length === 3) result.push(...remaining);
    return result;
  }

  const layerOf = draw => draw.layer || (draw.type === 'mesh' || /(?:trail|impact|vfx|effect|slash|arrow|spark|dust)/i.test(draw.node || '') ? 'effect' : 'character');
  // Paths come from the original character rig and the project's greatsword rig.
  const heldEquipmentPath = /(?:^|\/)(?:Visual\/(?:HandRight\/(?:Bow|Crossbow)(?:\/.*)?|HandRight\/(?:Sword|Axe|Spear|Blunt|Gun|Staff)|HandLeft\/Shield)|Skeleton2D\/Sword(?:\/.*)?)$/;
  const clothesPath = /(?:^|\/)(?:Visual\/Body\/Chest|Skeleton2D\/Hips\/Chest\/(?:Clothes|Cape\/Mantle))$/;
  const headPath = /(?:^|\/)(?:Visual\/Body|Skeleton2D\/Hips\/Chest)\/Head(?:\/|$)/;
  const outfitVisibility = {helmet: "hideHelmet", clothes: "hideClothes", shield: "hideWeapons", weapon: "hideWeapons"};
  const visibilityControls = {character: "character-layer", hideHelmet: "hide-helmet", hideClothes: "hide-clothes", hideWeapons: "hide-weapons"};
  function hiddenOutfitParts(slots, selected, settings) {
    return slots.filter(slot => selected.has(slot.id) && (!settings.character || settings[outfitVisibility[slot.id]]));
  }
  function drawIsVisible(draw, settings, outfit) {
    const layer = layerOf(draw);
    if (!settings[layer]) return false;
    if (layer !== 'character') return true;
    const helmetHidden = draw.outfitSlot === 'helmet' && settings.hideHelmet;
    const tryingOn = !helmetHidden && outfit?.has(draw.outfitSlot);
    if (draw.outfitSlot && Boolean(draw.outfitOld) !== Boolean(tryingOn)) return false;
    const node = draw.node || '';
    return !(settings.hideWeapons && (draw.equipmentRole === 'weapon' || heldEquipmentPath.test(node)) ||
      settings.hideClothes && clothesPath.test(node) ||
      settings.hideHelmet && headPath.test(node) && node.endsWith('/Helmet'));
  }
  function originSummary(origin, usage) {
    if (usage === 'game') return {label: '游戏实际使用', className: ''};
    if (usage === 'source') return {label: '源动作', className: 'source'};
    if (usage === 'preview') return {label: '分件试装', className: 'unused'};
    if (/未接入|样例|候选/.test(origin)) return {label: '未接入样例', className: 'unused'};
    if (/源动作|原资源动画|原动画|原生|素材包/.test(origin)) return {label: '源动作', className: 'source'};
    return {label: '游戏实际使用', className: ''};
  }
  function eventLabel(object, event) {
    const owner = object.shortName || (object.kind === 'combo' ? object.name.split(/[＋+]/)[0].trim() : object.name);
    return `${owner} · ${event.name} · ${Number(event.time).toFixed(3)} 秒`;
  }
  function availableClips(object, includeSource = false) {
    if (object.kind !== 'character') return object.clips;
    return object.clips.filter(clip => clip.usage === 'game' || clip.usage === 'preview' || (includeSource && clip.usage === 'source'));
  }
  function clipTitle(clip) {
    return clip.id === 'petal_dance_red' ? '花瓣之舞 · 单体斩切' : clip.name || clip.id;
  }
  function selectClip(clips, requested, fallback) {
    return clips.find(clip => clip.id === requested) || clips.find(clip => clip.id === fallback) || clips[0];
  }
  function comparisonClips(item, reference, includeSource = false) {
    const referenceClips = new Map(availableClips(reference, includeSource).map(clip => [clip.id, clip]));
    return availableClips(item, includeSource).map(clip => ({clip, referenceClip: referenceClips.get(clip.id)}));
  }
  function combinedBounds(bounds) {
    return [Math.min(...bounds.map(value => value[0])), Math.min(...bounds.map(value => value[1])),
      Math.max(...bounds.map(value => value[2])), Math.max(...bounds.map(value => value[3]))];
  }
  function linkedCharacter(search, characters) {
    const identity = new URLSearchParams(search).get('item');
    return characters.some(item => item.id === identity) ? identity : '';
  }
  function resolveMeshGeometries(clip) {
    const table = clip.meshGeometries || {};
    for (const frame of clip.frames || []) for (const draw of frame.draws || []) {
      if (draw.geometryId === undefined) continue;
      if (draw.type !== 'mesh' || !Object.hasOwn(table, draw.geometryId)) throw new Error(`缺少网格几何：${draw.geometryId}`);
      const geometry = table[draw.geometryId];
      if (!geometry || !Array.isArray(geometry.vertices)) throw new Error(`网格几何格式不完整：${draw.geometryId}`);
      for (const field of ['vertices', 'uvs', 'indices', 'colors']) {
        geometry[field] ??= [];
        if (!Array.isArray(geometry[field])) throw new Error(`网格几何格式不完整：${draw.geometryId}.${field}`);
        draw[field] = geometry[field];
      }
      draw.geometry = geometry;
    }
    return clip;
  }
  function geometryForDraw(draw, image, cache) {
    const source = draw.directionBase || draw;
    const cacheKey = source.geometry || source;
    if (cache.has(cacheKey)) {
      const cached = cache.get(cacheKey);
      return draw.directionDynamicVertices ? {...cached, vertices: draw.vertices} : cached;
    }
    const rendered = draw;
    draw = source;
    let vertices, uvs, indices, colors;
    if (draw.type === 'sprite') {
      if (!image || !draw.sourceRect || !draw.destRect) throw new Error('精灵绘制缺少贴图或裁区');
      const [x, y, w, h] = draw.destRect;
      const [sx, sy, sw, sh] = draw.sourceRect;
      vertices = [x, y, x + w, y, x + w, y + h, x, y + h];
      let u0 = sx / image.naturalWidth, u1 = (sx + sw) / image.naturalWidth;
      let v0 = sy / image.naturalHeight, v1 = (sy + sh) / image.naturalHeight;
      if (draw.flipH) [u0, u1] = [u1, u0];
      if (draw.flipV) [v0, v1] = [v1, v0];
      uvs = [u0, v0, u1, v0, u1, v1, u0, v1];
      indices = [0, 1, 2, 0, 2, 3];
    } else if (draw.type === 'polygon' || draw.type === 'mesh') {
      vertices = draw.vertices;
      if (!Array.isArray(vertices) || vertices.length % 2) throw new Error('网格顶点格式不完整');
      uvs = draw.uvs || [];
      indices = draw.indices?.length ? draw.indices : triangulate(vertices);
      colors = draw.colors;
    } else throw new Error(`无法预览的绘制类型：${draw.type}`);
    const value = {vertices, uvs, indices, colors, buffer: new Float32Array(indices.length * 8)};
    cache.set(cacheKey, value);
    return rendered.directionDynamicVertices ? {...value, vertices: rendered.vertices} : value;
  }

  // Direct the live bone sample, never advance a second playback clock.
  const burstBeats = [96,122,129,136,143,150,157,165];
  function useBurstPortrait(settings, outfit) {
    return !settings.hideWeapons && !settings.hideClothes &&
      !outfit?.has('clothes') && !(outfit?.has('helmet') && !settings.hideHelmet);
  }

  function burstShot(t, frame, camera, w, h, illustrated=false) {
    const ramp = (a,b) => {const u=clamp((t-a)/(b-a),0,1); return u*u*(3-2*u);};
    const portrait = ramp(5,20)*(1-ramp(53,72));
    const stage = ramp(5,25)*(1-ramp(204,239));
    if (!stage) return null;
    const eyes = frame.draws.find(d=>d.node?.endsWith('/Eyes'))?.transform;
    const target = frame.draws.find(d=>d.node?.endsWith('/Visual/Shadow'))?.transform;
    if (!eyes || !target) return null;
    const sign = Math.sign(camera[0]);
    const hits = ramp(104,122)*(1-ramp(160,178));
    const flight = ramp(165,207);
    const punch = Math.max(...burstBeats.map(beat=>{
      const dt=t-beat;
      return dt>=0 && dt<6 ? (1-dt/6)**2*(beat===165?1:.42) : 0;
    }));
    const mix=(a,b,u)=>a+(b-a)*u;
    const wideScale = Math.min(w/380,h/195)*Math.min(1,camera[3]*500/w);
    const centerX = target[4] + 26 + 36*hits - 84*flight;
    const centerY = target[5] - mix(34,69,ramp(162,185)*(1-ramp(185,213)));
    const scale = mix(camera[3], wideScale*(1+.34*hits+.055*punch), stage);
    const shot = [sign*scale,0,0,scale,
      mix(camera[4],w/2-sign*scale*centerX,stage), mix(camera[5],h/2-scale*centerY,stage)];
    const close = Math.min(h/55,w/98)*(.90+.12*ramp(15,56));
    const focus = [sign*close,0,0,close,w*(.5-.22*sign)-sign*close*eyes[4],h*.48-close*eyes[5]];
    const view=illustrated ? shot : shot.map((v,i)=>mix(v,focus[i],portrait));
    return {camera:view,ground:point(view,target[4],target[5]),stage,portrait,punch,sign,t};
  }

  // Local effects follow the original takeoff and contact points, even when
  // the camera is disabled or the target has already been launched.
  function burstLayers(t, frames, camera) {
    if (t<89 || t>=175) return null;
    const root = frames[0].draws.find(d=>d.node?.endsWith('/Skeleton2D/Shadow'));
    const dummy = frames[0].draws.find(d=>d.node?.endsWith('/Visual/Shadow'));
    if (!root || !dummy) return null;
    const beat = burstBeats.findLastIndex(b=>b<=t);
    const age = beat<0 ? -1 : t-burstBeats[beat];
    const fade = (a,b) => clamp((t-a)/(b-a),0,1);
    const launch = fade(89,96)*(1-fade(101,124));
    const impact = age<0 ? 0 : (1-clamp(age/10,0,1))**1.6;
    return {t,beat,age,launch,impact,scale:camera[0],
      origin:point(camera,...root.transform.slice(4)),
      contact:point(camera,dummy.transform[4],dummy.transform[5]-31)};
  }

  function burstLight(ctx,r,colors) {
    const gradient=ctx.createRadialGradient(0,0,0,0,0,r);
    colors.forEach((c,i)=>gradient.addColorStop(i/(colors.length-1),c));
    ctx.fillStyle=gradient;
    ctx.fillRect(-r,-r,2*r,2*r);
  }

  // Distances are in stage units. The front outruns the dust, then sheds
  // progressively shorter ribbons. All geometry is seekable at 60 Hz.
  function burstWaveAt(t) {
    if (t<=89 || t>=124) return null;
    const age=t-89;
    const rise=1-Math.exp(-age*.32);
    const decay=clamp((age-10)/25,0,1);
    return {age,front:age*(13.6-.133*age),height:rise*(1-.56*decay),
      opacity:clamp(age/3,0,1)*(1-decay*decay),decay};
  }

  function drawBurstWave(ctx,t,foreground) {
    const wave=burstWaveAt(t);
    if (!wave) return;
    const {age,front,height,opacity,decay}=wave;
    ctx.save();
    if (!foreground) {
      // Cut a tapered curl into each sheet. The inside edge breaks up first.
      const crests=[
        [-46,.24,117,64,0,'#fff4dc'],[-25,.38,158,86,1,'#fffefa'],
        [-12,.47,134,58,2,'#ffe6c5'],[0,.64,189,102,1,'#ff2408'],
        [15,.78,129,74,2,'#fffdf4'],[22,.93,92,50,3,'#fff6de'],
        [26,1,67,38,4,'#ff361b']
      ];
      for(const [base,speed,reach,width,delay,color] of crests) {
        const a=age-delay;
        if(a<=0) continue;
        const lift=clamp(a/5,0,1);
        const breakup=clamp((a-12+delay*.6)/(10+speed*6),0,1);
        const bend=1+decay*.26;
        ctx.save();
        ctx.translate(base+front*speed,0);
        ctx.scale(width*bend,height*reach*lift);
        ctx.globalAlpha=opacity*lift*(1-breakup*breakup);
        const fill=ctx.createLinearGradient(0,0,0,-1);
        fill.addColorStop(0,color==='#ff2408'?'#ac0821':'#c99985');
        fill.addColorStop(.36,color);fill.addColorStop(1,color);
        ctx.fillStyle=fill;
        const tip=.46+Math.min(a*.045,.66)-breakup*.46;
        ctx.beginPath();ctx.moveTo(.14,0);
        ctx.bezierCurveTo(-.44,-.32,-1.14,-1.27,tip,-.84+decay*.27);
        ctx.bezierCurveTo(.12,-.95,-.15,-.74,-.14,-.56);
        ctx.quadraticCurveTo(-.1,-.69,.19,-.67);
        ctx.quadraticCurveTo(-.22,-.54,.23,-.18);
        ctx.lineTo(.02,-.29);ctx.lineTo(.34,-.015);ctx.closePath();ctx.fill();
        ctx.fillStyle=color;ctx.beginPath();ctx.moveTo(-.21,-.22);
        ctx.quadraticCurveTo(-.83,-.76,-.28,-.94);
        ctx.quadraticCurveTo(-.73,-.67,-.21,-.22);ctx.fill();
        ctx.restore();
      }
    }
    // A second, low sheet crosses the silhouettes only at foot level.
    for(let i=0;i<(foreground?9:14);i++) {
      const u=(age-(i%5)*1.6)/24;
      if(u<=0||u>=1) continue;
      const x=front*(.34+.066*i)-59;
      const y=foreground?5-i%3*2:-4;
      const r=(foreground?14+i%4*6:36+i%5*17)*Math.sin(Math.PI*u);
      ctx.save();ctx.translate(x,y);ctx.scale(r,r);
      ctx.globalAlpha=opacity*(1-u)*(.8+i%3*.08);
      ctx.fillStyle=i%4===1?'#ffe1bc':'#fffef5';
      ctx.beginPath();ctx.moveTo(.65,0);ctx.lineTo(-1.4,.02);
      ctx.quadraticCurveTo(-.45,-.03,-1.32,-.62);
      ctx.lineTo(-.66,-.34);ctx.quadraticCurveTo(-1,-.87,-.83,-1.25);
      ctx.quadraticCurveTo(-.51,-.38,.65,0);ctx.fill();ctx.restore();
    }
    if(foreground) {
      for(let i=0;i<30;i++){
        const u=(age-i%7)/25;
        if(u<0||u>1)continue;
        const x=front*(.12+(i*17%29)/31)-30;
        const y=-Math.sin(u*Math.PI)*(12+i*31%112);
        ctx.save();ctx.translate(x,y);ctx.rotate(-1.1+u*2.2);
        ctx.globalAlpha=opacity*(1-u);ctx.fillStyle=i%3?'#fff9ed':'#ff3109';
        ctx.beginPath();ctx.moveTo(-3,0);ctx.lineTo(2,-1.7);
        ctx.lineTo(8+i%8,0);ctx.lineTo(1,1.6);ctx.fill();ctx.restore();
      }
    }
    ctx.restore();
  }

  function burstSurge(ctx,w,h,fx,cinema) {
    const {t,origin,contact,launch,scale,impact,beat}=fx;
    const s=Math.abs(scale);
    ctx.save();
    if (cinema && t<121) {
      // The bright core collapses into a narrow line behind the departing cape.
      const strength=clamp((t-91)/5,0,1)*(1-clamp((t-98)/22,0,1));
      const half=h*(.04+.35*strength);
      const beam=ctx.createLinearGradient(0,contact[1]-half,0,contact[1]+half);
      for(const [p,c] of [[0,'#ff220000'],[.21,'#ff3404cf'],[.39,'#ff975b'],[.414,'#ffffdc'],[.59,'#fffbed'],[.62,'#ff9967'],[.81,'#ff3404cc'],[1,'#ff220000']]) beam.addColorStop(p,c);
      ctx.fillStyle=beam;ctx.globalAlpha=strength;ctx.fillRect(0,0,w,h);
      ctx.fillStyle='#fff9ed';
      for (let i=0;i<11;i++){
        const x=((i*.37+t*.079)%1)*w;
        const y=contact[1]+(i%2?1:-1)*half*(.2+i*.071);
        ctx.globalAlpha=strength*(1-i*.07);
        ctx.fillRect(x,y,-Math.sign(scale)*w*(.1+i*.017),Math.max(.65,s*.7));
      }
    }
    if (launch>0) {
      ctx.save();ctx.translate(...origin);ctx.scale(scale,s);
      const dt=t-89;
      drawBurstWave(ctx,t,false);
      for(let i=0;i<34;i++){
        const u=clamp((dt-i%6*.7)/28,0,1);
        const x=(i*29%135)-48+u*(i%2?39:-13);
        const y=-Math.sin(Math.PI*u)*((i*17)%42+10);
        const r=(6+i%9)*Math.min(u*8,1)*(1+.42*u);
        ctx.globalAlpha=launch*(1-u*u);
        ctx.fillStyle='#bdaea6';
        ctx.beginPath();ctx.arc(x,y,r,0,2*Math.PI);ctx.fill();
        ctx.fillStyle=i%3?'#fff9ea':'#efe6dd';
        ctx.beginPath();ctx.arc(x-r*.19,y-r*.34,r*.88,0,2*Math.PI);ctx.fill();
      }
      for(let i=0;i<51;i++){
        const u=clamp((dt-i%5)/29,0,1);
        ctx.save();ctx.globalAlpha=launch;
        ctx.translate(i*41%129-44+u*74,-Math.sin(u*Math.PI)*(28+i*37%115));
        ctx.rotate(i+u*8);ctx.fillStyle=i%3?'#da001c':'#ff4142';
        ctx.beginPath();ctx.ellipse(0,0,2+i%4,1+i%2,0,0,Math.PI*2);ctx.fill();ctx.restore();
      }
      ctx.restore();
    }
    if (impact>0) {
      ctx.translate(...contact);ctx.scale(scale,s);ctx.rotate(-.49);
      ctx.scale(.59,1.30);ctx.globalAlpha=impact*.82;
      burstLight(ctx,beat===0?112:76,['#f8efff','#19b6ff','#2523b9c4','#0907479c','#06052d00']);
    }
    ctx.restore();
  }

  function burstStrike(ctx,fx) {
    const {beat,impact,age,contact,scale}=fx;
    if (impact<=0) return;
    ctx.save();ctx.translate(...contact);ctx.scale(scale,Math.abs(scale));
    ctx.globalCompositeOperation='lighter';ctx.globalAlpha=.42*impact;
    burstLight(ctx,61,['#f9edff','#ea27a0a8','#1c28ed66','#2920fc00']);
    if (beat===0) ctx.translate(-10+age*1.9,0);
    ctx.rotate([1.04,.18,-1.2,.85,-.27,1.42,.41,-.95][beat]);
    const length=(beat===0?164:beat===7?127:87)*(1+age*.036);
    for(const [width,color,alpha] of [[20,'#ff0341',.21],[10,'#f00449',.54],[5,'#ff257d',.92],[1.7,'#ffebe5',1]]){
      ctx.globalAlpha=impact*alpha;ctx.fillStyle=color;
      ctx.beginPath();ctx.moveTo(-length,0);ctx.lineTo(-7,-width);
      ctx.lineTo(length*.8,0);ctx.lineTo(4,width);ctx.closePath();ctx.fill();
    }
    for(let i=0;i<13;i++){
      const a=i*2.4+beat*.9;
      const r=12+age*5+i%5*3;
      ctx.save();ctx.rotate(a);ctx.globalAlpha=impact;
      ctx.fillStyle=i%3?'#ffe4ff':'#5685ff';
      ctx.beginPath();ctx.moveTo(r,-1.6);ctx.lineTo(r+14+i%4*9,0);ctx.lineTo(r,1.6);ctx.fill();ctx.restore();
    }
    ctx.restore();
  }

  const danceHold=14, danceInsert=46;
  function danceClock(time) {
    const offset=clamp(time*60-danceHold,0,danceInsert);
    return {source:time-offset/60,cut:Math.round(offset)};
  }
  function dancePresentationTime(time) {
    return time>danceHold/60 ? time+danceInsert/60 : time;
  }

  // Visible hair widths: pixels on ruby_dance.png and projected rig units
  // on the held pose (including the Hair attachment's local transform).
  const danceHeadWidths={portrait:500, actor:46.5, ratio:5};
  function danceShot(t,frame,camera,w,h,illustrated=false,zoom=1,cut=0) {
    const ramp=(a,b)=>{const u=clamp((t-a)/(b-a),0,1);return u*u*(3-2*u);};
    // Match the approved impact review: fixed 125% composition and native
    // samples from the brace through recovery. No tracking or extra flashes.
    const stage=(illustrated ? clamp(cut/7,0,1) : ramp(0,9))*(1-ramp(158,184));
    const fixed=camera.map((v,i)=>i===4?w/2+(v-w/2)*1.25:i===5?h/2+(v-h/2)*1.25:v*1.25);
    const hero=frame.draws.find(d=>d.node?.endsWith('/Skeleton2D/Shadow'))?.transform;
    const target=frame.draws.find(d=>d.node?.endsWith('/Visual/Shadow'))?.transform;
    if (!hero || !target) return null;
    const sign=Math.sign(camera[0]);
    const ease=u=>{u=clamp(u,0,1);return u*u*(3-2*u);};
    const portrait=illustrated ? ease(cut/7)*(1-ease((cut-37)/9)) : 0;
    const punch=.48*ramp(146,150)*(1-ramp(150,158));
    // Compose the insert around the eyes, the blade and the two actors.
    // The small figure deliberately overlaps the illustrated torso.
    let view=fixed, opponentView=fixed;
    if(portrait>0){
      const stageWidth=Math.min(w,h*1.88);
      // Both actors stand on the same plane. Their authored shadow centres
      // differ fractionally, so project both onto one screen-space baseline.
      const {height}=dancePortraitRect(w,h,1199/1312,cut);
      const portraitHead=height*danceHeadWidths.portrait/1312;
      const scale=zoom*portraitHead/(danceHeadWidths.ratio*danceHeadWidths.actor);
      const floor=h*.852;
      const place=(anchor,column)=>[sign*scale,0,0,scale,
        w*.5+sign*((column-.5)*stageWidth-scale*anchor[4]),floor-scale*anchor[5]];
      view=place(hero,.31);
      opponentView=place(target,.70);
    }
    return {camera:view,opponentView,stage,portrait,punch,sign,t,cut,pattern:'dance',
      afterglow:ramp(158,184)*(1-ramp(248,275)),
      contact:point(opponentView,target[4],target[5]-25)};
  }

  // Two forward revolutions. Keep the original recoil cadence after the brace.
  function singleCutPose(i){
    const span=(a,b,x,y)=>Math.round(x+(y-x)*(i-a)/(b-a));
    if(i<=14)return i;
    if(i<=20)return span(14,20,14,22);
    if(i<=72)return 94+2*(i-20);
    if(i<=79)return span(72,79,198,221);
    if(i<=94)return 222+i-80;
    if(i<=103)return span(94,103,236,252);
    if(i<=109)return i+149;
    return i+168;
  }

  // The last spin ends at lower left. Reverse under the grip, stay low,
  // then lift on the right. Axial roll is independent of this change of arc.
  // [sample, shaft angle in degrees, grip relative to chest X/Y, axial roll]
  // 右卡起手参考 rrb430_00–03。特写向左回身，举镰过头，披风留在右侧。
  // 29.5 秒原帧中刃已转到左下。身体仍沿原采样，单独校准持械轨迹。
  const introKeys=[
    [0,-180,4,0,180],[4,-129,10,0,180],
    [8,-118,12,-6,180],[12,-111,13,-13,180],[15,-111,13,-13,180],
    [17,-144,6,-9,135],[18,-176,0,-6,100],[19,-202,-5,-6,57],[20,-224,-9,-6,0]
  ];
  const secondTurn=[
    [30,-24,9,-5,0],[34,68,-1,-5,0],[38,179,-9,-6,0],
    [42,298,6,-6,0],[44,357,9,-5,0],[46,416,3,-5,0],
    [48,473,-6,-5,0],[50,478,-7,-6,0],[53,484,-5,-9,0],[55,490,-5,-10,0]
  ];
  const finishKeys=[
    [55,130,-5,-10,0],[58,144,-6,-10,0],[60,144,-7,-7,42],
    [61,126,-5,-7,74],[62,100,-2,-6,106],[63,74,3,-6,138],[65,74,7,-6,180],
    [67,26,12,-8,180],[69,-18,17,-10,180],[72,-22,19,-8,180],
    [76,-22,19,-8,180],[80,-22,19,-8,180],[82,-22,13,-8,180],[85,-22,-2,-11,180],
    [101,-22,0,-9,180],[103,9,0,-12,180],[105,53,2,-12,180],
    [106,58,3,-13,148],[107,63,4,-14,54],[108,67,4,-14,0],
    [109,82,4,-12,0],[110,104,3,-7,0],[111,121,2,-4,0],
    [112,136,0,-2,54],[113,149,-2,-1,180]
  ];
  function singleCutWeapon(draws,i){
    const keys=i<=20 ? introKeys : i>30 && i<=55 ? secondTurn : i>55 ? finishKeys : null;
    if(!keys)return draws;
    const anchor=suffix=>draws.find(d=>d.node.endsWith(suffix))?.transform;
    const grip=anchor('/Lever/Art0'), butt=anchor('/EdgeEnd/Art0');
    const face=anchor('/Head/Face'), body=anchor('/Chest/Body');
    if(!grip || !butt || !face || !body)return draws;
    const j=Math.max(1,keys.findIndex(k=>k[0]>=i)),from=keys[j-1],to=keys[j];
    const u=(i-from[0])/(to[0]-from[0]);
    const [,degrees,x,y,roll]=from.map((v,k)=>v+(to[k]-v)*u);
    const slope=Math.atan2(grip[5]-butt[5],grip[4]-butt[4]);
    const angle=degrees*Math.PI/180;
    // 二维分件翻面只切换弯刃所在侧，始终保持原来的长宽和握点。
    const normal=roll>90 ? -1 : 1;
    const c=Math.cos(slope),s=Math.sin(slope),a=Math.cos(angle),b=Math.sin(angle);
    // Slide the contact point toward the butt as the blade rises. Keep the
    // same grip through recoil and return to the native grip on recovery.
    const uSlide=clamp(Math.min(i-65,108-i)/7,0,1);
    const slide=.5*uSlide*uSlide*(3-2*uSlide);
    const reach=slide*Math.hypot(grip[4]-butt[4],grip[5]-butt[5]);
    const shaft=multiply([a,b,-b*normal,a*normal,body[4]+x+a*reach,body[5]+y+b*reach],
      [c,-s,s,c,-c*grip[4]-s*grip[5],s*grip[4]-c*grip[5]]);
    const posed=draws.map(d=>{
      let m;
      if(d.node.includes('/Skeleton2D/Sword/'))m=shaft;
      else if((i>=8 && i<=17) || (i>=60 && i<104)){
        if(d.node.includes('/Chest/Head/'))m=[-1,0,0,1,2*face[4],0];
        else if(d.node.endsWith('/Cape/Mantle'))m=[-1,0,0,1,2*body[4],0];
      }
      return m ? {...d,transform:multiply(m,d.transform)} : d;
    });
    // 特写原帧中脸在镰杆前，保持原头部各分件内部的遮挡顺序。
    if(i<=20){
      const head=d=>d.node.includes('/Chest/Head/');
      return posed.filter(d=>!head(d)).concat(posed.filter(head));
    }
    return posed;
  }

  const spinHits=[30,48];
  function singleCutClip(base){
    const shadowX=t=>base.frames[t].draws.find(d=>d.node.endsWith('/Skeleton2D/Shadow'))?.transform[4] ?? 0;
    // Cancel only the travelling clip's forward motion after contact.
    // Recoil is measured from the firing pose. World-space hit effects stay put.
    const contact=shadowX(150);
    const approach=shadowX(22), fire=shadowX(222);
    const ease=x=>{x=clamp(x,0,1);return x*x*(3-2*x);};
    const frames=Array.from({length:114},(_,i)=>{
      const pose=singleCutPose(i), original=base.frames[pose];
      const reaction=i>=spinHits[0] && i<spinHits[1] ? 150+i-spinHits[0] : pose;
      const dx=i<=20 ? 0 : i<30 ? approach+(contact-approach)*ease((i-20)/10)-shadowX(pose) :
        contact-(pose<222 ? shadowX(pose) : fire);
      const draws=original.draws.filter(d=>d.node.startsWith('Hero/') &&
        !(i<80 && d.node.includes('/PetalBurstVFX/Wind/'))).map(d=>{
        if(!dx || d.node.startsWith("Hero/PetalBurstVFX/"))return d;
        const transform=d.transform.slice();transform[4]+=dx;
        return {...d,transform};
      });
      const target=base.frames[reaction].draws.filter(d=>!d.node.startsWith('Hero/'));
      return {draws:target.concat(singleCutWeapon(draws,i)),pose};
    });
    const events=[['切入',15],['第一斩',spinHits[0]],['第二斩',spinHits[1]],['低位换握',60],['右下提镰',65],['反握提镰',69],['架镰',72],['开火',80],['回切',82],['反握定势',98],['收镰',104]]
      .map(([name,t])=>({name,time:t/60}));
    return {...base,frames,events,duration:(frames.length-1)/60,frameCount:frames.length,loop:false,singleCut:true};
  }

  // BBTAG 29.0–29.8s, hits 3–6. The blade ring belongs to the
  // attacker. Target sparks and crossing hit streaks are separate layers.
  function spinPhase(i,frame){
    if(i<=20 || i>=59)return null;
    const anchor=suffix=>frame.draws.find(d=>d.node.endsWith(suffix))?.transform;
    const root=anchor('/Skeleton2D/Shadow'), edge=anchor('/BotFronBlade2/Art0');
    if(!root || !edge)return null;
    const x=root[4], y=root[5]-18;
    const angle=Math.atan2((edge[5]-y)/44,(edge[4]-x)/55);
    const grow=clamp((i-20)/10,0,1), leave=clamp((i-50)/9,0,1);
    const coverage=(.55+.41*clamp((i-29)/9,0,1))*grow*(1-leave);
    return {x,y,angle,coverage,reach:Math.hypot(edge[4]-x,(edge[5]-y)/.8),alpha:Math.min(1,grow*3)*(1-leave*leave)};
  }

  // 特效局部坐标。以镰刃当前方向定头，沿倾斜圆轨道向后铺开。
  // 两个接触点沿用动作事件。末段只收尾，不能让尾端跨过刃头。
  function ribbonSample(i,mode) {
    return mode==='sheet' ? i-i%2 : i;
  }
  // 第二次接触时，实刃已经掠过目标。亮部留在接触侧，刃带仍跟着镰头。
  function ribbonFocus(phase,i){
    if(i<=44 || i>=52)return 0;
    const distance=Math.abs(phase.angle)/(2*Math.PI*phase.coverage);
    return Math.min(.56,distance)*Math.exp(-Math.pow((i-spinHits[1])/3,2));
  }
  function ribbonMesh(phase,i,yaw,out) {
    const {angle,coverage}=phase;
    const punch=Math.exp(-Math.pow(Math.min(Math.abs(i-spinHits[0]),Math.abs(i-spinHits[1]))/2.3,2));
    const lean=.63+.085*Math.sin((i-spinHits[0])*.21);
    const tilt=Math.sin(lean), up=Math.cos(lean);
    const c=Math.cos(yaw),s=Math.sin(yaw),focus=ribbonFocus(phase,i);
    let k=0;
    for(let n=0;n<=160;n++){
      const u=n/160,trail=(u-.0875)*coverage;
      const a=angle-2*Math.PI*trail;
      const ca=Math.cos(a),sa=Math.sin(a);
      const head=Math.exp(-Math.pow((u-.0875)/.122,2));
      const light=Math.exp(-Math.pow((u-.0875-focus)/.122,2));
      const width=(1.04-.29*u+.18*light+.14*light*punch)*Math.min(1,.6+coverage);
      for(const v of [-1,1]){
        const r=55+(phase.reach-55)*Math.exp(-trail*trail*14)+2.8*Math.sin(trail*4.8)+v*15.8*width;
        const x=r*ca;
        // 轨迹沿深度稍微展开，外缘与内缘有不同的倾角。
        const lift=trail*(6*Math.sin(i*.14)-3)+v*4*Math.sin(2*a+i*.08);
        const y=r*sa*(up+(.8-up)*head)-lift*tilt;
        const z=r*(sa*tilt+.48*ca)+lift*up+head*12;
        out[k++]=c*x+s*z;out[k++]=y;out[k++]=c*z-s*x;
        out[k++]=u;out[k++]=v;
      }
    }
    return punch;
  }

  // 无缝笔触控制图。R 控宽度与流动，G 为细丝，B 为消散阈值。
  function ribbonInk(){
    const w=512,h=128,pixels=new Uint8Array(w*h*4);
    let seed=4723;
    function field(nx,ny){
      const values=Float32Array.from({length:nx*ny},()=>{
        seed=(Math.imul(seed,1664525)+1013904223)>>>0;
        return seed/4294967296;
      });
      const at=(x,y)=>values[(y%ny)*nx+x%nx];
      const mix=(a,b,t)=>a+(b-a)*t*t*(3-2*t);
      return (x,y)=>{
        x*=nx/w;y*=ny/h;
        const a=Math.floor(x),b=Math.floor(y);
        return mix(mix(at(a,b),at(a+1,b),x-a),mix(at(a,b+1),at(a+1,b+1),x-a),y-b);
      };
    }
    const broad=field(7,5),grain=field(19,34),fiber=field(9,63),tear=field(13,16);
    for(let y=0,k=0;y<h;y++)for(let x=0;x<w;x++){
      const g=grain(x,y);
      pixels[k++]=190*broad(x,y)+65*g;
      pixels[k++]=190*fiber(x,y)+65*g;
      pixels[k++]=180*tear(x,y)+75*g;
      pixels[k++]=255;
    }
    return pixels;
  }

  // 同一网格按深度分到左右两个透明区，分别合成到人物前后。
  // 按需烘焙前后层。30 Hz 复用 60 Hz 的偶数帧，切换时不改角色时钟。
  class SpinRibbon {
    constructor(){
      this.size=384;
      this.surface=document.createElement('canvas');
      this.surface.width=this.size*2;this.surface.height=this.size;
      const gl=this.gl=this.surface.getContext('webgl',{premultipliedAlpha:true,antialias:false});
      if(!gl)throw new Error('旋镰材质需要 WebGL，可手动选择旧版单图。');
      this.vertices=new Float32Array(161*2*5);
      this.sheet=new Map();
      this.surface.addEventListener('webglcontextlost',e=>e.preventDefault());
      this.surface.addEventListener('webglcontextrestored',()=>this.init());
      this.init();
    }
    init(){
      const gl=this.gl,program=gl.createProgram();
      function attach(type,source){
        const shader=gl.createShader(type);
        gl.shaderSource(shader,source);gl.compileShader(shader);
        if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(shader));
        gl.attachShader(program,shader);gl.deleteShader(shader);
      }
      attach(gl.VERTEX_SHADER,`
        attribute vec3 pos;
        attribute vec2 uv;
        varying vec3 stroke;
        void main(){
          stroke=vec3(uv,pos.z);
          gl_Position=vec4(pos.x/80.,-pos.y/80.,pos.z/90.,1.);
        }`);
      attach(gl.FRAGMENT_SHADER,`
        precision highp float;
        varying vec3 stroke;
        uniform sampler2D ink;
        uniform float tick,front,hit,opacity,focus;
        float line(float x,float w){return 1.-smoothstep(w,w+.036,abs(x));}
        void main(){
          if((stroke.z>=0.) != (front>0.))discard;
          float u=stroke.x,v=stroke.y;
          vec3 flow=texture2D(ink,vec2(u*.84-tick*.013,.43+v*.36)).rgb-.5;
          vec3 dry=texture2D(ink,vec2(u*1.33+tick*.008,.5+v*.44+flow.r*.17)).rgb-.5;
          float taper=smoothstep(0.,.09,u)*(1.-smoothstep(.59,1.,u));
          float cut=1.-smoothstep(.79,1.03,u+.19*dry.b+.07*flow.g);
          float crest=exp(-pow(abs((u-.088-focus)*10.),2.));
          float width=(.326+.105*crest+.046*hit+.225*flow.r)*taper;
          float d=v+.085*flow.r+.032*dry.g+.08*sin(6.28*u)-.09;
          float brush=line(d,width)*smoothstep(.005,.055,taper);
          float rim=line(d-width*.69,width*(.135+.075*crest+.04*hit)+.021)*brush;
          float vein=line(d+.03-.17*flow.r,.011+.022*max(0.,flow.g))*smoothstep(-.06,.26,dry.b);
          float notch=smoothstep(.13,.29,dry.g-.13*flow.b)*line(d+width*.5,.063);
          brush*=1.-.83*notch;
          float ragged=step(.14,dry.g+flow.r*.35);
          float split=line(d+width*.83+.09*dry.b,.024+.04*ragged)*ragged;
          float fine=line(d-.55+.17*u+.05*flow.r,.012+.025*ragged)
            +line(d-.7+.28*u,.006)*smoothstep(-.16,.25,dry.b)
            +line(d+.66-.4*u+.09*flow.r,.021)*smoothstep(-.09,.15,flow.g);
          float barb=line(d+.8-5.3*u,.008+.084*crest)*(1.-smoothstep(.10,.17,u));
          float flash=crest*(.63+.6*hit)*smoothstep(-.29,.21,d+flow.g*.5)*brush;
          vec3 red=mix(vec3(.20,.008,.06),vec3(1.,.018,.073),
                       smoothstep(-.32,-.034,d+.22*flow.g));
          vec3 color=mix(red,vec3(1.,.80,.73),split*.82);
          color=mix(color,vec3(1.,.99,.97),clamp(rim+flash+fine+barb+vein*.8,0.,1.));
          float pen=clamp(brush+split+fine+barb+vein,0.,1.)*cut;
          float bloom=exp(-abs(d-width*.7)*6.)*(.35+.46*crest)*cut;
          float alpha=max(pen,bloom)*opacity*smoothstep(.0,.045,u)*(1.-smoothstep(.93,1.,u));
          gl_FragColor=vec4(mix(vec3(1.,.035,.10),color,pen)*alpha,alpha);
        }`);
      gl.linkProgram(program);
      if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(program));
      gl.useProgram(program);
      gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
      for(const [name,count,start] of [['pos',3,0],['uv',2,12]]){
        const loc=gl.getAttribLocation(program,name);
        gl.enableVertexAttribArray(loc);gl.vertexAttribPointer(loc,count,gl.FLOAT,false,20,start);
      }
      gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,512,128,0,gl.RGBA,gl.UNSIGNED_BYTE,ribbonInk());
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
      this.uniform=Object.fromEntries(['tick','opacity','hit','front','focus'].map(k=>[k,gl.getUniformLocation(program,k)]));
    }
    prepare(clip,i,phase){
      const mode=clip.spinMode,gl=this.gl,size=this.size;
      if(gl.isContextLost())throw new Error('旋镰 WebGL 上下文已中断');
      const baked=mode==='sheet'||mode==='sheet60';
      if(this.owner!==clip.frames){this.sheet.clear();this.owner=clip.frames;}
      const tick=ribbonSample(i,mode);
      if(baked && this.sheet.has(tick))return this.sheet.get(tick);
      const sample=tick===i?phase:spinPhase(tick,clip.frames[tick]);
      if(!sample)return null;
      const hit=ribbonMesh(sample,tick,mode==='side'?1.19:0,this.vertices);
      gl.bufferData(gl.ARRAY_BUFFER,this.vertices,gl.DYNAMIC_DRAW);
      gl.uniform1f(this.uniform.tick,tick);
      gl.uniform1f(this.uniform.hit,hit);
      gl.uniform1f(this.uniform.focus,ribbonFocus(sample,tick));
      gl.uniform1f(this.uniform.opacity,sample.alpha);
      gl.clear(gl.COLOR_BUFFER_BIT);
      for(let j=0;j<2;j++){
        gl.viewport(j*size,0,size,size);
        gl.uniform1f(this.uniform.front,j);
        gl.drawArrays(gl.TRIANGLE_STRIP,0,this.vertices.length/5);
      }
      if(!baked)return this.surface;
      const frame=document.createElement('canvas');
      frame.width=size*2;frame.height=size;
      frame.getContext('2d').drawImage(this.surface,0,0);
      this.sheet.set(tick,frame);
      return frame;
    }
  }
  function drawRibbon(ctx,shot,front){
    const {ribbon,spin,camera}=shot;
    const size=ribbon.height;
    ctx.save();
    ctx.translate(...point(camera,spin.x,spin.y));
    ctx.scale(camera[0],camera[3]);
    ctx.drawImage(ribbon,front?size:0,0,size,size,-80,-80,160,160);
    ctx.restore();
  }


  let spinTexture, spinSurface;
  function spinCut(ctx,shot,phase){
    if(!spinTexture?.naturalWidth)return;
    const {x,y,angle,coverage,alpha}=phase;
    const [cx,cy]=point(shot.camera,x,y);
    if(!spinSurface){
      spinSurface=document.createElement('canvas');
      spinSurface.width=spinSurface.height=512;
    }
    const layer=spinSurface.getContext('2d');
    layer.clearRect(0,0,512,512);
    layer.drawImage(spinTexture,0,0,512,512);
    // Fade along the brush stroke, including the leading edge at the blade.
    const mask=layer.createConicGradient(.34-coverage*2*Math.PI,256,256);
    mask.addColorStop(0,'#0000');
    mask.addColorStop(.29*coverage,'#000c');
    mask.addColorStop(.55*coverage,'#000');
    mask.addColorStop(.92*coverage,'#000');
    mask.addColorStop(coverage,'#0000');
    mask.addColorStop(1,'#0000');
    layer.save();layer.globalCompositeOperation='destination-in';
    layer.fillStyle=mask;layer.fillRect(0,0,512,512);layer.restore();
    ctx.save();
    ctx.translate(cx,cy);
    ctx.scale(shot.camera[0]*55,shot.camera[3]*44);
    ctx.rotate(angle);
    ctx.globalAlpha=alpha;
    ctx.drawImage(spinSurface,-1.32,-1.32,2.64,2.64);
    ctx.restore();
  }

  function danceForeground(ctx,shot) {
    const {t}=shot;
    if(shot.ribbon)drawRibbon(ctx,shot,true);
    else if(shot.spin && shot.legacySpin)spinCut(ctx,shot,shot.spin);
    if(t>=224 && t<240) danceFinisher(ctx,shot);
  }

  // The cut crosses the viewport. Its wash, red edge and petals decay
  // independently, unlike the actor-sized arcs used during the spin.
  function finisherLight(age){
    const out=(hold,end)=>1-clamp((age-hold)/(end-hold),0,1);
    return {white:out(1,7),red:out(5,10),wash:out(3,10),petals:out(8,16)};
  }

  function danceFinisher(ctx,{contact,sign,t}){
    const w=ctx.canvas.width,h=ctx.canvas.height,span=Math.hypot(w,h);
    const age=t-224,{white,red,petals}=finisherLight(age);
    const size=Math.min(h,w*.68),angle=-.397;
    ctx.save();ctx.translate(...contact);ctx.scale(sign,1);ctx.rotate(angle);
    if(red>0){
      const depth=size*(.064+.044*white);
      const band=ctx.createLinearGradient(0,-depth*2,0,depth*2);
      ['#ed001400','#ff182da8','#ff9a60','#ff2134bc','#bb001000'].forEach((c,i)=>band.addColorStop(i/4,c));
      ctx.globalAlpha=red*.86;ctx.fillStyle=band;
      ctx.fillRect(-span,-depth*2,2*span,depth*4);
      // Uneven strips run off both sides, with narrow gaps in the outer paint.
      const cut=(y,thickness,tilt,color,alpha,center=0,reach=1.4)=>{
        ctx.globalAlpha=alpha;
        ray(ctx,center*span,y*depth,tilt,span*reach,depth*thickness,color);
      };
      cut(.1,.88,-.008,'#f41022',red,-.28);
      cut(-1.04,.18,-.015,'#c50923',red,-.18,.86);
      cut(.98,.22,.011,'#fc2436',red,.04);
      cut(-.24,.43,.006,'#fff7d3',white);
      cut(.4,.10,-.002,'#ffffff',red*.94,-.1);
      cut(-.72,.08,-.009,'#fffced',white,-.36);
      for(let i=0;i<23;i++){
        const side=i%2?1:-1;
        const x=((i*.618)%1-.64-age*.012)*w;
        ctx.globalAlpha=red;
        ray(ctx,x,side*depth*(.72+i%5*.26),.018*Math.sin(i),
          w*(.042+.026*(i%5)),depth*(.026+.042*(i%4)),i%4?'#ff1c24':'#fff0d4');
      }
      ctx.save();ctx.globalCompositeOperation='lighter';ctx.globalAlpha=red;
      ctx.scale(1.6,.85);
      flare(ctx,0,0,size*(.31+.20*white),['#fff8f2','#ff388baf','#ff183100']);
      ctx.restore();
      ctx.save();ctx.rotate(-angle);ctx.globalCompositeOperation='lighter';
      ctx.globalAlpha=red;
      ray(ctx,0,0,1.04,h*.81,size*.062,'#df0844');
      ray(ctx,0,0,1.04,h*.68,size*.019,'#ffbac8');
      ctx.restore();
    }
    for(let i=0;i<108;i++){
      const u=(i*.618034)%1,v=Math.sin(i*83.17);
      const x=(u-.68)*w*(.81+.048*age);
      const y=v*size*(.04+(i%7)*.024+.014*age);
      const r=size*(.004+.0036*(i%5));
      ctx.save();ctx.translate(x,y);ctx.rotate(i+age*.29);
      ctx.globalAlpha=petals*(1-white*.68);
      ctx.fillStyle=['#ec1221','#ff4023','#a60719'][i%3];
      ctx.beginPath();ctx.moveTo(-r,0);ctx.quadraticCurveTo(0,-r,r,-r*.55);
      ctx.lineTo(.66*r,0);ctx.lineTo(r,r*.45);ctx.quadraticCurveTo(0,r,-r,0);ctx.fill();ctx.restore();
    }
    ctx.restore();
  }

  // All timings refer to the existing 60 Hz sample clock, including holds.
  // Target motion belongs to the pose even when the cinematic effects are off.
  function reaperLift(t){
    const ease=(a,b)=>{const u=clamp((t-a)/(b-a),0,1);return u*u*(3-2*u);};
    return (38*ease(136,144)+15*ease(144,202))*(1-ease(285,305));
  }

  // Presentation frames relative to 42.60 s. The 32-sample hold is 163 film frames.
  // These are the starts of the visible pulses, not new combat hits.
  const moonFlashes=[19,45,71,92,118,147,164,209];
  function reaperMoonBeat(t){
    if(t<202 || t>=285)return null;
    const clock=reaperTime(t/60)*60-202;
    const start=moonFlashes.findLast(f=>clock+.00001>=f);
    const age=start==null?99:Math.max(0,clock-start);
    const strength=start===209?1.46:start===164?1.22:1;
    const envelope=age<12?Math.exp(-age*.33)*(1-age/12):0;
    const shake=strength*envelope*Math.cos(age*1.45);
    const recoil=strength*(age<2?1:Math.max(0,1-(age-2)/8)**3);
    const seconds=reaperReferenceAt(t).seconds;
    // The last wide sample is 44.446100. There is no zoom ramp.
    const push=seconds>=moonCloseAt?1:0;
    return {clock,age,start,shake,recoil,push,cloud:moonCloudMotion(seconds)};
  }

  function reaperSourceTick(seconds){
    // A range input can round the cut to 284.99999999 while frameAt already
    // samples 285. Use the same tolerance for the material and the pose.
    const tick=seconds*60;
    return Math.abs(tick-Math.round(tick))<5e-6?Math.round(tick):tick;
  }

  function reaperMoonPose(t){
    const beat=reaperMoonBeat(t);
    if(!beat||beat.age>=7)return t;
    // Freeze only the pose. Keep the reference, camera and material on film time.
    const hold=beat.start===209?2:1;
    const span=beat.start===209?5:7;
    const lag=beat.age<=hold?beat.age:hold*(span-beat.age)/(span-hold);
    return reaperTime((beat.clock+202-lag)/60,true)*60;
  }

  // The launch comes from the sampled take. Only the illustrated wind-up
  // gets a separate camera and a local adjustment about the existing grip.
  function reaperIntro(t) {
    const rise=(a,b)=>{const u=clamp((t-a)/(b-a),0,1);return u*u*(3-2*u);};
    const enter=rise(4,15), exit=rise(43,56), hold=enter*(1-exit);
    return {hold, enter, exit, drift:clamp((t-10)/42,0,1),
      pulse:rise(17,26)*(1-rise(27,41)), settle:rise(1,13)*(1-rise(50,57))};
  }

  function reaperWindup(draws,t) {
    if(t<=0 || t>=57)return draws;
    const joint=name=>draws.find(d=>d.node.endsWith(name))?.transform;
    const grip=joint('/Lever/Art0'),end=joint('/EdgeEnd/Art0'),face=joint('/Head/Face');
    if(!grip || !end || !face)return draws;
    const {settle}=reaperIntro(t);
    const around=(p,angle,dy)=>{
      const c=Math.cos(angle),s=Math.sin(angle);
      return [c,s,-s,c,p[4]*(1-c)+p[5]*s,p[5]*(1-c)-p[4]*s+dy];
    };
    const angle=Math.atan2(end[5]-grip[5],end[4]-grip[4]);
    const weapon=around(grip,-angle*settle,4.2*settle);
    const nod=around(face,.115*settle,1.5*settle);
    return draws.map(draw=>{
      if(!draw.node.startsWith('Hero/'))return draw;
      if(draw.node.includes('/Skeleton2D/Sword/'))return {...draw,transform:multiply(weapon,draw.transform)};
      if(!draw.node.includes('/Chest/Head/'))return draw;
      const posed={...draw,transform:multiply(nod,draw.transform)};
      if(draw.node.endsWith('/Eyes') && draw.type==='sprite' && t>=6 && t<51) {
        // Keep the lower contour of the equipped eye sprite on its own bone.
        const [x,y,w,h]=draw.sourceRect, [dx,dy,dw,dh]=draw.destRect;
        const edge=t===6||t===50?18:22;
        posed.sourceRect=[x,y+h*edge/32,w,h*(27-edge)/32];
        posed.destRect=[dx,dy+dh*(edge-5)/32,dw,dh*(27-edge)/32];
      }
      return posed;
    });
  }

  function reaperPortraitRect(w,h,ratio,t) {
    const {enter,exit,drift}=reaperIntro(t);
    const stage=Math.min(w,h*1.86);
    const height=Math.min(h*1.50,stage*.93)*(1+.095*drift);
    const width=height*ratio;
    const eyeX=w*.5+stage*(-.238+.082*(1-enter)-.036*drift-.135*exit);
    const eyeY=h*(.325-.037*drift+.024*(1-enter));
    return {x:eyeX-width*826/1536,y:eyeY-height*401/1024,width,height,eyeX,eyeY};
  }

  function reaperShot(t,frame,camera,w,h,illustrated=false,zoom=1,cut=0,fixed=false,releaseFrame=null) {
    const target=frame.draws.find(d=>d.node?.endsWith('/Visual/Shadow'))?.transform;
    if (!target) return null;
    const ease=(a,b)=>{const u=clamp((t-a)/(b-a),0,1);return u*u*(3-2*u);};
    const stage=ease(0,12)*(1-ease(388,423));
    if(!stage) return null;
    const sign=Math.sign(camera[0]);
    const intro=illustrated&&!fixed&&t<64 ? reaperIntro(t) : null;
    const portrait=intro?.hold || 0;
    const night=ease(136,152)*(1-ease(351,387));
    const charge=ease(2,17)*(1-ease(51,73));
    const lift=reaperLift(t);
    const moon=reaperMoonBeat(t);
    const push=moon&&!fixed?moon.push:0;
    const cutIn=t<285?ease(185,202):0;
    const kick=ease(57,89)*(1-ease(116,155));
    const scale=Math.min(w/330,h/213)*zoom*(1+.12*charge+cutIn*(-.18+.37*push)+.39*kick);
    const x=target[4]-78+55*night+43*kick+105*ease(350,390);
    const y=target[5]-37-22*night-lift*.62-9*ease(285,305)*(1-ease(348,382))
      -8*ease(248,277)*(1-ease(317,350));
    const dx=moon?moon.shake*scale*2.4:0;
    const dy=moon?(-moon.shake*1.75+moon.recoil*.86)*scale:0;
    const framed=[sign*scale,0,0,scale,w/2-sign*scale*(x+cutIn*(30+4*push))+sign*dx,
      h/2-scale*y+cutIn*scale*(15+4*push)+dy];
    const view=fixed?camera:camera.map((v,i)=>v+(framed[i]-v)*stage);
    let opponentView;
    // Frame both fighters with one camera. Hold the wider lens through the
    // airborne turn so the blade clears the edge, then push in for contact.
    if(illustrated&&!fixed&&t<96){
      const hero=frame.draws.find(d=>d.node.endsWith('/Skeleton2D/Shadow'))?.transform;
      if(hero){
        const sceneWidth=Math.min(w,h*1.86);
        const takeoff=ease(43,72);
        const blend=ease(0,14)*(1-ease(80,96));
        const fit=sceneWidth/(451-59*takeoff)*zoom;
        const ground=h*(.775-.045*takeoff);
        const anchor=[sign*fit,0,0,fit,
          w*.5+sign*(sceneWidth*(.282-.13*takeoff)-fit*target[4]),ground-fit*hero[5]];
        for(let i=0;i<6;i++)view[i]+=(anchor[i]-view[i])*blend;
        opponentView=view.slice();
        opponentView[5]+=view[3]*(hero[5]-target[5])*blend;
      }
    }
    if(moon){
      const source=(moon.start===209 && releaseFrame)?releaseFrame:frame;
      const joint=source.draws.find(d=>d.node?.endsWith('/bolts1/Art0'))?.transform;
      const kickback=fixed?0:moon.recoil*2.55;
      moon.shift=[sign*kickback*scale,-kickback*scale];
      // The last pulse has already left the blade when it breaks free.
      const pivot=joint?point(view,joint[4],joint[5]):point(view,target[4],target[5]-29-lift);
      moon.origin=pivot.map((p,i)=>p+moon.shift[i]);
      moon.tracer=joint?pivot:null;
      moon.shakeX=fixed?0:dx;
      moon.shakeY=fixed?0:dy;
    }
    return {t,sign,stage,camera:view,opponentView,portrait,intro,punch:0,pattern:'reaper',night,charge,lift,push,moon,
      origin:point(view,target[4]-134,target[5]-20),
      riseContact:point(view,target[4],target[5]-10-lift-19*ease(136,144)),
      contact:point(view,target[4],target[5]-29-lift)};
  }

  function flare(ctx,x,y,r,colors) {
    const g=ctx.createRadialGradient(x,y,0,x,y,r);
    colors.forEach((color,i)=>g.addColorStop(i/(colors.length-1),color));
    ctx.fillStyle=g;ctx.fillRect(x-r,y-r,2*r,2*r);
  }

  function ray(ctx,x,y,angle,length,width,color) {
    ctx.save();ctx.translate(x,y);ctx.rotate(angle);ctx.fillStyle=color;
    ctx.beginPath();ctx.moveTo(-length,0);ctx.lineTo(0,-width);
    ctx.lineTo(length,0);ctx.lineTo(0,width);ctx.fill();ctx.restore();
  }

  let skyArt,impactArt,cloudBank;
  const moonCloseAt=44.479433;
  function moonCloudMotion(seconds){
    // Displacement relative to the moon in a 980px-wide player. The left
    // and right banks also rise/fall by about 4px over the same 1.4s.
    const elapsed=seconds-moonCloseAt;
    return {x:-elapsed*11.5/980,angle:elapsed*.007};
  }

  function moonCloudBank(){
    if(cloudBank)return cloudBank;
    // Feather through the empty sky between the lunar rim and cloud tops.
    // Composite the lower exposure once, so there is no static bank beneath it.
    const canvas=document.createElement('canvas');
    const w=canvas.width=skyArt.naturalWidth,h=canvas.height=skyArt.naturalHeight;
    const mask=canvas.getContext('2d');
    mask.drawImage(skyArt,0,0);
    mask.globalCompositeOperation='destination-in';
    mask.filter='blur(13px)';
    mask.beginPath();
    mask.moveTo(-60,540);
    mask.bezierCurveTo(340,540,320,783,818,785);
    mask.bezierCurveTo(1270,791,1320,484,w+60,486);
    mask.lineTo(w+60,h+60);
    mask.lineTo(-60,h+60);
    mask.fill();
    cloudBank=canvas;
    return canvas;
  }
  function reaperBackdrop(ctx,w,h,shot){
    const {stage,t,origin}=shot;
    ctx.save();
    ctx.globalAlpha=stage;
    ctx.fillStyle='#080411';ctx.fillRect(0,0,w,h);
    if(t>=50 && t<170){
      ctx.globalAlpha=stage*clamp((t-50)/18,0,1)*(1-clamp((t-152)/18,0,1))*.44;
      ReaperMaterial(ctx,shot,5);
      ctx.globalAlpha=stage;
    }
    if(t<64){
      if(shot.intro){
        const {pulse,hold}=shot.intro;
        const haze=ctx.createRadialGradient(...origin,0,...origin,h*.88);
        haze.addColorStop(0,'#9f112d');haze.addColorStop(.52,'#51091c');haze.addColorStop(1,'#16051000');
        ctx.globalAlpha=stage*(.38*hold+.35*pulse);
        ctx.fillStyle=haze;ctx.fillRect(0,0,w,h);
        ctx.globalAlpha=stage*(.30+.5*pulse)*(1-.95*clamp((t-36)/20,0,1));
        ctx.globalCompositeOperation='lighter';
      }
      ReaperMaterial(ctx,shot,0,origin);
    }
    if(t>=202 && t<285)reaperSky(ctx,w,h,shot);
    if(t>=285 && t<423)ReaperMaterial(ctx,shot,4);
    ctx.restore();
    ReaperPetals.draw(ctx,shot,false);
    if(shot.portrait>0)ReaperPetals.draw(ctx,shot,true);
  }

  function reaperSky(ctx,w,h,shot){
    const {t,sign}=shot;
    if(skyArt.naturalWidth){
      ctx.save();
      ctx.globalAlpha*=clamp((t-178)/20,0,1);
      const cloud=shot.moon?.cloud || moonCloudMotion(42.6);
      const dx=(shot.moon?.shakeX||0)*.55,dy=(shot.moon?.shakeY||0)*.55;
      const sw=skyArt.naturalWidth,sh=skyArt.naturalHeight;
      const scale=Math.max(w/sw,h/sh)*1.02*(1+.19*shot.push);
      ctx.translate(w*.5+sign*dx,h*.5+dy);
      ctx.scale(sign*scale,scale);
      // Only the star field and moon stay registered between shots.
      ctx.drawImage(skyArt,-sw/2,-sh/2);
      const pivot=sh*.32;
      ctx.translate(cloud.x*sw,pivot);
      ctx.rotate(cloud.angle);
      ctx.scale(1.06,1.06);
      ctx.drawImage(moonCloudBank(),-sw/2,-sh/2-pivot);
      ctx.restore();
    }
  }

  function reaperLayers(draws,tick){
    if(tick<78||tick>=109)return draws;
    return draws.filter(d=>!d.node.startsWith('Hero/')).concat(draws.filter(d=>d.node.startsWith('Hero/')));
  }

  function reaperImpactAt({t,contact}){
    // Only the kick has a visible spark. The low hook holds until the diagonal flash.
    if(t<94||t>=101)return null;
    return {pivot:contact,age:t-94};
  }

  function reaperFront(ctx,shot){
    const {t,camera,sign}=shot;
    const hit=reaperImpactAt(shot);
    if(hit&&impactArt.naturalWidth){
      const {pivot,age}=hit;
      const tile=Math.min(27,Math.floor(age*1.35));
      const cols=impactArt.naturalWidth/216;
      const scale=Math.abs(camera[0])*.72;
      ctx.save();ctx.translate(...pivot);ctx.scale(sign*scale,scale);
      ctx.globalAlpha=1-clamp((age-2)/5,0,1);
      ctx.drawImage(impactArt,(tile%cols)*216,Math.floor(tile/cols)*136,216,136,-84,-80,216,136);
      ctx.restore();
    }
    if(t>=136&&t<355){
      ctx.save();
      // The MOD has an empty exposure before the moon pose. Reveal both
      // actors together when that pose starts, under the same soft flash.
      if(t>=178&&t<202)reaperSky(ctx,ctx.canvas.width,ctx.canvas.height,shot);
      if(t<202)ReaperMaterial(ctx,shot,1,shot.riseContact);
      if(t>181&&t<285){
        ctx.globalCompositeOperation='lighter';
        ReaperMaterial(ctx,shot,2,shot.moon?.origin??shot.contact);
        if(shot.moon?.tracer && shot.moon.age<10){
          ctx.globalCompositeOperation='source-over';
          ReaperMaterial(ctx,shot,6,shot.moon.tracer);
        }
      }
      if(t>=285)ReaperMaterial(ctx,shot,3,shot.contact);
      ctx.restore();
    }
    if(!shot.portrait)ReaperPetals.draw(ctx,shot,true);
  }

  // Behind the live sample only. Keep the native cape, flash and slide unobscured.
  function danceAfterglow(ctx,w,h,shot) {
    const {afterglow,contact,sign,t}=shot;
    ctx.save();
    ctx.globalAlpha=afterglow;
    ctx.fillStyle='#0e0613';ctx.fillRect(0,0,w,h);
    ctx.translate(...contact);ctx.scale(sign,1);
    const age=t-224;
    const hot=Math.max(0,1-Math.abs(age-2)/20);
    if(age>=0 && age<10){
      ctx.save();ctx.rotate(-.397);
      const bloom=ctx.createLinearGradient(0,-h*.47,0,h*.47);
      ['#37011600','#e32910','#fff4b7','#ff4620','#48000b00'].forEach((c,i)=>bloom.addColorStop(i/4,c));
      ctx.globalAlpha=finisherLight(age).wash;
      ctx.fillStyle=bloom;ctx.fillRect(-2*w,-h,4*w,2*h);
      ctx.restore();
    }
    ctx.globalAlpha=afterglow*(.42+.56*hot);
    flare(ctx,-w*.08,h*.16,w*.65,['#ff6741','#a01029aa','#2c041800']);
    for(let i=0;i<80;i++){
      const u=(age-i%9*.47)/(29+i%16);
      if(u<=0 || u>=1)continue;
      const angle=2.4*i,travel=1-(1-u)**3;
      const x=(Math.cos(angle)*.51-.22)*w*travel;
      const y=h*(Math.sin(angle)*(.16+i%6*.067)*travel+.31*u*u-.17*u);
      const r=h*(.006+.003*(i%6));
      ctx.save();ctx.translate(x,y);ctx.rotate(angle+u*6);
      ctx.globalAlpha=afterglow*Math.min(1,u*12)*(1-u*u);
      ctx.fillStyle=['#ff363a','#ff1845','#bc002a','#ff7357'][i%4];
      ctx.beginPath();ctx.moveTo(-r,0);ctx.quadraticCurveTo(0,-r,r,-.29*r);
      ctx.lineTo(.66*r,0);ctx.lineTo(r,.38*r);ctx.quadraticCurveTo(0,r,-r,0);ctx.fill();
      ctx.restore();
    }
    ctx.restore();
  }

  const presentations = new Map([
    ['petal_burst_flow',{art:'ruby_burst',title:'花瓣突进',shot:burstShot,beats:burstBeats,landing:207}],
    ['petal_dance_red',{art:'ruby_dance',title:'花瓣之舞',shot:danceShot,front:danceForeground}],
    ['red_reaper',{art:'ruby_reaper',title:'红色死神',shot:reaperShot,front:reaperFront,backdrop:reaperBackdrop}],
  ]);

  function skillBackdrop(ctx,w,h,shot) {
    const {portrait,stage,sign,t,punch}=shot;
    ctx.save();
    ctx.globalAlpha=stage;
    if (sign<0) {ctx.translate(w,0);ctx.scale(-1,1);}
    const glow=ctx.createRadialGradient(.29*w,h*.48,0,.29*w,h*.48,w*.85);
    glow.addColorStop(0,'rgb('+Math.round(149+91*portrait)+', '+Math.round(17+36*portrait)+', '+Math.round(40+36*portrait)+')');
    glow.addColorStop(.52,'#510a21');glow.addColorStop(1,'#100b1a');
    ctx.fillStyle=glow;ctx.fillRect(0,0,w,h);
    if (shot.pattern === 'dance') {
      // Shards trail the portrait as the camera returns to the spin.
      const pulse=.5+.5*Math.cos((t-42)*Math.PI/18);
      flare(ctx,w*.26,h*.04,w*.66,['#ff443bab','#ef153742','#53001400']);
      ctx.globalAlpha=stage*(.2+.18*pulse);
      flare(ctx,w*.88,h*.68,w*.48,['#ea123aa0','#08062100']);

      ctx.restore();return;
    }
    const speed=clamp((t-69)/18,0,1)*(1-clamp((t-172)/27,0,1));
    for(let i=0;i<44;i++){
      const x=w*((i*.618+t*.006+Math.max(t-70,0)*.036)%1);
      const y=h*((i*.3271+.17)%1);
      ctx.fillStyle=i%3?'#ff3853':'#fff0da';
      ctx.globalAlpha=stage*(.05+.36*speed)*(1-i%5/6);
      ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(x-w*(.23+.46*speed),y+h*.08*portrait);
      ctx.lineTo(x-w*.1,y+h*(.004+.015*(i%3)));ctx.fill();
    }
    ctx.globalAlpha=stage;
    const floor=ctx.createLinearGradient(0,h*.56,0,h);
    floor.addColorStop(0,'#120c1b00');floor.addColorStop(1,'#120a17ee');
    ctx.fillStyle=floor;ctx.fillRect(0,h*.56,w,h*.44);
    ctx.globalAlpha=stage*(.14+.75*punch);
    ctx.fillStyle='#ff6456';ctx.fillRect(0,h*.59,w,h*.013);
    ctx.restore();
  }

  // The cut-in is a separate illustration. All combat frames still come from Godot.
  // Rings share every vertex until the crack front reaches their radius.
  function fracturePane() {
    const count=21, pieces=[];
    const noise=i=>Math.sin(i*43.71+8)*.5+.5;
    let inner=Array(count).fill([0,0]);
    for(const [k,r] of [.065,.17,.32,.54,.84,1.32,2.1].entries()){
      const outer=inner.map((_,i)=>{
        const a=(i+.54*noise(i)+.26*noise(k*91+i))*2*Math.PI/count;
        const d=r*(.83+.29*noise(i*7+k*31));
        return [d*Math.cos(a),d*Math.sin(a)];
      });
      for(let i=0;i<count;i++){
        const j=(i+1)%count;
        const [a,b,c,d]=[inner[i],outer[i],outer[j],inner[j]];
        if(!k) pieces.push([a,b,c]);
        else if((i+k)%3===0) pieces.push([a,b,c],[a,c,d]);
        else pieces.push([a,b,c,d]);
      }
      inner=outer;
    }
    return pieces.map((vertices,i)=>{
      const mean=n=>vertices.reduce((s,p)=>s+p[n],0)/vertices.length;
      const x=mean(0),y=mean(1);
      return {vertices,x,y,r:Math.hypot(x,y),spin:noise(i*17)*2-1};
    });
  }
  const danceGlass=fracturePane();

  // The same scene surface is visible before the break and sampled by each
  // shard. The WebGL actor pass stays live above it, never duplicated in glass.
  function danceScene(target,w,h,background) {
    const tile=12*(w/Math.max(1,target.clientWidth));
    const key=[w,h,background,tile].join('/');
    if(target.danceSurface?.key===key)return target.danceSurface.canvas;
    const canvas=document.createElement('canvas');
    canvas.width=w;canvas.height=h;
    const ctx=canvas.getContext('2d');
    ctx.fillStyle=({dark:'#202728',light:'#d8ddd9',field:'#769465'})[background] || '#a7b0a9';
    ctx.fillRect(0,0,w,h);
    if(background==='checker'){
      ctx.fillStyle='#8f9b9229';
      for(let row=0;row*tile<h;row++)
        for(let col=row%2;col*tile<w;col+=2)ctx.fillRect(col*tile,row*tile,tile,tile);
    }
    target.danceSurface={key,canvas};
    return canvas;
  }

  function drawDanceGlass(ctx,w,h,t,opacity,scene) {
    if(!opacity || t>=39 || !scene) return;
    ctx.save();
    ctx.translate(.725*w,.46*h);
    ctx.scale(h,h);
    const aspect=w/h;
    for(const {vertices,x,y,r,spin} of danceGlass){
      const age=Math.max(0,t-3-r*6);
      const flight=Math.max(0,age-2)*(.013+.016*Math.abs(spin));
      const dx=x*(1+flight)+x/r*flight*.24;
      const dy=y*(1+flight)+y/r*flight*.24+flight*flight*.4;
      if(Math.abs(dy)>1.2 || Math.abs(dx)>w/h+1) continue;
      ctx.save();
      ctx.translate(dx,dy);
      ctx.rotate(spin*flight*3);
      const tilt=Math.cos(flight*(2+3*Math.abs(spin)));
      ctx.scale(tilt,1);
      ctx.translate(-x,-y);
      ctx.beginPath();
      vertices.forEach(([px,py],i)=>i?ctx.lineTo(px,py):ctx.moveTo(px,py));
      ctx.closePath();
      ctx.globalAlpha=opacity;
      ctx.save();ctx.clip();
      ctx.drawImage(scene,-.725*aspect,-.46,aspect,1);
      ctx.restore();
      if(age>0){
        ctx.globalAlpha=opacity*Math.min(1,age)*(.04+.26*Math.abs(spin));
        ctx.fillStyle=tilt<0?'#81142e':spin>0?'#d8e9ff':'#1c2449';ctx.fill();
        ctx.globalAlpha=opacity;
        ctx.strokeStyle=age<2?'#f2faff':'#130e23';
        ctx.lineWidth=.005;ctx.stroke();
        ctx.beginPath();ctx.moveTo(...vertices[0]);ctx.lineTo(...vertices[1]);
        ctx.strokeStyle='#f0faff';ctx.lineWidth=.0025;ctx.stroke();
      }
      ctx.restore();
    }
    ctx.restore();
  }

  // Try Fighters, 00:26. The eye line lies above the small figure's
  // scythe. Crop the artwork at the belt, allowing the arm to leave frame.
  // Full-frame offsets of eyes, hood and belt relative to 26.667 s.
  // The plate travels right-to-left while the fighters stay grounded.
  const dancePan=[[0,68],[3,37],[6,17],[8,9],[13,6],[18,3],[24,0],[26,0],[32,-5],[36,-12],[40,-21],[43,-30],[46,-40]];
  const burstPan=[[5,68],[13,36],[16,9],[24,6],[34,0],[47,-6],[53,-7],[58,-16],[62,-25],[72,-44]];
  function sampleTrack(keys,t){
    const i=keys.findIndex(k=>k[0]>=t);
    if(i<0)return keys.at(-1)[1];
    if(!i)return keys[0][1];
    const [a,x]=keys[i-1], [b,y]=keys[i];
    return x+(y-x)*(t-a)/(b-a);
  }
  function dancePortraitRect(w,h,ratio,cut=24) {
    const unit=Math.min(h/736,w/1190);
    const height=1312*unit, width=height*ratio;
    const eye=w*.5-.245*Math.min(w,h*1.88);
    const x=eye+Math.min(w,h*1.78)*sampleTrack(dancePan,cut)/980-width*513/1199;
    const y=h*.29-392*unit;
    return {x,y,width,height,angle:-.26,left:.965*h,right:.615*h};
  }

  function danceCutIn(ctx,w,h,shot,image) {
    const {cut:t,portrait}=shot;
    const {x,y,width,height,left,right,angle}=dancePortraitRect(w,h,image.naturalWidth/image.naturalHeight,t);
    ctx.globalAlpha=portrait;
    const dark=ctx.createLinearGradient(0,0,w,h);
    dark.addColorStop(0,'#661327');dark.addColorStop(.57,'#210916');dark.addColorStop(1,'#060917');
    ctx.fillStyle=dark;ctx.fillRect(0,0,w,h);
    // The flare and the broken tiles sit behind the cape, never over the face.
    ctx.save();ctx.translate(w*.13,h*.55);
    for(let i=1;i<=5;i++){
      ctx.strokeStyle=i%2?'#f3474f9e':'#d13e505c';
      ctx.lineWidth=h*(i%2 ? .004 : .018);
      ctx.beginPath();ctx.arc(0,0,h*(.075+i*.053),0,Math.PI*2);ctx.stroke();
    }
    for(let i=0;i<24;i++){
      ctx.rotate(Math.PI/12);ctx.fillStyle='#ff655854';
      ctx.fillRect(h*.18,-h*.003,h*(i%3 ? .06 : .16),h*.006);
    }
    ctx.restore();
    // The breaking scene clears as the face is revealed. Keep the moving
    // shards behind the actors without carrying full scene brightness.
    drawDanceGlass(ctx,w,h,t,clamp((39-t)/18,0,1)*(1-.73*clamp((t-4)/10,0,1)),shot.scene);
    // Reveal just the upper part at playback. Clip before fading the layer
    // so the rest of the figure never ghosts through the diagonal band.
    ctx.save();
    ctx.beginPath();ctx.moveTo(0,0);ctx.lineTo(w,0);ctx.lineTo(w,right);
    ctx.lineTo(0,left);ctx.closePath();ctx.clip();
    ctx.imageSmoothingEnabled=true;
    ctx.imageSmoothingQuality='high';
    ctx.save();
    const px=x+width*513/1199,py=y+height*392/1312;
    ctx.translate(px,py);
    ctx.rotate(angle);
    ctx.drawImage(image,x-px,y-py,width,height);
    ctx.restore();
    const base=ctx.createLinearGradient(0,h*.41,0,h*.87);
    base.addColorStop(0,'#24021400');
    base.addColorStop(.48,'#51051f65');
    base.addColorStop(1,'#22071ac9');
    ctx.fillStyle=base;ctx.fillRect(0,h*.41,w,h*.59);
    ctx.restore();
    ctx.fillStyle='#100510';ctx.beginPath();ctx.moveTo(0,h);ctx.lineTo(0,left);
    ctx.lineTo(w,right);ctx.lineTo(w,h);ctx.fill();
    // Low contrast where the diagonal passes behind the two silhouettes.
    const trim=ctx.createLinearGradient(0,0,w,0);
    for(const [at,color] of [[0,'#ff3a50'],[.31,'#79102355'],[.5,'#e2233b99'],[.70,'#79102355'],[1,'#ff3a50']])
      trim.addColorStop(at,color);
    ctx.strokeStyle=trim;ctx.lineWidth=Math.max(1,h*.004);
    ctx.beginPath();ctx.moveTo(0,left);ctx.lineTo(w,right);ctx.stroke();
  }

  let reaperPlate;
  function drawReaperPlate(ctx,w,h,shot,image) {
    const {x,y,width,height,eyeX,eyeY}=reaperPortraitRect(w,h,image.naturalWidth/image.naturalHeight,shot.t);
    const {pulse,drift}=shot.intro;
    const sheet=reaperPlate??=document.createElement('canvas');
    if(sheet.width!==w||sheet.height!==h){sheet.width=w;sheet.height=h;}
    const ink=sheet.getContext('2d');
    ink.clearRect(0,0,w,h);
    ink.save();
    ink.imageSmoothingQuality='high';
    ink.drawImage(image,x,y,width,height);
    ink.globalCompositeOperation='source-atop';
    const shade=ink.createLinearGradient(0,eyeY-h*.16,0,h);
    shade.addColorStop(0,'#2c00132e');shade.addColorStop(.26,'#24091e05');
    shade.addColorStop(.66,'#16082255');shade.addColorStop(1,'#0c031bcf');
    ink.fillStyle=shade;ink.fillRect(0,0,w,h);
    // A warm side light crosses the hair once at the charge peak.
    const lightX=eyeX+h*(.17+.48*drift);
    const light=ink.createRadialGradient(lightX,0,0,lightX,0,h*.64);
    light.addColorStop(0,'#ffb688');light.addColorStop(.38,'#ff3a47');
    light.addColorStop(1,'#ff195000');
    ink.globalAlpha=.32+.44*pulse;
    ink.fillStyle=light;ink.fillRect(0,0,w,h);
    ink.globalAlpha=1;
    ink.globalCompositeOperation='destination-in';
    const fade=ink.createLinearGradient(eyeX,eyeY,eyeX+height*.29,eyeY+height*.245);
    fade.addColorStop(0,'#000');fade.addColorStop(.41,'#000');
    fade.addColorStop(.72,'#0004');fade.addColorStop(1,'#0000');
    ink.fillStyle=fade;ink.fillRect(0,0,w,h);
    ink.restore();
    ctx.globalAlpha=shot.portrait;
    ctx.shadowColor='rgba(255,47,54,'+(.52+.4*pulse)+')';
    ctx.shadowOffsetX=h*.006;ctx.shadowBlur=h*(.014+.027*pulse);
    ctx.drawImage(sheet,0,0);
  }

  function drawRubyPortrait(ctx,w,h,shot,rubyPortrait) {
    const {portrait,sign}=shot;
    const height=Math.min(h*1.09,w*.592);
    const width=height*rubyPortrait.naturalWidth/rubyPortrait.naturalHeight;
    ctx.save();
    if(sign<0){ctx.translate(w,0);ctx.scale(-1,1);}
    if(shot.pattern==='dance'){
      danceCutIn(ctx,w,h,shot,rubyPortrait);
      ctx.restore();return;
    }
    if(shot.pattern==='reaper'){
      drawReaperPlate(ctx,w,h,shot,rubyPortrait);
      ctx.restore();return;
    }
    ctx.globalAlpha=1;
    const x=w*.34-width*.705+Math.min(w,h*1.78)*sampleTrack(burstPan,shot.t)/980;
    ctx.drawImage(rubyPortrait,x,h-height*.904,width,height);
    ctx.restore();
  }

  function skillForeground(ctx,w,h,{title,beats,landing},shot) {
    const {portrait,sign,t,punch,stage}=shot;
    ctx.save();
    if (punch) {
      ctx.globalAlpha=(shot.pattern==='dance' ? .09 : .24)*punch;ctx.fillStyle='#fff4ed';ctx.fillRect(0,0,w,h);
    }
    const petalCount=shot.pattern==='reaper'||shot.night>.1 ? 0 : 23;
    for(let i=0;i<petalCount;i++){
      const x=w*((i*.618+t*.009)%1);
      const y=h*(.5+.48*Math.sin(i*7+t*.044));
      ctx.save();ctx.translate(sign>0?x:w-x,y);ctx.rotate(i+t*.08);
      ctx.globalAlpha=stage*(.3+.6*portrait);
      ctx.fillStyle=i%3?'#ef153b':'#ff818c';
      const r=h*(.01+.005*(i%4));
      ctx.beginPath();ctx.moveTo(-r,0);ctx.quadraticCurveTo(0,-r,r,-.3*r);
      ctx.lineTo(.65*r,0);ctx.lineTo(r,.28*r);ctx.quadraticCurveTo(0,r,-r,0);ctx.fill();
      ctx.restore();
    }
    if (landing && t>=landing && t<landing+21) {
      const u=(t-landing)/21;
      ctx.save();
      ctx.translate(...shot.ground);
      ctx.scale(shot.camera[3],shot.camera[3]);
      ctx.globalAlpha=stage*(1-u)**2;
      ctx.strokeStyle='#ffbc9d';ctx.lineWidth=2;
      ctx.beginPath();ctx.ellipse(0,0,12+38*u,3+7*u,0,0,Math.PI*2);ctx.stroke();
      ctx.fillStyle='#ff415a';
      for(let i=0;i<12;i++){
        const x=(i%2?-1:1)*(9+u*(21+i*3));
        const y=-(9+i%5*6)*4*u*(1-u);
        ctx.beginPath();ctx.ellipse(x,y,4,1.6,i+u*5,0,Math.PI*2);ctx.fill();
      }
      ctx.restore();
    }
    if (beats && t>=beats[0] && t<196) {
      const hits=beats.filter(beat=>beat<=t).length;
      ctx.save();
      ctx.globalAlpha=clamp((196-t)/14,0,1);
      ctx.translate(sign>0?w*.85:w*.15,h*.22);
      const size=Math.min(w/440,h/220)*(1+.25*punch);
      ctx.scale(size,size);
      ctx.textAlign='center';ctx.textBaseline='middle';
      ctx.font='italic 900 35px sans-serif';
      ctx.lineWidth=4;ctx.strokeStyle='#aa0e2b';ctx.strokeText(String(hits),-10,0);
      ctx.fillStyle='#fff2cc';ctx.fillText(String(hits),-10,0);
      ctx.font='bold 12px "Microsoft YaHei",sans-serif';ctx.fillText('连击',16,4);
      ctx.restore();
    }
    if(portrait>0 && shot.pattern==='reaper'){
      const {enter,exit,pulse}=shot.intro;
      ctx.globalAlpha=portrait;
      ctx.translate(w*.5+sign*Math.min(w,h*1.86)*(.244+.075*(1-enter)+.04*exit),h*.20);
      ctx.textAlign='center';ctx.textBaseline='middle';
      const size=Math.min(w*.065,h*.104);
      ctx.font='bold '+size+'px STKaiti,KaiTi,"Microsoft YaHei",sans-serif';
      ctx.shadowColor='#fa153a';ctx.shadowBlur=size*(.16+.18*pulse);
      const tint=ctx.createLinearGradient(0,-size*.45,0,size*.56);
      tint.addColorStop(0,'#ffffff');tint.addColorStop(.58,'#fff7e2');tint.addColorStop(1,'#ff8b83');
      ctx.fillStyle=tint;
      ctx.fillText(title,0,0);
    } else if (portrait>0 && !shot.pattern) {
      const edge=ctx.createLinearGradient(sign>0?w:0,0,w*(.5+sign*.07),0);
      edge.addColorStop(0,'#130919');edge.addColorStop(1,'#13091900');
      ctx.globalAlpha=portrait;
      ctx.fillStyle=edge;ctx.fillRect(0,0,w,h);
      const alpha=clamp((portrait-.45)/.55,0,1);
      ctx.globalAlpha=alpha;
      ctx.translate(w*(.5+sign*(.228+.09*(1-alpha))),h*.51);
      const u=Math.min(h,w/1.96);
      ctx.scale(u/200,u/200);ctx.transform(1,-.07,0,1,0,0);
      ctx.save();ctx.scale(200,200);
      ctx.fillStyle='#100b17ec';ctx.beginPath();ctx.moveTo(-.45,-.186);ctx.lineTo(.45,-.186);
      ctx.lineTo(.39,.15);ctx.lineTo(-.52,.15);ctx.fill();
      ctx.fillStyle='#ff2847';ctx.fillRect(-.46,.14,.9,.018);
      ctx.restore();ctx.textAlign='center';ctx.textBaseline='middle';
      ctx.fillStyle='#ffa6a9';ctx.font='bold 13px "Microsoft YaHei", sans-serif';ctx.fillText('露 比',0,-21);
      ctx.fillStyle='#fff6e7';ctx.font='900 33px "Microsoft YaHei", sans-serif';ctx.fillText(title,0,5,156);
    }
    ctx.restore();
  }

  // Slow-motion replay. Phase estimates between observed contact poses.
  const danceMarks=[[0,25],[14,25.733],[17,25.834],[22,26],[38,26.567],[40,26.667],[57,27.267],[60,27.334],[76,27.8],[94,29.47],
    [106,30.37],[109,30.50],[110,30.57],[111,30.63],[115,30.83],[118,30.88],[126,31.4],[128,31.55],[144,32.5],[159,33.4]];
  function danceReferenceAt(index,cut){
    const tick=clamp(index+(index>danceHold ? danceInsert : cut),0,159);
    const phase=index<14?'起手':index===14?'特写':index<42?'横切':index<60?'回旋':index<80?'换握':'终结';
    return {seconds:sampleTrack(danceMarks,tick),phase};
  }

  // Anchor the edited demonstration to the MOD exposure sheet. Its last
  // standing pose has no matching shot in the Astral Finish title card.
  const reaperMarks=[[0,39.35,'蓄力'],[20,39.693,'红环展开'],[30,39.826,'场景暗转'],[45,40.10,'蓄力'],
    [57,40.459,'跃起'],[66,40.559,'翻转'],[75,40.659,'俯冲'],[89,40.759,'飞踢前'],
    [94,40.793,'飞踢接触'],[98,40.859,'命中'],[104,41.026,'回收'],[110,41.20,'竖杆'],[124,41.466,'压镰'],[141,41.70,'斜闪'],[160,42,'转白'],
    [172,42.20,'斜闪'],[202,42.60,'月下连发'],[234,45.32,'近景蓄力'],[235,45.345,'翻身'],
    [262,45.96,'翻身'],[285,46.479413,'终结斩'],[319,47.03,'斩痕退场'],[358,47.93,'花瓣转场'],
    [392,49.12,'转场结束']];
  // Map 32 source samples to 2.72s of film, including the cut to a closer view.
  // The pose is sampled from the source, never synthesized by the player.
  function reaperTime(seconds,inverse=false){
    const span=inverse?163:32, dest=inverse?32:163;
    const offset=clamp(seconds*60-202,0,span);
    return seconds+offset*(dest/span-1)/60;
  }
  function reaperReferenceAt(tick){
    const i=reaperMarks.findLastIndex(m=>tick>=m[0]);
    const [a,x,phase]=reaperMarks[Math.max(0,i)];
    if(tick>=392)return {phase:tick>392?'收势仅见 MOD':'转场结束',seconds:x,rate:0};
    const [b,y]=reaperMarks[i+1];
    return {phase,seconds:x+(tick-a)*(y-x)/(b-a),rate:60*(y-x)/(b-a)};
  }

  const moonPath='/data/dance/reaper/moon_30/';
  // The three BBTAG demonstrations have different playback rates. Bind
  // our authored events to the film rather than stretching all clips alike.
  const filmTracks = {
    petal_burst: [[0,0],[64,1.4],[73,1.6],[90,1.98],[117,2.4],[168,2.86],[248,4.33],[292,5.56]],
    petal_burst_flow: [[0,.34],[5,.58],[13,.667],[16,.7],[34,1],[53,1.234],[62,1.301],[72,1.4],
      [96,1.99],[122,2.72],[129,2.79],[136,2.86],[143,2.93],[150,3.02],[157,3.13],[165,3.24],[207,4],[248,4.85],[292,5.56]],
    petal_dance: [[0,25],[12,25.733],[70,27.4],[72,27.58],[119,28.8],[139,29.5],[174,30.37],[222,31.55],[253,32.5],[281,33.4]]
  };
  function filmTime(id,index,cut) {
    if(id==='petal_dance_red')return danceReferenceAt(index,cut).seconds;
    if(id==='red_reaper')return reaperReferenceAt(index).seconds;
    return sampleTrack(filmTracks[id],index);
  }
  const filmSets = {
    petal_dance_red:['dance'],petal_dance:['dance'],
    petal_burst:['burst'],petal_burst_flow:['burst'],red_reaper:['start','moon','end']
  };
  function filmFrameAt(frames,seconds) {
    // Hold the exposed frame until its successor, including repeated poses.
    let lo=0,hi=frames.length;
    while(lo<hi) {
      const mid=(lo+hi)>>1;
      if(frames[mid].time<=seconds+1e-6)lo=mid+1;
      else hi=mid;
    }
    return lo-1;
  }
  async function readFilmSet(key,signal) {
    const root=key==='moon'?moonPath:'/data/dance/film/'+key+'/';
    const times=await json(root+'index.json',signal);
    if(!Array.isArray(times)||!times.length||!times.every((t,i)=>Number.isFinite(t)&&(!i||t>times[i-1])))
      throw new Error('截图时码无效');
    return times.map((time,i)=>({time,url:root+String(i).padStart(3,'0')+'.jpg'}));
  }
  class FilmReference {
    constructor(parent,id) {
      this.id=id;
      this.abort=new AbortController();
      this.cache=new Map();
      const bar=element('div','dance-video-bar');
      this.label=element('strong','','原片截图');
      this.link=element('a','','原片 ↗');
      this.link.target='_blank';this.link.rel='noopener';
      bar.append(this.label,this.link);
      this.stage=element('a','dance-reference');
      this.stage.target='_blank';this.stage.rel='noopener';
      this.stage.title='打开当前全幅截图';
      this.note=element('span','','正在读取截图…');
      this.stage.append(this.note);
      parent.append(bar,this.stage);
      this.load();
    }
    async load() {
      const groups=await Promise.allSettled(filmSets[this.id].map(key=>readFilmSet(key,this.abort.signal)));
      if(this.abort.signal.aborted)return;
      // The existing moon sequence covers the two splices continuously.
      const sets=groups.map(group=>group.status==='fulfilled'?group.value:[]);
      if(this.id==='red_reaper' && sets[1].length){
        const moon=sets[1];
        sets[0]=sets[0].filter(f=>f.time<moon[0].time);
        sets[2]=sets[2].filter(f=>f.time>moon.at(-1).time);
      }
      this.frames=sets.flat();
      if(this.seconds!==undefined)this.paint();
    }
    sync(index,cut) {
      this.seconds=filmTime(this.id,index,cut);
      this.ended=this.id==='red_reaper'&&index>392;
      if(this.frames)this.paint();
    }
    preload(i) {
      if(this.cache.has(i))return this.cache.get(i);
      const image=new Image();
      image.decoding='sync';
      image.fetchPriority=i===this.last?'high':'low';
      image.onload=image.onerror=()=>{if(this.pending===image)this.show(image);};
      image.src=this.frames[i].url;
      this.cache.set(i,image);
      return image;
    }
    paint() {
      const i=filmFrameAt(this.frames,this.seconds);
      if(this.last===i && this.wasEnded===this.ended)return;
      const jumped=this.last!==undefined && Math.abs(i-this.last)>5;
      this.last=i;this.wasEnded=this.ended;
      this.link.href='https://www.youtube.com/watch?v=tj5VxtV-3aM&t='+Math.floor(this.seconds)+'s&mute=1';
      if(i<0 || this.seconds-this.frames[i].time>.05) {
        this.pending=null;this.missing();return;
      }
      const image=this.pending=this.preload(i);
      if(image.complete)this.show(image);
      else if(jumped){
        this.stage.removeAttribute('href');
        this.label.textContent='原片截图';
        this.note.textContent='正在定位…';
        this.stage.replaceChildren(this.note);
      }
      // Keep a bounded window for scrubbing and skip-ahead during replay.
      for(const [j,old] of this.cache)if(j<i-5||j>i+12){
        if(!old.complete)old.removeAttribute('src');
        this.cache.delete(j);
      }
      for(let j=i+1;j<=i+12&&j<this.frames.length;j++)this.preload(j);
    }
    missing() {
      this.label.textContent='原片截图';
      this.stage.removeAttribute('href');
      this.note.textContent='当前时段缺少本地截图，可打开原片';
      this.stage.replaceChildren(this.note);
    }
    show(image) {
      if(!image.naturalWidth){this.missing();return;}
      this.label.textContent=(this.ended?'原片已结束 · 末帧':'原片截图')+' · '+this.frames[this.last].time.toFixed(3)+' 秒';
      image.alt=this.label.textContent;
      this.stage.href=image.src;
      this.stage.replaceChildren(image);
    }
    dispose() {
      this.abort.abort();this.pending=null;
      for(const image of this.cache.values())if(!image.complete)image.removeAttribute('src');
      this.cache.clear();
    }
  }

  const math = {reaperIntro,reaperPortraitRect,reaperWindup,filmFrameAt,filmTime,reaperSourceTick,reaperMoonBeat,reaperMoonPose,reaperLift,reaperLayers,reaperImpactAt,reaperTime,reaperReferenceAt,finisherLight,danceReferenceAt,danceClock,dancePresentationTime,spinPhase,ribbonFocus,ribbonMesh,ribbonSample,ribbonInk,singleCutClip,singleCutPose,fracturePane,dancePortraitRect,portraitFor:id=>presentations.get(id)?.art,reaperShot,danceShot,useBurstPortrait,burstWaveAt,burstLayers,burstShot,DIRECTION_DEBUG_POINTS, directionDebugFrame, clearDirectionDebugView, projectDirectionDebug, directionDebugPointGroups, normalizeDirectionAngle, dialAngleAt, dialKeyAngle, continuousDirectionFrame, continuousDirectionModel, evaluateDirectionCoefficients, applyDynamicDirectionMeshes, geometryForDraw, frameAt, referenceFrameAt, cameraFor, point, multiply, attackDirectionState, attackDirectionBounds, attackDirectionFrames, prepareAttackDirections, clipTextureIds, historicalGpuStatus, previewStatus, historicalEffectInfo, triangulate, layerOf, drawIsVisible, hiddenOutfitParts, originSummary, eventLabel, availableClips, clipTitle, selectClip, comparisonClips, combinedBounds, linkedCharacter, resolveMeshGeometries};
  globalThis.CharacterPreviewMath = math;
  if (typeof document === 'undefined') return;
  skyArt=new Image();skyArt.src='/art/reaper_sky.png';
  impactArt=new Image();impactArt.src='/art/reaper_impact.png';
  spinTexture=new Image();
  spinTexture.src='/data/ruby_spin.png?v=ed556eca';
  for (const entry of presentations.values()) {
    entry.image=new Image();
    entry.image.src='/art/'+entry.art+'.png';
  }

  function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = text;
    return node;
  }

  function localURL(url) {
    const resolved = new URL(url, location.href);
    if (resolved.origin !== location.origin) throw new Error('预览资源必须来自本机素材服务');
    return resolved.href;
  }

  async function json(url, signal, options = {}) {
    const response = await fetch(localURL(url), {signal, cache: 'no-store', ...options});
    if (!response.ok) {
      const error = new Error(`素材请求失败（${response.status}）：${url}`);
      error.status = response.status;
      throw error;
    }
    return response.json();
  }

  class ClipStore {
    constructor(manifest) {
      this.manifest = manifest;
      this.clips = new Map();
      this.images = new Map();
      this.abort = new AbortController();
    }
    getClip(info) {
      if (!this.clips.has(info.url)) {
        const promise = json(info.url, this.abort.signal).then(clip => {
          if (!Array.isArray(clip.frames) || !Array.isArray(clip.bounds) || clip.bounds.length !== 4 || !clip.bounds.every(Number.isFinite)) throw new Error(`动作数据不完整：${info.name || info.id}`);
          resolveMeshGeometries(clip);
          prepareAttackDirections(clip);
          const textureIds = clipTextureIds(clip);
          return Promise.all([...textureIds].map(id => this.getImage(id))).then(() => clip);
        }).catch(error => {this.clips.delete(info.url); throw error;});
        this.clips.set(info.url, promise);
      }
      return this.clips.get(info.url);
    }
    getImage(id) {
      if (!this.images.has(id)) {
        const texture = this.manifest.textures?.[id];
        if (!texture?.url) return Promise.reject(new Error(`缺少部件贴图：${id}`));
        const img = new Image();
        const promise = new Promise((resolve, reject) => {
          const cleanup = () => this.abort.signal.removeEventListener('abort', cancel);
          const cancel = () => {img.src = ''; cleanup(); reject(new DOMException('素材已更新', 'AbortError'));};
          img.onload = () => {cleanup(); resolve(img);};
          img.onerror = () => {cleanup(); reject(new Error(`贴图载入失败：${texture.url}`));};
          this.abort.signal.addEventListener('abort', cancel, {once: true});
          img.src = localURL(texture.url);
        }).catch(error => {this.images.delete(id); throw error;});
        this.images.set(id, {promise, image: img});
      }
      return this.images.get(id).promise;
    }
    image(id) {return this.images.get(id)?.image;}
    dispose() {this.abort.abort(); this.clips.clear(); this.images.clear();}
  }

  // 整页共用一个 WebGL 上下文；卡片只是图像显示面，避免动画墙耗尽浏览器上下文额度。
  class SnapshotRenderer {
    constructor() {
      this.canvas = document.createElement('canvas');
      this.gl = this.canvas.getContext('webgl', {alpha: true, premultipliedAlpha: true, antialias: true, preserveDrawingBuffer: true});
      if (!this.gl) throw new Error('此浏览器未启用 WebGL，无法忠实显示带透明顶点色的刀光网格。请启用浏览器硬件加速后重新打开。');
      this.textureCache = new Map();
      this.geometryCache = new WeakMap();
      this.lost = false;
      this.canvas.addEventListener('webglcontextlost', event => {event.preventDefault(); this.lost = true;});
      this.canvas.addEventListener('webglcontextrestored', () => {this.lost = false; this.textureCache.clear(); this.init();});
      this.init();
    }
    init() {
      const gl = this.gl;
      const shader = (type, source) => {
        const value = gl.createShader(type);
        gl.shaderSource(value, source); gl.compileShader(value);
        if (!gl.getShaderParameter(value, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(value));
        return value;
      };
      const vertex = shader(gl.VERTEX_SHADER, 'attribute vec2 a_position;attribute vec2 a_uv;attribute vec4 a_color;uniform vec2 u_resolution;varying vec2 v_uv;varying vec4 v_color;void main(){vec2 p=a_position/u_resolution*2.0-1.0;gl_Position=vec4(p.x,-p.y,0.0,1.0);v_uv=a_uv;v_color=a_color;}');
      const fragment = shader(gl.FRAGMENT_SHADER, 'precision mediump float;uniform sampler2D u_image;uniform vec4 u_color;varying vec2 v_uv;varying vec4 v_color;void main(){gl_FragColor=texture2D(u_image,v_uv)*v_color*u_color;}');
      this.program = gl.createProgram();
      gl.attachShader(this.program, vertex); gl.attachShader(this.program, fragment); gl.linkProgram(this.program);
      if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.program));
      gl.deleteShader(vertex); gl.deleteShader(fragment);
      this.buffer = gl.createBuffer();
      this.locations = {position: gl.getAttribLocation(this.program, 'a_position'), uv: gl.getAttribLocation(this.program, 'a_uv'), vertexColor: gl.getAttribLocation(this.program, 'a_color'), resolution: gl.getUniformLocation(this.program, 'u_resolution'), color: gl.getUniformLocation(this.program, 'u_color'), image: gl.getUniformLocation(this.program, 'u_image')};
      this.whiteTexture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, this.whiteTexture);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    }
    texture(image) {
      if (this.textureCache.has(image)) return this.textureCache.get(image);
      const gl = this.gl;
      const texture = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      this.textureCache.set(image, texture);
      return texture;
    }
    geometry(draw, image) {
      return geometryForDraw(draw, image, this.geometryCache);
    }
    render(target, clip, frameIndex, store, settings, outfit, cameraBounds = clip.bounds, facing = 1, frames = clip.frames, frameOverride = null, cinema = true, cut = 0, effectTick = frameIndex) {
      if (this.lost) throw new Error('图形上下文已中断，正在等待浏览器恢复');
      const width = target.width, height = target.height;
      const gl = this.gl;
      if (this.canvas.width !== width || this.canvas.height !== height) {this.canvas.width = width; this.canvas.height = height;}
      gl.viewport(0, 0, width, height);
      gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT);
      gl.useProgram(this.program);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.buffer);
      gl.enable(gl.BLEND);
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
      gl.activeTexture(gl.TEXTURE0); gl.uniform1i(this.locations.image, 0);
      gl.uniform2f(this.locations.resolution, width, height);
      for (const [name, size, offset] of [['position', 2, 0], ['uv', 2, 8], ['vertexColor', 4, 16]]) {
        const location = this.locations[name];
        gl.enableVertexAttribArray(location); gl.vertexAttribPointer(location, size, gl.FLOAT, false, 32, offset);
      }
      let camera = multiply(cameraFor(cameraBounds, width, height, settings.zoom, settings.mirror), [facing, 0, 0, 1, 0, 0]);
      const frame = frameOverride || frames[frameIndex];
      if (!frame) throw new Error('没有可播放的采样帧');
      const presentation = presentations.get(clip.id);
      const illustrated = presentation?.image.naturalWidth > 0 &&
        useBurstPortrait(settings, outfit);
      const reaper=clip.id==='red_reaper';
      const shot = presentation && settings.effect && !settings.directionDebug && (reaper || (cinema && settings.character))
        ? presentation.shot(clip.singleCut ? frame.pose : effectTick, frame, camera, width, height, illustrated, settings.zoom, cut, !cinema||!settings.character, reaper?frames[280]:null) : null;
      if (shot) camera = shot.camera;
      if(shot && clip.singleCut){
        shot.spin=spinPhase(frameIndex,frame);
        shot.legacySpin=clip.spinMode==='old';
        if(shot.spin && !shot.legacySpin){
          this.spinRibbon ??= new SpinRibbon();
          shot.ribbon=this.spinRibbon.prepare(clip,frameIndex,shot.spin);
        }
      }
      const lift=reaper ? (shot?.lift ?? reaperLift(frameIndex)) : 0;
      const staged=shot?.intro ? reaperWindup(frame.draws,frameIndex) : frame.draws;
      const layers=reaper?reaperLayers(staged,frameIndex):frame.draws;
      for (const draw of layers || []) {
        if (!drawIsVisible(draw, settings, outfit)) continue;
        if(reaper){
          if(draw.node.includes('/PetalBurstVFX/Wind/'))continue;
          if(draw.node.endsWith('/Impact') && frameIndex>=94 && frameIndex<124)continue;
          if(shot?.t>=136 && shot.t<393 && draw.node.endsWith('/Shadow'))continue;
        }
        const image = draw.texture ? store.image(draw.texture) : null;
        if (draw.texture && !image?.complete) throw new Error(`部件贴图尚未就绪：${draw.texture}`);
        const geometry = this.geometry(draw, image);
        const actorView=shot?.opponentView && !draw.node.startsWith('Hero/') ? shot.opponentView : camera;
        const matrix = multiply(actorView, draw.transform || IDENTITY);
        if(shot?.moon && draw.node.startsWith('Hero/')){
          matrix[4]+=shot.moon.shift[0];
          matrix[5]+=shot.moon.shift[1];
        }
        if(lift && !draw.node.startsWith('Hero/') && !draw.node.endsWith('/Shadow'))matrix[5]-=lift*camera[3];
        const color = draw.color || WHITE;
        if (color[3] <= 0) continue;
        const data = geometry.buffer;
        let offset = 0;
        for (const index of geometry.indices) {
          const x = geometry.vertices[index * 2], y = geometry.vertices[index * 2 + 1];
          data[offset++] = matrix[0] * x + matrix[2] * y + matrix[4];
          data[offset++] = matrix[1] * x + matrix[3] * y + matrix[5];
          data[offset++] = geometry.uvs[index * 2] || 0;
          data[offset++] = geometry.uvs[index * 2 + 1] || 0;
          for (let channel = 0; channel < 4; channel++) data[offset++] = geometry.colors?.[index * 4 + channel] ?? 1;
        }
        gl.bindTexture(gl.TEXTURE_2D, image ? this.texture(image) : this.whiteTexture);
        gl.uniform4fv(this.locations.color, color);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.DYNAMIC_DRAW);
        gl.drawArrays(gl.TRIANGLES, 0, geometry.indices.length);
      }
      const ctx = target.getContext('2d');
      ctx.clearRect(0, 0, width, height);
      const fx = clip.id==='petal_burst_flow' && settings.effect && !settings.directionDebug
        ? burstLayers(frameIndex,frames,camera) : null;
      if(shot?.pattern==='dance' && cut<39){
        shot.scene=danceScene(target,width,height,settings.background);
        ctx.drawImage(shot.scene,0,0);
      }
      if (shot?.stage) (presentation.backdrop || skillBackdrop)(ctx,width,height,shot);
      if (shot?.afterglow) danceAfterglow(ctx,width,height,shot);
      const danceInsertActive=shot?.pattern==='dance' && shot.portrait>0;
      if (danceInsertActive) skillForeground(ctx,width,height,presentation,shot);
      if (shot?.pattern && illustrated && shot.portrait>0) {
        drawRubyPortrait(ctx,width,height,shot,presentation.image);
      }
      if (fx) burstSurge(ctx,width,height,fx,!!shot);
      if(shot?.ribbon)drawRibbon(ctx,shot,false);
      if (danceInsertActive || (shot?.intro && shot.portrait>0)) {
        // The alpha of the live actors supplies the rim, including the blade.
        ctx.save();
        ctx.shadowColor='rgba(255,186,155,'+shot.portrait*.78+')';
        ctx.shadowBlur=Math.max(2,height*.012);
        ctx.drawImage(this.canvas,0,0);
        ctx.restore();
      } else ctx.drawImage(this.canvas, 0, 0);
      if (illustrated && !shot?.pattern && shot?.portrait > 0) {
        const edge=(1.24*shot.portrait-.12)*width;
        const x=v=>shot.sign>0?v:width-v;
        const top=x(edge+.10*width), bottom=x(edge-.10*width);
        ctx.save();
        ctx.beginPath();ctx.moveTo(x(0),0);ctx.lineTo(top,0);
        ctx.lineTo(bottom,height);ctx.lineTo(x(0),height);ctx.closePath();ctx.clip();
        ctx.fillStyle='#36091b';ctx.fillRect(0,0,width,height);
        skillBackdrop(ctx,width,height,{...shot,stage:1});
        drawRubyPortrait(ctx,width,height,shot,presentation.image);
        ctx.restore();
        ctx.save();
        ctx.beginPath();ctx.moveTo(top,0);ctx.lineTo(bottom,height);
        ctx.lineWidth=width*.024;ctx.strokeStyle='#e00b35';ctx.stroke();
        ctx.lineWidth=width*.004;ctx.strokeStyle='#ffcbbe';ctx.stroke();
        ctx.restore();
      }
      if (fx?.launch>0) {
        ctx.save();ctx.translate(...fx.origin);ctx.scale(fx.scale,Math.abs(fx.scale));
        drawBurstWave(ctx,fx.t,true);
        ctx.restore();
      }
      if (fx) burstStrike(ctx,fx);
      if (shot?.stage || (shot?.pattern==="dance" && shot.afterglow)) presentation.front?.(ctx,shot,frames);
      if (shot?.stage && !danceInsertActive) skillForeground(ctx,width,height,presentation,illustrated && !shot.pattern
        ? {...shot,portrait:clamp((shot.portrait-.74)/.26,0,1)} : shot);
    }
    clearAssets() {
      for (const texture of this.textureCache.values()) this.gl.deleteTexture(texture);
      this.textureCache.clear(); this.geometryCache = new WeakMap();
      if(this.spinRibbon){this.spinRibbon.sheet.clear();this.spinRibbon.owner=null;}
    }
    dispose() {
      this.clearAssets();
      this.spinRibbon?.gl.getExtension('WEBGL_lose_context')?.loseContext();
      this.spinRibbon=null;
      this.gl.deleteTexture(this.whiteTexture); this.gl.deleteBuffer(this.buffer); this.gl.deleteProgram(this.program);
    }
  }

  function paintDirectionDebug(canvas, debug, dpr) {
    const ctx = canvas.getContext('2d');
    ctx.setTransform(1,0,0,1,0,0); ctx.clearRect(0,0,canvas.width,canvas.height);
    if (!debug.available) return;
    const width = canvas.width/dpr, height = canvas.height/dpr;
    ctx.save(); ctx.scale(dpr,dpr); ctx.lineCap='round'; ctx.lineJoin='round';
    const positions=Object.fromEntries(DIRECTION_DEBUG_POINTS.map(({key})=>[key,debug.screenPoints[key].map(value=>value/dpr)]));
    const line=(from,to,color,strong=false)=>{
      if(Math.hypot(to[0]-from[0],to[1]-from[1])<.25)return;
      ctx.beginPath();ctx.moveTo(...from);ctx.lineTo(...to);ctx.strokeStyle=color;ctx.lineWidth=strong?2.5:1;ctx.globalAlpha=strong?.95:.55;ctx.setLineDash(strong?[4,2]:[2,3]);ctx.stroke();ctx.setLineDash([]);ctx.globalAlpha=1;
    };
    line(positions.parent,positions.pivot,'#59d7e0');
    line(positions.pivot,positions.nativeGrip,'#8d9fff');
    line(positions.nativeGrip,positions.grip,'#81e595');
    line(positions.pivot,positions.mountedPivot,'#ff78b1',true);
    const groups=directionDebugPointGroups(debug.screenPoints,dpr);
    ctx.font='10px "Microsoft YaHei UI",sans-serif';ctx.textBaseline='middle';
    for(const group of groups){
      for(let i=0;i<group.items.length;i++){
        const actual=positions[group.items[i].key];ctx.beginPath();ctx.arc(actual[0],actual[1],3+i*1.5,0,Math.PI*2);ctx.strokeStyle=group.items[i].color;ctx.lineWidth=1.5;ctx.stroke();
      }
    }
    // 固定两列，重合的点各保留一条同色引线，旋转时无需追着文字读。
    const labels=DIRECTION_DEBUG_POINTS.map((item,i)=>{
      const left=i<3, w=ctx.measureText(item.label).width;
      const x=left?8:width-w-8, y=41+(i%3)*18;
      line(positions[item.key],[left?x+w+3:x-3,y],item.color);
      return {item,x,y,w};
    });
    for(const {item,x,y,w} of labels){
      ctx.fillStyle='#111b17ed';ctx.fillRect(x-3,y-7,w+6,14);
      ctx.fillStyle=item.color;ctx.fillText(item.label,x,y);
    }
    if(debug.target){
      const from=debug.target.from.map(value=>value/dpr),to=debug.target.to.map(value=>value/dpr);
      line(from,to,'#ffffff',true);
      const angle=Math.atan2(to[1]-from[1],to[0]-from[0]);
      ctx.beginPath();ctx.moveTo(...to);ctx.lineTo(to[0]-6*Math.cos(angle-.5),to[1]-6*Math.sin(angle-.5));ctx.moveTo(...to);ctx.lineTo(to[0]-6*Math.cos(angle+.5),to[1]-6*Math.sin(angle+.5));ctx.strokeStyle='#ffffff';ctx.lineWidth=1.5;ctx.stroke();
      ctx.fillStyle='#ffffff';ctx.fillText('目标方向',clamp(to[0]+5,5,width-48),clamp(to[1]-8,30,height-35));
    }
    ctx.restore();
  }
  class PreviewCard {
    constructor(app, object, info, fixedClip = false) {
      this.app = app; this.object = object; this.info = info; this.fixedClip = fixedClip;
      this.clip = null; this.generation = 0; this.disposed = false; this.visible = false; this.loading = false; this.failed = false;
      this.lastFrame = -1; this.lastSettings = -1;
      this.directionFacing = 1;
      this.synchronizedReferences = [];
      this.node = element('article', 'preview-card');
      const heading = element('div', 'card-heading');
      heading.append(element('h3', '', fixedClip ? clipTitle(info) : object.name), element('span', `kind-tag ${object.kind}`, object.kind === 'combo' ? '技能组合' : object.kind === 'effect' ? '独立特效' : '角色'));
      this.cinemaLabel = element('label','check');
      const cinema = element('input');
      cinema.type = 'checkbox'; cinema.checked = true;
      cinema.addEventListener('input', () => {
        this.lastFrame = -1;
        app.settingsVersion++;
      });
      this.cinemaLabel.append(cinema,'演出特写');
      this.cinemaLabel.style.cssText='white-space:nowrap;font-size:12px';
      this.cinemaLabel.title = '关闭后使用固定镜头。隐藏角色、隐藏特效或开启锚点调试时自动恢复固定镜头。';
      heading.append(this.cinemaLabel);
      this.stage = element('div', 'preview-stage');
      this.stage.dataset.background = app.settings.background;
      this.canvas = element('canvas');
      this.canvas.setAttribute('aria-label', `${object.name} ${info.name || info.id} 动画预览`);
      this.message = element('div', 'stage-message', '正在载入动作…');
      this.readout = element('span', 'frame-readout');
      this.directionReadout = element('span', 'direction-readout'); this.directionReadout.hidden = true;
      this.directionArrow = element('span', 'direction-arrow', '➜'); this.directionArrow.hidden = true;
      this.directionArrow.setAttribute('aria-hidden', 'true');
      this.debugCanvas=element('canvas','direction-debug-canvas');this.debugCanvas.hidden=true;this.debugCanvas.setAttribute('aria-hidden','true');
      this.debugLegend=element('div','direction-debug-legend');this.debugLegend.hidden=true;this.debugLegend.setAttribute('aria-label','定向锚点图例');
      for(const info of DIRECTION_DEBUG_POINTS){const label=element('span','',info.label);label.style.color=info.color;label.title=info.label;this.debugLegend.append(label);}
      this.debugStatus=element('span','direction-debug-status');this.debugStatus.hidden=true;this.debugStatus.setAttribute('role','status');
      this.stage.append(this.canvas,this.debugCanvas,this.debugLegend,this.debugStatus,this.readout,this.directionReadout,this.directionArrow,this.message);
      const body = element('div', 'card-body');
      if (fixedClip) body.title = object.name;
      else {
        this.select = element('select'); this.select.setAttribute('aria-label', `${object.name}的动作`);
        for (const clip of app.clipsFor(object)) {
          const option = element('option', '', `${clip.name || clip.id}${clip.name && clip.name !== clip.id ? ` · ${clip.id}` : ''}`);
          option.value = clip.id; this.select.append(option);
        }
        this.select.value = info.id;
        this.select.addEventListener('change', () => {
          app.cardClips.set(`${object.kind}:${object.id}`, this.select.value);
          this.load(app.clipsFor(object).find(clip => clip.id === this.select.value));
        });
        body.append(this.select);
      }
      this.meta = element('div', 'clip-meta'); body.append(this.meta);
      const details = element('details', 'source-detail');
      details.append(element('summary', '', '动作来源与采样信息'));
      this.source = element('div', 'source-path'); details.append(this.source);
      this.debugInfo=element('div','direction-debug-binding');this.debugInfo.hidden=true;
      this.references = element('section', 'clip-references'); this.references.hidden = true;
      this.references.setAttribute('aria-label', '动作原帧参考');
      this.node.append(heading, this.stage, body, this.references, details);
      this.resize = new ResizeObserver(() => {this.lastFrame = -1;});
      this.resize.observe(this.stage);
      app.intersection.observe(this.node);
      app.cardByNode.set(this.node, this);
      this.load(info);
    }
    async load(info) {
      const token = ++this.generation;
      this.cinemaLabel.firstElementChild.checked = true;
      this.cinemaLabel.hidden = !presentations.has(info.id);
      this.stage.classList.toggle('cinematic', info.id === 'red_reaper');
      this.stage.classList.toggle('dance-stage', info.id === 'petal_dance_red');
      this.info = info; this.clip = null; this.lastFrame = -1; this.failed = false;
      clearDirectionDebugView(this);
      this.directionFacing = 1;
      this.message.hidden = false; this.message.className = 'stage-message'; this.message.textContent = '正在载入动作…';
      this.meta.replaceChildren(); this.source.replaceChildren(); this.renderReferences(info);
      const origin = info.origin || (this.object.kind === 'character' ? '源动作' : '游戏使用');
      const category = originSummary(origin, info.usage);
      this.meta.append(element('span', `origin-tag ${category.className}`, category.label), element('span', '', `${durationOf(info).toFixed(2)} 秒`), element('span', '', info.loop ? '原生循环' : '完整动作'));
      const path = element('div'); path.append(element('code', '', this.object.source || '来源未标注'));
      this.source.append(path, element('div', '', `来源说明：${origin}`), element('div', '', `原动作：${info.id} · ${fpsOf(info)} 次/秒采样 · ${info.frameCount ?? '—'} 帧`));
      if(this.spinPicker){
        this.cinemaLabel.parentNode.style.flexWrap='';
        this.spinPicker.remove();
      }
      this.spinPicker=null;
      const historical = historicalEffectInfo(this.object, this.app.manifest);
      if (historical) {
        this.meta.append(element('span', 'origin-tag unused', historical.label));
        this.source.append(element('div', '', historical.description),
          element('div', '', `历史样本来源时间：${historical.sourceGeneratedAt || '未记录'}`));
      }
      if (info.usage === 'source') this.source.append(element('div', '', '用途：仅素材库可预览，游戏尚未接入。'));
      if (info.usage === 'preview') this.source.append(element('div', '', '用途：分件试装，尚未接入战斗。'));
      if (info.description || this.object.description) this.source.append(element('div', '', info.description || this.object.description));
      this.source.append(this.debugInfo);
      if (!this.visible) {this.loading = false; return;}
      this.loading = true;
      try {
        const clip = await this.app.store.getClip(info);
        if (this.disposed || token !== this.generation) return;
        this.clip = info.id==='petal_dance_red' ? singleCutClip(clip) : clip;
        if(info.id==='red_reaper'){
          const names={空中连闪:'月光显现',接触:'飞踢接触',花瓣转场:'斩痕退场'};
          const events=clip.events.map(e=>({...e,name:names[e.name]||e.name}));
          for(const [tick,name] of [[20,'红环展开'],[89,'飞踢前'],[101,'飞踢回收'],[110,'落地竖杆'],[132,'镰刃钩挂'],[219,'月下连发'],[227,'近景连发'],[265,'倒悬'],[280,'出斩前'],[356,'花瓣转场']])
            events.push({time:tick/60,name});
          this.clip={...clip,events:events.sort((a,b)=>a.time-b.time)};
        }
        if(this.clip.singleCut){
          const picker=this.spinPicker=element('select','spin-mode');
          picker.setAttribute('aria-label','旋镰刀光');
          picker.style.cssText='font-size:11px;height:21px;padding:0 4px;margin:-2px 0;min-width:82px;flex-shrink:2';
          picker.title='仅影响演出特写中的旋镰。可暂停后切换同一帧。侧视只旋转特效机位。';
          for(const [value,name] of [['live','旋镰 · 实时 3D'],['sheet60','同材质 · 60 fps 序列'],['sheet','同材质 · 30 fps 序列'],['old','旧版 · 单图旋转'],['side','检查 · 3D 侧视']])
            picker.add(new Option(name,value));
          const requested=new URLSearchParams(location.search).get('spin');
          if([...picker.options].some(o=>o.value===requested))picker.value=requested;
          this.clip.spinMode=picker.value;
          picker.onchange=()=>{
            this.clip.spinMode=picker.value;
            const ribbon=this.app.renderer.spinRibbon;
            if(ribbon?.owner===this.clip.frames){
              // 离开序列时归还像素缓存。切入半帧率时只保留偶数帧。
              for(const [tick,frame] of ribbon.sheet){
                if(picker.value==='sheet60'||(picker.value==='sheet' && tick%2===0))continue;
                frame.width=frame.height=0;
                ribbon.sheet.delete(tick);
              }
            }
            this.lastFrame=-1;
          };
          this.cinemaLabel.before(picker);
          this.cinemaLabel.parentNode.style.flexWrap='nowrap';
        }
        if(this.clip.singleCut && this.fixedClip){
          this.source.append(element('div','','双旋单体斩 · 114 个姿态采样。旋镰取自当前镰刃方向，序列按需烘焙前后层，30 fps 每两次采样换一张。'));
        }
        this.message.hidden = true;
        this.app.settingsVersion++;
        this.app.updateTiming();
      } catch (error) {
        if (this.disposed || token !== this.generation || error.name === 'AbortError') return;
        this.failed = true; this.showError(error);
      } finally {if (token === this.generation) this.loading = false;}
    }
    renderReferences(info) {
      const references = (this.app.manifest.references || []).filter(reference => reference.objectId === this.object.id && reference.clipId === (info.id === 'petal_burst_flow' ? 'petal_burst' : info.id));
      this.synchronizedReferences = [];
      this.references.replaceChildren(); this.references.hidden = !references.length;
      this.videoReference?.dispose();
      this.videoReference=null;
      if(this.object.id==='ruby_rose' && Object.hasOwn(filmSets,info.id)){
        this.references.hidden=false;
        this.videoReference=new FilmReference(this.references,info.id);
        return;
      }
      const mod=this.references;
      for (const reference of references) {
        mod.append(element('h4', '', reference.title || '原MOD逐帧参考'));
        mod.lastElementChild.title = reference.description || '';
        if (reference.synchronized === true && reference.frames?.length) {
          const stage = element('figure', 'synchronized-reference');
          const image = element('img'); image.decoding = 'sync';
          const readout = element('figcaption', 'reference-readout');
          const link=element('a'); link.target='_blank'; link.rel='noopener';
          link.title='打开当前原帧'; link.append(image);
          stage.append(link, readout); mod.append(stage);
          this.synchronizedReferences.push({reference, image, link, readout, lastIndex: -1});
          continue;
        }
        if (!reference.frames?.length) continue;
        const frames = element('div', 'reference-picker');
        const picker = element('select');
        picker.setAttribute('aria-label',reference.title || '选择原图');
        const link = element('a'); link.target = '_blank'; link.rel = 'noopener';
        const image = element('img'); image.loading = 'lazy';
        for (const [index,frame] of reference.frames.entries()) {
          const option = element('option','',frame.label || ('原图 ' + (index+1)));
          option.value = localURL(frame.url);
          picker.append(option);
        }
        const show = () => {
          link.href = image.src = picker.value;
          image.alt = picker.selectedOptions[0].textContent;
        };
        picker.addEventListener('change',show); show();
        link.append(image); frames.append(picker,link);
        mod.append(frames);
      }
    }
    renderReferenceFrames(time) {
      for (const player of this.synchronizedReferences) {
        const index = referenceFrameAt(player.reference, time);
        if (index < 0) continue;
        const frame = player.reference.frames[index];
        const label = frame.label || frame.sprite || `原MOD ${frame.tick} tick`;
        if (index !== player.lastIndex) {
          player.link.href = player.image.src = localURL(frame.url);
          player.image.alt = `同步原参考：${label}`;
          player.lastIndex = index;
        }
        player.image.style.transform = this.app.settings.mirror ? 'scaleX(-1)' : '';
        player.readout.textContent = label;
      }
    }
    showError(error) {
      this.message.hidden = false; this.message.className = 'stage-message error';
      this.message.textContent = error.message || String(error);
    }
    render(time) {
      if (!this.visible || !this.clip || this.disposed) return;
      if(this.spinPicker)this.spinPicker.disabled=!this.cinemaLabel.firstElementChild.checked ||
        !this.app.settings.effect || !this.app.settings.character || this.app.settings.directionDebug;
      const intro=this.app.danceIntro && ['petal_dance','petal_dance_red'].includes(this.info.id);
      // Keep both right-hand panels on the same pass of the shorter clip.
      const half=this.app.duration/2;
      if(this.clip.singleCut && this.app.repeat && time>=half && time<this.app.duration &&
          half>=(intro ? dancePresentationTime(this.clip.duration) : this.clip.duration))
        time-=half;
      const film=this.app.reaperCinema && this.info.id==='red_reaper';
      if(film)time=reaperTime(time,true);
      const clock=intro ? danceClock(time) : {source:time,cut:0};
      time=clock.source;
      const sourceTick=film?reaperSourceTick(time):null;
      const poseTime=film?reaperMoonPose(sourceTick)/60:time;
      this.renderReferenceFrames(poseTime);
      const dpr = Math.min(devicePixelRatio || 1, 2);
      const width = Math.max(1, Math.round(this.stage.clientWidth * dpr));
      const height = Math.max(1, Math.round(this.stage.clientHeight * dpr));
      if (width <= 1 || height <= 1) return;
      const index = frameAt(this.clip, poseTime, this.app.repeat);
      const resized = this.canvas.width !== width || this.canvas.height !== height;
      this.videoReference?.sync(film?Math.min(521,time*60):index,clock.cut);
      // The pose can hold for several frames while the camera and petals
      // keep advancing at 60 Hz on the presentation timeline.
      const effectTick=film && sourceTick>=202 && sourceTick<285 ? sourceTick : index;
      if (effectTick === this.lastEffectTick && clock.cut === this.lastCut && index === this.lastFrame && this.lastSettings === this.app.settingsVersion && !resized) return;
      this.lastCut=clock.cut;this.lastEffectTick=effectTick;
      if (resized) {this.canvas.width = width; this.canvas.height = height;}
      try {
        const direction = attackDirectionState(this.clip, this.app.settings.attackDirection, this.directionFacing);
        this.directionFacing = direction.facing;
        this.directionReadout.hidden = !direction.active;
        this.directionReadout.textContent = direction.label;
        this.directionArrow.hidden = !direction.applicable;
        const angle = this.app.settings.mirror ? 180 - direction.angle : direction.angle;
        this.directionArrow.style.transform = `rotate(${angle}deg)`;
        const continuous = direction.continuous
          ? continuousDirectionFrame(this.clip, this.app.settings.attackDirection, index, direction.facing) : null;
        const cameraBounds=attackDirectionBounds(this.clip,this.app.boundsFor(this),direction.applicable);
        this.app.renderer.render(this.canvas, this.clip, index, this.app.store, this.app.settings,
          this.app.outfits.get(this.comparison?.primaryId || this.object.id), cameraBounds, direction.facing,
          attackDirectionFrames(this.clip, direction.continuous ? 'right' : this.app.settings.attackDirection), continuous?.frame, this.cinemaLabel.firstElementChild.checked, clock.cut, effectTick);
        if(this.app.settings.directionDebug)this.renderDirectionDebug(index,cameraBounds,width,height,dpr,direction.facing);
        else if(!this.debugCanvas.hidden||!this.debugStatus.hidden){this.debugCanvas.hidden=true;this.debugLegend.hidden=true;this.debugStatus.hidden=true;this.debugInfo.hidden=true;}
        this.message.hidden = true;
        const label=clock.cut>0 && clock.cut<danceInsert ? '定格 · ' : '';
        this.readout.textContent = `${label}${index + 1} / ${this.clip.frames.length} 帧`;
        this.lastFrame = index; this.lastSettings = this.app.settingsVersion;
      } catch (error) {this.showError(error); this.lastFrame = index; this.lastSettings = this.app.settingsVersion;}
    }
    renderDirectionDebug(index,bounds,width,height,dpr,facing) {
      this.debugCanvas.hidden=false;this.debugInfo.hidden=false;
      if(this.debugCanvas.width!==width||this.debugCanvas.height!==height){this.debugCanvas.width=width;this.debugCanvas.height=height;}
      let debug;
      try{
        debug=directionDebugFrame(this.clip,this.app.settings.attackDirection,index,facing);
        debug=projectDirectionDebug(debug,bounds,width,height,this.app.settings,dpr);
        paintDirectionDebug(this.debugCanvas,debug,dpr);
      }catch(error){
        debug={available:false,reason:`锚点数据不可用：${error.message}`};
        const context=this.debugCanvas.getContext('2d');if(context){context.setTransform(1,0,0,1,0,0);context.clearRect(0,0,width,height);}
      }
      this.debugLegend.hidden=!debug.available;this.debugStatus.hidden=debug.available&&!debug.note;
      this.debugStatus.textContent=debug.reason||debug.note||'';
      if(debug.available){
        const b=debug.binding;
        this.debugInfo.textContent=`定向锚点 · ${b.mode==='native_grip'?'跟随原生握点':'绑定握点'}\n武器：${b.weapon}\n父节点：${b.parent}\n补偿参考节点：${b.frame}\n点坐标：预览对象局部（同绘制）\n武器局部握点：${b.localGrip.map(value=>value.toFixed(2)).join(', ')} · 纵向补偿：${b.verticalOffset.map(value=>value.toFixed(2)).join(', ')}\n`+
          DIRECTION_DEBUG_POINTS.map(info=>`${info.label}：(${debug.points[info.key].map(value=>value.toFixed(2)).join(', ')})`).join('\n');
      }else this.debugInfo.textContent=debug.reason;
    }
    dispose() {
      this.videoReference?.dispose();
      this.disposed = true; this.generation++;
      this.resize.disconnect(); this.app.intersection.unobserve(this.node); this.app.cardByNode.delete(this.node);
      this.clip = null; this.node.remove();
    }
  }

  class PreviewWorkbench {
    constructor() {
      this.ui = Object.fromEntries([...document.querySelectorAll('[id]')].map(node => [node.id, node]));
      this.manifest = null; this.store = null; this.cards = []; this.cardClips = new Map(); this.cardByNode = new WeakMap();
      this.outfits = new Map();
      this.requestedItem = new URLSearchParams(location.search).get('item') || '';
      this.comparisonId = 'ruby_rose';
      this.mode = 'animations'; this.selected = ''; this.query = ''; this.filter = 'all'; this.globalAction = ''; this.includeSource = false;
      this.settings = {
        zoom: 1, mirror: false, background: 'checker', character: true, effect: true,
        attackDirection: 'original', directionDebug: this.ui['direction-debug'].checked,
        hideWeapons: this.ui['hide-weapons'].checked,
        hideClothes: this.ui['hide-clothes'].checked,
        hideHelmet: this.ui['hide-helmet'].checked,
      };
      this.settingsVersion = 0;
      this.time = 0; this.duration = 1; this.fps = 60; this.playing = true; this.repeat = true; this.speed = 1;
      this.previousStamp = null; this.lastUIStamp = 0; this.manifestLoading = false; this.wasBuilding = false; this.lastStatus = null;
      this.abort = new AbortController();
      this.intersection = new IntersectionObserver(entries => {
        for (const entry of entries) {
          const card = this.cardByNode.get(entry.target);
          if (card) {
            card.visible = entry.isIntersecting;
            if (card.visible) {
              card.lastFrame = -1;
              if (!card.clip && !card.loading && !card.failed) card.load(card.info);
            }
          }
        }
      }, {rootMargin: '150px'});
      this.bind();
      try {this.renderer = new SnapshotRenderer(); this.ui['renderer-status'].textContent = '真实贴图 · 网格与顶点色';}
      catch (error) {this.fatal(error); return;}
      this.loadManifest(); this.pollStatus();
      this.poll = setInterval(() => this.pollStatus(), 3000);
      this.animate = this.animate.bind(this); this.raf = requestAnimationFrame(this.animate);
      window.addEventListener('pagehide', () => this.dispose(), {once: true});
    }
    bind() {
      for (const button of document.querySelectorAll('[data-mode]')) button.addEventListener('click', () => {this.mode = button.dataset.mode; this.showCards();});
      this.ui.search.addEventListener('input', () => {this.query = this.ui.search.value.trim().toLocaleLowerCase(); this.renderCatalog(); this.showCards();});
      this.ui['global-action'].addEventListener('change', () => {this.globalAction = this.ui['global-action'].value; this.showCards();});
      this.ui['clip-select'].addEventListener('change', event => {
        this.cardClips.set('character:' + this.selected, event.target.value);
        this.showCards();
      });
      this.ui.comparison.addEventListener('change', () => {this.comparisonId = this.ui.comparison.value; this.showCards(true);});
      this.ui['include-source'].addEventListener('change', () => {
        this.includeSource = this.ui['include-source'].checked;
        if (!this.manifest) return;
        this.renderActionOptions(); this.renderCatalog(); this.showCards();
      });
      this.ui['effect-filter'].addEventListener('change', () => {this.filter = this.ui['effect-filter'].value; this.showCards();});
      this.ui.play.addEventListener('click', () => this.setPlaying(!this.playing));
      this.ui['previous-frame'].addEventListener('click', () => this.step(-1));
      this.ui['next-frame'].addEventListener('click', () => this.step(1));
      this.ui.speed.addEventListener('change', () => {this.speed = Number(this.ui.speed.value);});
      this.ui.repeat.addEventListener('change', () => {this.repeat = this.ui.repeat.checked; this.settingsVersion++;});
      this.ui.timeline.addEventListener('input', () => {this.setPlaying(false); this.time = Math.min(this.duration, Number(this.ui.timeline.value)); this.updateTimeUI();});
      const setting = (id, name, read) => this.ui[id].addEventListener('input', () => {
        this.settings[name] = read(this.ui[id]); this.settingsVersion++;
        if (visibilityControls[name]) this.updateOutfitNotice?.();
        if (name === 'zoom') this.ui['zoom-value'].value = `${Math.round(this.settings.zoom * 100)}%`;
        if (name === 'background') for (const card of this.cards) card.stage.dataset.background = this.settings.background;
      });
      setting('zoom', 'zoom', node => Number(node.value)); setting('mirror', 'mirror', node => node.checked);
      this.bindDirectionDial();
      setting('background', 'background', node => node.value); setting('character-layer', 'character', node => node.checked); setting('effect-layer', 'effect', node => node.checked);
      setting('direction-debug', 'directionDebug', node => node.checked);
      setting('hide-weapons', 'hideWeapons', node => node.checked);
      setting('hide-clothes', 'hideClothes', node => node.checked);
      setting('hide-helmet', 'hideHelmet', node => node.checked);
      this.ui.rebuild.addEventListener('click', () => this.rebuild());
      document.addEventListener('visibilitychange', () => {
        this.previousStamp = null;
        if (!document.hidden && !this.lastStatus?.portraitVersions) this.artRevision = Date.now();
      });
      document.addEventListener('keydown', event => {
        if (/INPUT|SELECT|TEXTAREA|BUTTON/.test(event.target.tagName) || event.ctrlKey || event.altKey || event.metaKey) return;
        if (event.code === 'Space') {event.preventDefault(); this.setPlaying(!this.playing);}
        else if (event.code === 'ArrowLeft' || event.code === 'ArrowRight') {event.preventDefault(); this.step(event.code === 'ArrowRight' ? 1 : -1);}
      });
    }
    bindDirectionDial() {
      const dial = this.ui['attack-direction'];
      let pointer = null;
      const set = value => {
        this.settings.attackDirection = value;
        if (typeof value === 'number') this.directionAngle = normalizeDirectionAngle(value);
        const angle = this.directionAngle || 0;
        const original = value === 'original';
        this.ui['direction-angle'].textContent = original ? '原动作' : `${angle.toFixed(1)}°`;
        this.ui['direction-needle'].style.transform = `rotate(${angle}deg)`;
        this.ui['direction-panel'].classList.toggle('is-original', original);
        this.ui['direction-original'].setAttribute('aria-pressed', String(original));
        dial.setAttribute('aria-valuenow', String(angle));
        dial.setAttribute('aria-valuetext', original ? '原动作，拖动启用连续攻击方向' : `${angle.toFixed(1)}度，右0度、下90度`);
        this.settingsVersion++;
      };
      const pointTo = event => set(dialAngleAt(event.clientX, event.clientY, dial.getBoundingClientRect(), this.directionAngle || 0));
      dial.addEventListener('pointerdown', event => {
        if (event.button !== 0 || pointer !== null) return;
        event.preventDefault(); pointer = event.pointerId; dial.focus(); dial.setPointerCapture(pointer); pointTo(event);
      });
      dial.addEventListener('pointermove', event => {if (event.pointerId === pointer) pointTo(event);});
      const release = event => {if (event.pointerId === pointer) {if (dial.hasPointerCapture(pointer)) dial.releasePointerCapture(pointer); pointer = null;}};
      dial.addEventListener('pointerup', release); dial.addEventListener('pointercancel', release);
      dial.addEventListener('lostpointercapture', () => {pointer = null;});
      dial.addEventListener('keydown', event => {
        const next = dialKeyAngle(this.directionAngle || 0, event.key, event.shiftKey, event);
        if (next === null) return;
        event.preventDefault(); event.stopPropagation(); set(next);
      });
      this.ui['direction-original'].addEventListener('click', () => set('original'));
      set('original');
    }
    async loadManifest() {
      if (this.manifestLoading) return;
      this.manifestLoading = true;
      try {
        const manifest = await json('/data/manifest.json', this.abort.signal);
        if (this.disposed) return;
        if (manifest.schemaVersion !== 1 || !Array.isArray(manifest.characters) || !manifest.textures) throw new Error('素材清单版本或结构不受支持');
        for (const list of ['characters', 'effects', 'combos']) {
          manifest[list] ??= [];
          for (const item of manifest[list]) {
            item.kind ??= list === 'characters' ? 'character' : list === 'combos' ? 'combo' : 'effect';
            if (!Array.isArray(item.clips)) throw new Error(`缺少动作目录：${item.name}`);
          }
        }
        this.clearCards(); this.store?.dispose(); this.renderer.clearAssets();
        this.manifest = manifest; this.store = new ClipStore(manifest);
        if (this.requestedItem && linkedCharacter(`?item=${encodeURIComponent(this.requestedItem)}`, manifest.characters)) {
          this.ui.search.value = new URLSearchParams(location.search).get('search') || '';
          this.query = this.ui.search.value.trim().toLocaleLowerCase();
          this.selected = this.requestedItem; this.mode = 'animations'; this.requestedItem = '';
          const item = manifest.characters.find(character => character.id === this.selected);
          const id = new URLSearchParams(location.search).get('clip');
          const clips = this.clipsFor(item);
          // Legacy links used the search field to open a particular action. Keep the other options available.
          const linked = clips.find(clip => clip.id === id) || (this.query && clips.find(clip => this.matches(item, clip)));
          if (linked) {
            this.cardClips.set('character:' + item.id, linked.id);
            this.ui.search.value = this.query = '';
          }
        }
        if (!manifest.characters.some(item => item.id === this.selected)) this.selected = manifest.characters[0]?.id || '';
        this.ui['character-count'].textContent = manifest.characters.length;
        this.ui['effect-count'].textContent = manifest.effects.length + manifest.combos.length;
        this.renderCatalog(); this.renderActionOptions(); this.renderWarnings(); this.showCards();
        const status = this.lastStatus || {};
        const statusView = previewStatus(status, this.manifest);
        this.ui['build-status'].title = statusView.notice;
        this.notice(status.error || status.building || status.stale ? statusView.notice : '', statusView.error);
      } catch (error) {
        if (this.disposed || error.name === 'AbortError') return;
        if (error.status === 404) {
          this.empty('正在等待首次素材导出', '导出完成后会自动载入。可点击右上角“刷新素材”开始导出。', true);
        } else {this.empty('素材目录载入失败', error.message); this.notice(error.message, true);}
      } finally {this.manifestLoading = false;}
    }
    clipsFor(item) {return availableClips(item, this.includeSource);}
    matches(item, clip) {
      if (!this.query) return true;
      const text = [item.name, item.id, clip ? clipTitle(clip) : this.clipsFor(item).map(clipTitle).join(' '), clip?.name, clip?.id, clip?.origin, ...(!clip ? this.clipsFor(item).flatMap(value => [value.name, value.id, value.origin]) : [])].join(' ').toLocaleLowerCase();
      return text.includes(this.query);
    }
    renderCatalog() {
      if (!this.manifest) return;
      this.ui.catalog.replaceChildren();
      const items = this.manifest.characters.filter(item => this.matches(item));
      this.ui['catalog-count'].textContent = items.length;
      for (const item of items) {
        const button = element('button', item.id === this.selected ? 'selected' : '');
        button.append(element('span', 'catalog-dot'), element('span', '', item.name), element('span', 'catalog-clips', `${this.clipsFor(item).length} 动作`));
        button.addEventListener('click', () => {this.requestedItem = ''; this.selected = item.id; this.mode = 'animations'; this.renderCatalog(); this.showCards();});
        this.ui.catalog.append(button);
      }
    }
    renderActionOptions() {
      const select = this.ui['global-action']; select.replaceChildren();
      const first = element('option', '', '各自默认动作'); first.value = ''; select.append(first);
      const clips = new Map();
      for (const character of this.manifest.characters) for (const clip of this.clipsFor(character)) if (!clips.has(clip.id)) clips.set(clip.id, clip.name || clip.id);
      for (const [id, name] of clips) {const option = element('option', '', `${name}${name !== id ? ` · ${id}` : ''}`); option.value = id; select.append(option);}
      if (!clips.has(this.globalAction)) this.globalAction = '';
      select.value = this.globalAction;
    }
    renderWarnings() {
      const warnings = this.manifest.warnings || [];
      this.ui['warnings-section'].hidden = !warnings.length;
      this.ui['warnings-count'].textContent = `（${warnings.length}）`;
      this.ui.warnings.replaceChildren(...warnings.map(warning => element('li', '', typeof warning === 'string' ? warning : warning.message || JSON.stringify(warning))));
    }
    renderOutfitControls(item) {
      const panel = this.ui['outfit-controls'];
      panel.replaceChildren();
      this.updateOutfitNotice = null;
      panel.hidden = !item?.outfit?.length;
      if (panel.hidden) return;
      panel.append(element('strong', '', '试穿原版装备'));
      const selected = this.outfits.get(item.id) || new Set();
      this.outfits.set(item.id, selected);
      for (const slot of item.outfit) {
        const checkbox = element('input');
        checkbox.type = 'checkbox';
        checkbox.checked = selected.has(slot.id);
        const label = element('label', 'check');
        label.title = slot.sourceLabel;
        label.append(checkbox, document.createTextNode(slot.label));
        checkbox.addEventListener('change', () => {
          if (checkbox.checked) selected.add(slot.id);
          else selected.delete(slot.id);
          this.settingsVersion++;
          this.updateOutfitNotice();
        });
        panel.append(label);
      }
      const reset = element('button', 'button secondary', '恢复当前造型');
      reset.type = 'button';
      reset.addEventListener('click', () => {
        selected.clear();
        this.settingsVersion++;
        this.renderOutfitControls(item);
        panel.querySelector('button')?.focus();
      });
      panel.append(reset);
      const notice = element("span", "outfit-notice");
      notice.setAttribute("role", "status");
      const reveal = element("button", "button secondary", "显示已选装备");
      reveal.type = "button";
      reveal.addEventListener("click", () => {
        const hidden = hiddenOutfitParts(item.outfit, selected, this.settings);
        for (const slot of hidden) this.ui[visibilityControls[outfitVisibility[slot.id]]].checked = false;
        this.ui[visibilityControls.character].checked = true;
        for (const setting of new Set(["character", ...hidden.map(slot => outfitVisibility[slot.id])])) {
          this.ui[visibilityControls[setting]].dispatchEvent(new Event("input"));
        }
      });
      this.updateOutfitNotice = () => {
        const hidden = hiddenOutfitParts(item.outfit, selected, this.settings);
        notice.textContent = hidden.length ? `全局隐藏中：${hidden.map(slot => slot.label).join("、")}` : "";
        notice.hidden = reveal.hidden = !hidden.length;
      };
      panel.append(notice, reveal);
      this.updateOutfitNotice();
    }
    renderComparisonControls(item) {
      const label = this.ui['comparison-label'];
      label.hidden = item?.id !== 'ruby_rose_v2';
      const select = this.ui.comparison;
      select.replaceChildren();
      const none = element('option', '', '关闭对照'); none.value = ''; select.append(none);
      if (label.hidden) return null;
      const references = ['ruby_rose', 'greatsword_hero'].map(id => this.manifest.characters.find(character => character.id === id)).filter(Boolean);
      for (const reference of references) {
        const option = element('option', '', reference.id === 'ruby_rose' ? '第一版' : '原版大剑底模');
        option.value = reference.id; select.append(option);
      }
      if (!references.some(reference => reference.id === this.comparisonId)) this.comparisonId = '';
      select.value = this.comparisonId;
      return references.find(reference => reference.id === this.comparisonId) || null;
    }
    boundsFor(card) {
      if (!card.comparison) return card.clip.bounds;
      const bounds = this.cards.filter(peer => peer.comparison === card.comparison && peer.clip).map(peer => peer.clip.bounds);
      return combinedBounds(bounds);
    }
    clearCards() {for (const card of this.cards) card.dispose(); this.cards = [];}
    chooseClip(item) {
      const clips = this.clipsFor(item);
      const wanted = this.globalAction || this.cardClips.get(`${item.kind}:${item.id}`) || item.defaultClip;
      return selectClip(clips, wanted, item.defaultClip);
    }
    renderClipOptions(item) {
      const select = this.ui['clip-select'];
      const clips = item ? this.clipsFor(item).filter(clip => this.matches(item, clip)) : [];
      const selected = item && selectClip(clips, this.cardClips.get('character:' + item.id), item.defaultClip);
      select.replaceChildren(...clips.map(clip => new Option(clipTitle(clip), clip.id)));
      select.disabled = !selected;
      if (selected) select.value = selected.id;
      else select.add(new Option('暂无匹配动画', ''));
      return selected;
    }
    showCards(preserveTime = false) {
      if (!this.manifest) return;
      this.clearCards(); if (!preserveTime) this.time = 0; this.previousStamp = null;
      for (const button of document.querySelectorAll('[data-mode]')) button.classList.toggle('active', button.dataset.mode === this.mode);
      this.ui['clip-label'].hidden = this.mode !== 'animations';
      this.ui['action-label'].hidden = this.mode !== 'characters';
      this.ui['effect-filter-label'].hidden = this.mode !== 'effects';
      this.ui['include-source-label'].hidden = this.mode === 'effects';
      this.ui['animation-scope'].textContent = this.includeSource ? '含源库' : '已接入与试装';
      const selectedItem = this.mode === 'animations' ? this.manifest.characters.find(item => item.id === this.selected) : null;
      this.renderOutfitControls(selectedItem);
      const referenceItem = this.renderComparisonControls(selectedItem);
      this.ui.cards.classList.toggle('single-animation', Boolean(selectedItem));
      const feedback = [];
      if (this.mode !== 'effects') {
        if (this.includeSource) feedback.push('已包含素材库未接入动作，仅供查阅，不代表游戏已采用。');
        if (this.manifest.characters.some(item => item.clips.some(clip => !['game', 'source', 'preview'].includes(clip.usage)))) feedback.push('部分缓存缺少动作使用标记，未核验动作暂不显示。请刷新素材以载入游戏已接入动作。');
      }
      let entries = [];
      if (this.mode === 'characters') {
        this.ui['view-eyebrow'].textContent = '素材总览'; this.ui['view-title'].textContent = '全部角色';
        this.ui['view-description'].textContent = this.globalAction ? '可播放该动作的角色已同步切换；没有该动作的角色显示自身默认动作。' : '默认显示游戏已接入动作和分件试装。每个角色可独立选择，点击左侧角色切换到动画预览。';
        entries = this.manifest.characters.filter(item => this.matches(item)).map(item => [item, this.chooseClip(item), false]);
      } else if (this.mode === 'animations') {
        const item = selectedItem;
        this.ui['view-eyebrow'].textContent = item?.clips.some(clip => clip.usage === 'preview') ? '分件试装' : (this.includeSource ? '游戏动作与素材库' : '游戏已接入动作'); this.ui['view-title'].textContent = item?.name || '动画预览';
        this.ui['view-description'].textContent = '拖动时间轴同步查看动作与原帧。';
        const clip = this.renderClipOptions(item);
        if (clip) {
          const pair = referenceItem && comparisonClips(item, referenceItem, this.includeSource).find(pair => pair.clip === clip);
          const comparison = pair?.referenceClip ? {primaryId: item.id} : null;
          if (comparison) {
            entries.push([referenceItem, pair.referenceClip, true, comparison]);
            this.ui['view-description'].textContent = '左侧为对照，右侧为第二版。两边共用镜头与时间轴。';
          }
          entries.push([item, clip, true, comparison]);
        }
      } else {
        this.ui['view-eyebrow'].textContent = '动作 × 特效'; this.ui['view-title'].textContent = '特效与技能组合';
        this.ui['view-description'].textContent = '技能组合同时查看角色动作、实际刀光与命中反馈；独立特效在同一页对照。';
        const items = [...this.manifest.combos, ...this.manifest.effects].filter(item => (this.filter === 'all' || item.kind === this.filter) && this.matches(item));
        entries = items.flatMap(item => item.clips.map(clip => [item, clip, item.clips.length > 1]));
      }
      this.ui.cards.classList.toggle('comparing', Boolean(referenceItem) && entries.length === 2);
      this.ui['action-feedback'].hidden = !feedback.length;
      this.ui['action-feedback'].textContent = feedback.join(' ');
      for (const [item, clip, fixed, comparison] of entries) {
        if (!clip) continue;
        const card = new PreviewCard(this, item, clip, fixed); card.comparison = comparison; this.cards.push(card); this.ui.cards.append(card.node);
      }
      this.ui['visible-count'].textContent = selectedItem ? '' : `${this.cards.length} 项预览`;
      this.ui.empty.hidden = this.cards.length > 0;
      if (!this.cards.length) {
        if (!this.query && !this.includeSource && this.mode !== 'effects') this.empty('暂无可显示的游戏动作', '可开启“包含未接入动作”查阅源库，或刷新素材更新使用标记。');
        else this.empty(this.query ? '没有匹配的素材' : '此分类暂无已导出内容', this.query ? '换个角色名、动作名或特效名称试试。' : '完成正式工程素材导出后，这里会自动列出。');
      }
      this.updateTiming();
    }
    hasDanceIntro() {
      return this.settings.character && this.settings.effect && !this.settings.directionDebug &&
        this.cards.some(card=>card.info.id==='petal_dance_red' && card.cinemaLabel.firstElementChild.checked &&
          useBurstPortrait(this.settings,this.outfits.get(card.object.id)));
    }
    hasReaperCinema(){
      return this.cards.length===1 && this.cards[0].info.id==='red_reaper' &&
        this.cards[0].cinemaLabel.firstElementChild.checked && this.settings.character &&
        this.settings.effect && !this.settings.directionDebug;
    }
    updateTiming() {
      const film=this.hasReaperCinema();
      if(this.reaperCinema!==undefined && this.reaperCinema!==film)
        this.time=reaperTime(this.time,!film);
      this.reaperCinema=film;
      const intro=this.hasDanceIntro();
      if(this.danceIntro!==undefined && intro!==this.danceIntro)
        this.time=intro ? dancePresentationTime(this.time) : danceClock(this.time).source;
      this.danceIntro=intro;
      for(const card of this.cards){
        if(card.info.id==='petal_dance_red' && card.meta.children[1])
          card.meta.children[1].textContent=intro ? '动作 1.88 秒 + 特写 0.77 秒' : '1.88 秒';
      }
      if(this.cards.length===1 && this.cards[0].info.id==='red_reaper' && this.cards[0].meta.children[1])
        this.cards[0].meta.children[1].textContent=film?'演出 10.87 秒 · 源动作 8.68 秒':'8.68 秒';
      const timed=(card,time)=>film?reaperTime(time):intro && ['petal_dance','petal_dance_red'].includes(card.info.id)
        ? dancePresentationTime(time) : time;
      this.duration=Math.max(.001,...this.cards.map(card=>timed(card,durationOf(card.clip || card.info))));
      this.fps = Math.max(1, ...this.cards.map(card => fpsOf(card.clip || card.info)));
      // range 的小数步长可能把整帧终点向下舍入，给末格留出亚微秒余量。
      this.ui.timeline.max = this.duration + 1e-7;
      this.ui.timeline.step = 1 / this.fps;
      this.time = Math.min(this.time, this.duration);
      this.ui.events.replaceChildren();
      const eventKeys = new Set();
      for (const card of this.cards) for (const event of (card.clip?.events || card.info.events || [])) {
        const time = timed(card,Number(event.time)); if (!Number.isFinite(time)) continue;
        const key = `${card.object.kind}:${card.object.id}:${card.info.id}:${time.toFixed(4)}:${event.name}`; if (eventKeys.has(key)) continue; eventKeys.add(key);
        const marker = element('button', 'event-marker'); marker.style.left = `${clamp(time / this.duration, 0, 1) * 100}%`;
        marker.title = eventLabel(card.object, {...event,time}); marker.setAttribute('aria-label', marker.title);
        marker.addEventListener('click', () => {this.setPlaying(false); this.time = clamp(time, 0, this.duration); this.updateTimeUI();});
        this.ui.events.append(marker);
      }
      this.updateTimeUI();
    }
    updateTimeUI() {this.ui.timeline.value = this.time; this.ui['time-label'].value = `${this.danceIntro||this.reaperCinema?"演出 ":""}第 ${Math.round(this.time*this.fps)+1} 帧 · ${this.time.toFixed(2)} / ${this.duration.toFixed(2)} 秒`;}
    setPlaying(value) {this.playing = value; this.previousStamp = null; this.ui.play.textContent = value ? '暂停' : '播放'; this.ui.play.setAttribute('aria-label', value ? '暂停' : '播放'); if (value && this.time >= this.duration) this.time = 0;}
    step(direction) {this.setPlaying(false); this.time = clamp((Math.round(this.time * this.fps) + direction) / this.fps, 0, this.duration); this.updateTimeUI();}
    animate(stamp) {
      if (this.disposed) return;
      if (document.hidden) {this.previousStamp = null; this.raf = requestAnimationFrame(this.animate); return;}
      if (this.playing && this.previousStamp !== null) {
        this.time += Math.min(.25, (stamp - this.previousStamp) / 1000) * this.speed;
        if (this.time > this.duration) {
          if (this.repeat) this.time %= this.duration;
          else {this.time = this.duration; this.setPlaying(false);}
        }
      }
      this.previousStamp = stamp;
      if(this.hasDanceIntro()!==this.danceIntro || this.hasReaperCinema()!==this.reaperCinema)this.updateTiming();
      for (const card of this.cards) card.render(this.time);
      if (stamp - this.lastUIStamp > 50) {this.updateTimeUI(); this.lastUIStamp = stamp;}
      this.raf = requestAnimationFrame(this.animate);
    }
    empty(title, detail, loading = false) {
      this.ui.empty.hidden = false; this.ui.empty.replaceChildren();
      if (loading) this.ui.empty.append(element('span', 'loading-dot'));
      this.ui.empty.append(element('h3', '', title), element('p', '', detail));
    }
    notice(message, error = false) {this.ui.notice.hidden = !message; this.ui.notice.textContent = message; this.ui.notice.classList.toggle('error', error);}
    async pollStatus() {
      if (this.disposed || this.polling) return;
      this.polling = true;
      try {
        const status = await json('/api/status', this.abort.signal);
        if (this.disposed) return;
        this.lastStatus = status;
        for (const entry of presentations.values()) {
          const version = status.portraitVersions?.[entry.art] ?? this.artRevision;
          if (!version || entry.version === version || entry.loadingArt) continue;
          const next = new Image();
          entry.loadingArt = true;
          next.onload = () => {
            entry.image = next;
            entry.version = version;
            entry.loadingArt = false;
            this.settingsVersion++;
          };
          next.onerror = () => { entry.loadingArt = false; };
          next.src = '/art/' + entry.art + '.png?v=' + encodeURIComponent(version);
        }
        this.ui.rebuild.disabled = !!status.building;
        this.ui.rebuild.textContent = status.building ? '正在导出…' : '刷新素材';
        const statusView = previewStatus(status, this.manifest);
        this.ui['build-status'].textContent = statusView.label;
        this.ui['build-status'].title = statusView.notice;
        this.notice(status.error || status.building || status.stale ? statusView.notice : '', statusView.error);
        if (!status.building && !status.error && (!this.manifest || this.wasBuilding || (status.generatedAt && status.generatedAt !== this.manifest.generatedAt))) await this.loadManifest();
        this.wasBuilding = !!status.building;
      } catch (error) {if (!this.disposed && error.name !== 'AbortError') {this.ui['build-status'].textContent = '本机素材服务未连接'; this.notice(`无法连接本机素材服务：${error.message}`, true);}}
      finally {this.polling = false;}
    }
    async rebuild() {
      this.ui.rebuild.disabled = true;
      try {
        const response = await fetch('/api/rebuild', {method: 'POST', signal: this.abort.signal});
        if (!response.ok && response.status !== 409) throw new Error(`刷新请求失败（${response.status}）`);
        this.wasBuilding = true; await this.pollStatus();
      } catch (error) {if (!this.disposed && error.name !== 'AbortError') {this.notice(error.message, true); this.ui.rebuild.disabled = false;}}
    }
    fatal(error) {this.empty('当前浏览器无法播放', error.message); this.notice(error.message, true); this.ui.rebuild.disabled = true;}
    dispose() {this.disposed = true; this.abort.abort(); clearInterval(this.poll); cancelAnimationFrame(this.raf); this.clearCards(); this.intersection.disconnect(); this.store?.dispose(); this.renderer?.dispose();}
  }
  new PreviewWorkbench();
})();
