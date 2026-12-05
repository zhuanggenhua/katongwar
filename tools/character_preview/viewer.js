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
    return clamp(Math.floor((local + 1e-9) * fpsOf(clip)), 0, count - 1);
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
  function originSummary(origin, usage) {
    if (usage === 'game') return {label: '游戏实际使用', className: ''};
    if (usage === 'source') return {label: '源动作', className: 'source'};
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
    return object.clips.filter(clip => clip.usage === 'game' || (includeSource && clip.usage === 'source'));
  }
  const math = {frameAt, cameraFor, point, multiply, triangulate, layerOf, originSummary, eventLabel, availableClips};
  globalThis.CharacterPreviewMath = math;
  if (typeof document === 'undefined') return;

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
          const textureIds = new Set();
          for (const frame of clip.frames) for (const draw of frame.draws || []) if (draw.texture) textureIds.add(draw.texture);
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
      if (this.geometryCache.has(draw)) return this.geometryCache.get(draw);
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
      this.geometryCache.set(draw, value);
      return value;
    }
    render(target, clip, frameIndex, store, settings) {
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
      const camera = cameraFor(clip.bounds, width, height, settings.zoom, settings.mirror);
      const frame = clip.frames[frameIndex];
      if (!frame) throw new Error('没有可播放的采样帧');
      for (const draw of frame.draws || []) {
        if (!settings[layerOf(draw)]) continue;
        const image = draw.texture ? store.image(draw.texture) : null;
        if (draw.texture && !image?.complete) throw new Error(`部件贴图尚未就绪：${draw.texture}`);
        const geometry = this.geometry(draw, image);
        const matrix = multiply(camera, draw.transform || IDENTITY);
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
      ctx.drawImage(this.canvas, 0, 0);
    }
    clearAssets() {
      for (const texture of this.textureCache.values()) this.gl.deleteTexture(texture);
      this.textureCache.clear(); this.geometryCache = new WeakMap();
    }
    dispose() {
      this.clearAssets();
      this.gl.deleteTexture(this.whiteTexture); this.gl.deleteBuffer(this.buffer); this.gl.deleteProgram(this.program);
    }
  }

  class PreviewCard {
    constructor(app, object, info, fixedClip = false) {
      this.app = app; this.object = object; this.info = info; this.fixedClip = fixedClip;
      this.clip = null; this.generation = 0; this.disposed = false; this.visible = false; this.loading = false; this.failed = false;
      this.lastFrame = -1; this.lastSettings = -1;
      this.node = element('article', 'preview-card');
      const heading = element('div', 'card-heading');
      heading.append(element('h3', '', fixedClip ? (info.name || info.id) : object.name), element('span', `kind-tag ${object.kind}`, object.kind === 'combo' ? '技能组合' : object.kind === 'effect' ? '独立特效' : '角色'));
      this.stage = element('div', 'preview-stage');
      this.stage.dataset.background = app.settings.background;
      this.canvas = element('canvas');
      this.canvas.setAttribute('aria-label', `${object.name} ${info.name || info.id} 动画预览`);
      this.message = element('div', 'stage-message', '正在载入动作…');
      this.readout = element('span', 'frame-readout');
      this.stage.append(this.canvas, this.readout, this.message);
      const body = element('div', 'card-body');
      if (fixedClip) body.append(element('div', 'clip-title', object.name));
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
      this.node.append(heading, this.stage, body, details);
      this.resize = new ResizeObserver(() => {this.lastFrame = -1;});
      this.resize.observe(this.stage);
      app.intersection.observe(this.node);
      app.cardByNode.set(this.node, this);
      this.load(info);
    }
    async load(info) {
      const token = ++this.generation;
      this.info = info; this.clip = null; this.lastFrame = -1; this.failed = false;
      this.message.hidden = false; this.message.className = 'stage-message'; this.message.textContent = '正在载入动作…';
      this.meta.replaceChildren(); this.source.replaceChildren();
      const origin = info.origin || (this.object.kind === 'character' ? '源动作' : '游戏使用');
      const category = originSummary(origin, info.usage);
      this.meta.append(element('span', `origin-tag ${category.className}`, category.label), element('span', '', `${durationOf(info).toFixed(2)} 秒`), element('span', '', info.loop ? '原生循环' : '完整动作'));
      const path = element('div'); path.append(element('code', '', this.object.source || '来源未标注'));
      this.source.append(path, element('div', '', `来源说明：${origin}`), element('div', '', `原动作：${info.id} · ${fpsOf(info)} 次/秒采样 · ${info.frameCount ?? '—'} 帧`));
      if (info.usage === 'source') this.source.append(element('div', '', '用途：仅素材库可预览，游戏尚未接入。'));
      if (info.description || this.object.description) this.source.append(element('div', '', info.description || this.object.description));
      if (!this.visible) {this.loading = false; return;}
      this.loading = true;
      try {
        const clip = await this.app.store.getClip(info);
        if (this.disposed || token !== this.generation) return;
        this.clip = clip; this.message.hidden = true;
        this.app.updateTiming();
      } catch (error) {
        if (this.disposed || token !== this.generation || error.name === 'AbortError') return;
        this.failed = true; this.showError(error);
      } finally {if (token === this.generation) this.loading = false;}
    }
    showError(error) {
      this.message.hidden = false; this.message.className = 'stage-message error';
      this.message.textContent = error.message || String(error);
    }
    render(time) {
      if (!this.visible || !this.clip || this.disposed) return;
      const dpr = Math.min(devicePixelRatio || 1, 2);
      const width = Math.max(1, Math.round(this.stage.clientWidth * dpr));
      const height = Math.max(1, Math.round(this.stage.clientHeight * dpr));
      if (width <= 1 || height <= 1) return;
      const index = frameAt(this.clip, time, this.app.repeat);
      const resized = this.canvas.width !== width || this.canvas.height !== height;
      if (index === this.lastFrame && this.lastSettings === this.app.settingsVersion && !resized) return;
      if (resized) {this.canvas.width = width; this.canvas.height = height;}
      try {
        this.app.renderer.render(this.canvas, this.clip, index, this.app.store, this.app.settings);
        this.message.hidden = true;
        this.readout.textContent = `${index + 1} / ${this.clip.frames.length} 帧`;
        this.lastFrame = index; this.lastSettings = this.app.settingsVersion;
      } catch (error) {this.showError(error); this.lastFrame = index; this.lastSettings = this.app.settingsVersion;}
    }
    dispose() {
      this.disposed = true; this.generation++;
      this.resize.disconnect(); this.app.intersection.unobserve(this.node); this.app.cardByNode.delete(this.node);
      this.clip = null; this.node.remove();
    }
  }

  class PreviewWorkbench {
    constructor() {
      this.ui = Object.fromEntries([...document.querySelectorAll('[id]')].map(node => [node.id, node]));
      this.manifest = null; this.store = null; this.cards = []; this.cardClips = new Map(); this.cardByNode = new WeakMap();
      this.mode = 'characters'; this.selected = ''; this.query = ''; this.filter = 'all'; this.globalAction = ''; this.includeSource = false;
      this.settings = {zoom: 1, mirror: false, background: 'checker', character: true, effect: true}; this.settingsVersion = 0;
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
      this.ui.timeline.addEventListener('input', () => {this.setPlaying(false); this.time = Number(this.ui.timeline.value); this.updateTimeUI();});
      const setting = (id, name, read) => this.ui[id].addEventListener('input', () => {
        this.settings[name] = read(this.ui[id]); this.settingsVersion++;
        if (name === 'zoom') this.ui['zoom-value'].value = `${Math.round(this.settings.zoom * 100)}%`;
        if (name === 'background') for (const card of this.cards) card.stage.dataset.background = this.settings.background;
      });
      setting('zoom', 'zoom', node => Number(node.value)); setting('mirror', 'mirror', node => node.checked);
      setting('background', 'background', node => node.value); setting('character-layer', 'character', node => node.checked); setting('effect-layer', 'effect', node => node.checked);
      this.ui.rebuild.addEventListener('click', () => this.rebuild());
      document.addEventListener('visibilitychange', () => {this.previousStamp = null;});
      document.addEventListener('keydown', event => {
        if (/INPUT|SELECT|TEXTAREA|BUTTON/.test(event.target.tagName) || event.ctrlKey || event.altKey || event.metaKey) return;
        if (event.code === 'Space') {event.preventDefault(); this.setPlaying(!this.playing);}
        else if (event.code === 'ArrowLeft' || event.code === 'ArrowRight') {event.preventDefault(); this.step(event.code === 'ArrowRight' ? 1 : -1);}
      });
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
        if (!manifest.characters.some(item => item.id === this.selected)) this.selected = manifest.characters[0]?.id || '';
        this.ui['character-count'].textContent = manifest.characters.length;
        this.ui['effect-count'].textContent = manifest.effects.length + manifest.combos.length;
        this.renderCatalog(); this.renderActionOptions(); this.renderWarnings(); this.showCards();
        if (!this.lastStatus?.error && !this.lastStatus?.stale) this.notice('');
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
      const text = [item.name, item.id, clip?.name, clip?.id, clip?.origin, ...(!clip ? this.clipsFor(item).flatMap(value => [value.name, value.id, value.origin]) : [])].join(' ').toLocaleLowerCase();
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
        button.addEventListener('click', () => {this.selected = item.id; this.mode = 'animations'; this.renderCatalog(); this.showCards();});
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
    clearCards() {for (const card of this.cards) card.dispose(); this.cards = [];}
    chooseClip(item) {
      const clips = this.clipsFor(item);
      const wanted = this.globalAction || this.cardClips.get(`${item.kind}:${item.id}`) || item.defaultClip;
      return clips.find(clip => clip.id === wanted) || clips.find(clip => clip.id === item.defaultClip) || clips[0];
    }
    showCards() {
      if (!this.manifest) return;
      this.clearCards(); this.time = 0; this.previousStamp = null;
      for (const button of document.querySelectorAll('[data-mode]')) button.classList.toggle('active', button.dataset.mode === this.mode);
      this.ui['action-label'].hidden = this.mode !== 'characters';
      this.ui['effect-filter-label'].hidden = this.mode !== 'effects';
      this.ui['include-source-label'].hidden = this.mode === 'effects';
      this.ui['animation-scope'].textContent = this.includeSource ? '含源库' : '已接入';
      const feedback = [];
      if (this.mode !== 'effects') {
        if (this.includeSource) feedback.push('已包含素材库未接入动作，仅供查阅，不代表游戏已采用。');
        if (this.manifest.characters.some(item => item.clips.some(clip => !['game', 'source'].includes(clip.usage)))) feedback.push('部分缓存缺少动作使用标记，未核验动作暂不显示。请刷新素材以载入游戏已接入动作。');
      }
      let entries = [];
      if (this.mode === 'characters') {
        this.ui['view-eyebrow'].textContent = '素材总览'; this.ui['view-title'].textContent = '全部角色';
        this.ui['view-description'].textContent = this.globalAction ? '可播放该动作的角色已同步切换；没有该动作的角色显示自身默认动作。' : '默认只显示游戏已接入动作。每个角色可独立选择，点击左侧角色查看动画墙。';
        entries = this.manifest.characters.filter(item => this.matches(item)).map(item => [item, this.chooseClip(item), false]);
      } else if (this.mode === 'animations') {
        const item = this.manifest.characters.find(value => value.id === this.selected);
        this.ui['view-eyebrow'].textContent = this.includeSource ? '游戏动作与素材库' : '游戏已接入动作'; this.ui['view-title'].textContent = item?.name || '角色动画墙';
        this.ui['view-description'].textContent = '整段动作固定构图，同步播放原生时间轴。可按需开启素材库未接入动作。';
        if (item) {
          const clips = this.clipsFor(item);
          entries = clips.filter(clip => this.matches(item, clip)).map(clip => [item, clip, true]);
        }
      } else {
        this.ui['view-eyebrow'].textContent = '动作 × 特效'; this.ui['view-title'].textContent = '特效与技能组合';
        this.ui['view-description'].textContent = '技能组合同时查看角色动作、实际刀光与命中反馈；独立特效在同一页对照。';
        const items = [...this.manifest.combos, ...this.manifest.effects].filter(item => (this.filter === 'all' || item.kind === this.filter) && this.matches(item));
        entries = items.flatMap(item => item.clips.map(clip => [item, clip, item.clips.length > 1]));
      }
      this.ui['action-feedback'].hidden = !feedback.length;
      this.ui['action-feedback'].textContent = feedback.join(' ');
      for (const [item, clip, fixed] of entries) {
        if (!clip) continue;
        const card = new PreviewCard(this, item, clip, fixed); this.cards.push(card); this.ui.cards.append(card.node);
      }
      this.ui['visible-count'].textContent = `${this.cards.length} 项预览`;
      this.ui.empty.hidden = this.cards.length > 0;
      if (!this.cards.length) {
        if (!this.query && !this.includeSource && this.mode !== 'effects') this.empty('暂无可显示的游戏动作', '可开启“包含未接入动作”查阅源库，或刷新素材更新使用标记。');
        else this.empty(this.query ? '没有匹配的素材' : '此分类暂无已导出内容', this.query ? '换个角色名、动作名或特效名称试试。' : '完成正式工程素材导出后，这里会自动列出。');
      }
      this.updateTiming();
    }
    updateTiming() {
      this.duration = Math.max(.001, ...this.cards.map(card => durationOf(card.clip || card.info)));
      this.fps = Math.max(1, ...this.cards.map(card => fpsOf(card.clip || card.info)));
      this.ui.timeline.max = this.duration;
      this.ui.timeline.step = 1 / this.fps;
      this.time = Math.min(this.time, this.duration);
      this.ui.events.replaceChildren();
      const eventKeys = new Set();
      for (const card of this.cards) for (const event of (card.clip?.events || card.info.events || [])) {
        const time = Number(event.time); if (!Number.isFinite(time)) continue;
        const key = `${card.object.kind}:${card.object.id}:${card.info.id}:${time.toFixed(4)}:${event.name}`; if (eventKeys.has(key)) continue; eventKeys.add(key);
        const marker = element('button', 'event-marker'); marker.style.left = `${clamp(time / this.duration, 0, 1) * 100}%`;
        marker.title = eventLabel(card.object, event); marker.setAttribute('aria-label', marker.title);
        marker.addEventListener('click', () => {this.setPlaying(false); this.time = clamp(time, 0, this.duration); this.updateTimeUI();});
        this.ui.events.append(marker);
      }
      this.updateTimeUI();
    }
    updateTimeUI() {this.ui.timeline.value = this.time; this.ui['time-label'].value = `${this.time.toFixed(2)} / ${this.duration.toFixed(2)} 秒`;}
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
        this.ui.rebuild.disabled = !!status.building;
        this.ui.rebuild.textContent = status.building ? '正在导出…' : '刷新素材';
        const generated = status.generatedAt || this.manifest?.generatedAt;
        this.ui['build-status'].textContent = status.building ? '正在后台采样正式素材' : status.error ? '素材导出失败' : status.stale ? '检测到源素材变化' : generated ? `更新于 ${new Date(generated).toLocaleTimeString('zh-CN', {hour: '2-digit', minute: '2-digit'})}` : '等待首次导出';
        if (status.error) this.notice(`素材导出失败：${status.error}`, true);
        else if (status.building) this.notice('正在后台更新素材，当前预览仍可查看。完成后会自动载入。');
        else if (status.stale) this.notice('正式工程的素材已变化。点击“刷新素材”即可更新预览，无需启动编辑器。');
        else this.notice('');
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
