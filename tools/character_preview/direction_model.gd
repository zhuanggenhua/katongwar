extends RefCounted
## 连续方向的只读绘制模型。系数来自正式消费者的真实求值，不生成动作曲线。

const KEYS: Array[String] = ["right", "up", "down", "up_right"]
const STATIC_FIELDS: Array[String] = ["type", "texture", "sourceRect", "destRect", "color", "flipH", "flipV", "uvs", "indices", "colors", "node", "layer", "equipmentRole", "outfitSlot", "outfitOld", "sourceLabel"]
const SQRT_HALF: float = 0.7071067811865476
const TOLERANCE: float = 0.003
static var _bounds_weights: Array[Vector3] = []

static func build(variants: Dictionary, mirror_with_target: bool) -> Dictionary:
    var frame_sets: Array = []
    for key: String in KEYS:
        if not variants.has(key):
            return {"error": "连续方向缺少正式基准：" + key}
        frame_sets.append(expand_frames(variants[key]))
    var frame_count: int = frame_sets[0].size()
    if frame_count == 0:
        return {"error": "连续方向基准为空或网格引用缺失"}
    for frames: Array in frame_sets:
        if frames.size() != frame_count:
            return {"error": "连续方向基准帧数不一致"}
    var modeled: Array[Dictionary] = []
    var envelope: Rect2
    var has_bounds: bool = false
    var rules: Array = variants.right.get("dynamicMeshRules", [])
    for index: int in frame_count:
        var dynamic: Dictionary = _dynamic_frame(frame_sets, variants, rules, index)
        if dynamic.has("error"):
            return dynamic
        var sets: Array = dynamic.draws
        var reference: Array = sets[0]
        var overrides: Array[Dictionary] = []
        for set: Array in sets:
            if set.size() != reference.size():
                return {"error": "连续方向绘制层数量不一致：帧%d" % index}
        for draw_index: int in reference.size():
            var draws: Array[Dictionary] = []
            for set: Array in sets:
                draws.append(set[draw_index])
            for field: String in STATIC_FIELDS:
                for draw: Dictionary in draws:
                    if draw.get(field) != draws[0].get(field):
                        return {"error": "连续方向改变静态绘制属性：帧%d 层%d %s" % [index, draw_index, field]}
            var change: Dictionary = {"draw": dynamic.indices[draw_index]}
            for field: String in ["transform", "vertices"]:
                if not draws[0].has(field):
                    continue
                var samples: Array = []
                var varies: bool = false
                for draw: Dictionary in draws:
                    if not draw.has(field) or draw[field].size() != draws[0][field].size():
                        return {"error": "连续方向绘制数组不一致：" + field}
                    samples.append(draw[field])
                    varies = varies or draw[field] != draws[0][field]
                if varies:
                    change[field] = fit_array(samples)
            if change.size() > 1:
                overrides.append(change)
            var points: Array[Vector2] = _point_envelope(draws, change)
            for point: Vector2 in points:
                if not has_bounds:
                    envelope = Rect2(point, Vector2.ZERO)
                    has_bounds = true
                else:
                    envelope = envelope.expand(point)
        for quad_draws: Array in dynamic.boundDraws:
            var typed_draws: Array[Dictionary] = []
            typed_draws.assign(quad_draws)
            var samples: Array = []
            for draw: Dictionary in typed_draws:
                samples.append(draw.vertices)
            for point: Vector2 in _point_envelope(typed_draws, {"vertices": fit_array(samples)}):
                envelope = envelope.expand(point) if has_bounds else Rect2(point, Vector2.ZERO)
                has_bounds = true
        var frame_model: Dictionary = {"overrides": overrides}
        if not dynamic.meshes.is_empty():
            frame_model["dynamicMeshes"] = dynamic.meshes
        modeled.append(frame_model)
    if mirror_with_target and has_bounds:
        envelope = envelope.merge(Rect2(Vector2(-envelope.end.x, envelope.position.y), envelope.size))
    return {"version": 1, "basis": "cos-sin-sin2", "mirrorWithTarget": mirror_with_target,
        "frames": modeled, "bounds": [envelope.position.x, envelope.position.y, envelope.end.x, envelope.end.y]}

static func fit_array(samples: Array) -> Array:
    var result: Array = [[], [], [], []]
    for index: int in samples[0].size():
        var right: float = float(samples[0][index])
        var up: float = float(samples[1][index])
        var down: float = float(samples[2][index])
        var diagonal: float = float(samples[3][index])
        var halfway: float = (down + up) * 0.5
        var sine: float = (down - up) * 0.5
        var adjusted: float = diagonal + sine * SQRT_HALF - halfway * 0.5
        var constant: float = (adjusted - right * SQRT_HALF) / (0.5 - SQRT_HALF)
        result[0].append(constant)
        result[1].append(right - constant)
        result[2].append(sine)
        result[3].append(halfway - constant)
    return result

static func evaluate_array(coefficients: Array, radians: float) -> Array:
    var result: Array = []
    var cosine: float = cos(radians)
    var sine: float = sin(radians)
    for index: int in coefficients[0].size():
        result.append(coefficients[0][index] + coefficients[1][index] * cosine
            + coefficients[2][index] * sine + coefficients[3][index] * sine * sine)
    return result

static func expand_frames(variant: Dictionary) -> Array:
    var frames: Array = []
    var geometries: Dictionary = variant.get("meshGeometries", {})
    for frame: Dictionary in variant.frames:
        var draws: Array[Dictionary] = []
        for source: Dictionary in frame.draws:
            var draw: Dictionary = source.duplicate()
            if draw.has("geometryId"):
                var geometry_id: String = draw.geometryId
                if not geometries.has(geometry_id):
                    return []
                draw.merge(geometries[geometry_id])
                draw.erase("geometryId")
            draws.append(draw)
        frames.append({"draws": draws})
    return frames

static func evaluate_frame(base: Dictionary, model: Dictionary, index: int, radians: float, facing: int = 1) -> Dictionary:
    var effective: float = PI - radians if bool(model.mirrorWithTarget) and facing < 0 else radians
    var result: Dictionary = base.duplicate(true)
    for change: Dictionary in model.frames[index].overrides:
        var draw: Dictionary = result.draws[int(change.draw)]
        for field: String in ["transform", "vertices"]:
            if change.has(field):
                draw[field] = evaluate_array(change[field], effective)
    if model.frames[index].has("dynamicMeshes"):
        result.draws = _evaluate_dynamic(result.draws, model.frames[index].dynamicMeshes, effective)
    if bool(model.mirrorWithTarget) and facing < 0:
        for draw: Dictionary in result.draws:
            var transform: Array = draw.transform
            draw.transform = [-transform[0], transform[1], -transform[2], transform[3], -transform[4], transform[5]]
    return result

static func _dynamic_frame(frame_sets: Array, variants: Dictionary, rules: Array, index: int) -> Dictionary:
    if rules.size() > 1:
        return {"error": "连续网格模型v1尚不支持多个相互交错的动态层组"}
    var ignored: Dictionary = {}
    for rule: Dictionary in rules:
        ignored[rule.rear.template.node] = true
        ignored[rule.front.template.node] = true
    var sets: Array = []
    var indices: Array[int] = []
    for set_index: int in frame_sets.size():
        var filtered: Array[Dictionary] = []
        var draws: Array = frame_sets[set_index][index].draws
        for draw_index: int in draws.size():
            if ignored.has(draws[draw_index].get("node", "")):
                continue
            filtered.append(draws[draw_index])
            if set_index == 0:
                indices.append(draw_index)
        sets.append(filtered)
    var meshes: Array[Dictionary] = []
    var bounds_draws: Array = []
    for rule: Dictionary in rules:
        var segments: Array = []
        for set_index: int in frame_sets.size():
            var source: Dictionary = variants[KEYS[set_index]]
            if source.get("dynamicMeshRules", []) != rules:
                return {"error": "动态层规则在方向间改变"}
            var collected: Dictionary = _collect_quads(frame_sets[set_index][index].draws, rule)
            if collected.has("error"):
                return collected
            segments.append(collected)
        var keys: Array = segments[0].keys()
        keys.sort()
        for set: Dictionary in segments:
            var other_keys: Array = set.keys()
            other_keys.sort()
            if keys != other_keys:
                return {"error": "动态刀光在方向间缺少相同年龄的源段"}
        if keys.is_empty():
            continue
        var removed: Array[int] = []
        var right_draws: Array = frame_sets[0][index].draws
        for draw_index: int in right_draws.size():
            if ignored.has(right_draws[draw_index].get("node", "")):
                removed.append(draw_index)
        var depths: Array = variants.right.drawDepths[index]
        if depths.size() != right_draws.size():
            return {"error": "动态层缺少实际绘制深度"}
        var group: Dictionary = {"remove": removed, "cutoff": rule.cutoff, "segments": []}
        for side: String in ["rear", "front"]:
            var slot: int = 0
            for core_index: int in indices:
                if int(depths[core_index]) == int(rule[side].depth):
                    return {"error": "动态层与普通层同深度，v1不能推断缺失mesh时的稳定插入顺序"}
                if int(depths[core_index]) < int(rule[side].depth):
                    slot += 1
            group[side] = {"template": rule[side].template, "insert": slot}
        for key: String in keys:
            var quad_samples: Array = []
            var actual_draws: Array = []
            for source: Dictionary in segments:
                var quad: Dictionary = source[key]
                for field: String in ["uvs", "colors", "indices"]:
                    if quad[field] != segments[0][key][field]:
                        return {"error": "动态刀光改变源材质/曝光/拓扑：" + field}
                quad_samples.append(quad.vertices)
                var bounded: Dictionary = rule.rear.template.duplicate()
                bounded["vertices"] = quad.vertices
                actual_draws.append(bounded)
            group.segments.append({"vertices": fit_array(quad_samples), "uvs": segments[0][key].uvs,
                "colors": segments[0][key].colors, "indices": segments[0][key].indices})
            bounds_draws.append(actual_draws)
        meshes.append(group)
    return {"draws": sets, "indices": indices, "meshes": meshes, "boundDraws": bounds_draws}

static func _collect_quads(draws: Array, rule: Dictionary) -> Dictionary:
    var output: Dictionary = {}
    for draw: Dictionary in draws:
        var side: String = "rear" if draw.get("node") == rule.rear.template.node else "front" if draw.get("node") == rule.front.template.node else ""
        if side.is_empty():
            continue
        var static_draw: Dictionary = draw.duplicate()
        for field: String in ["vertices", "uvs", "colors", "indices"]:
            static_draw.erase(field)
        if static_draw != rule[side].template:
            return {"error": "动态mesh实际绘制属性与源节点模板不一致"}
        if draw.vertices.size() % 8 != 0:
            return {"error": "动态mesh不是源四顶点段"}
        var count: int = int(draw.vertices.size()) / 8
        if draw.uvs.size() != count * 8 or draw.colors.size() != count * 16 or draw.indices.size() != count * 6:
            return {"error": "动态mesh源UV/颜色/三角索引数量不匹配"}
        for index: int in count:
            var uv: Array = draw.uvs.slice(index * 8, index * 8 + 8)
            var identity: String = "%0.5f:%0.5f" % [uv[0], uv[4]]
            if output.has(identity):
                return {"error": "动态mesh源年龄段重复，无法唯一匹配"}
            var relative_indices: Array = []
            for source_index: int in draw.indices.slice(index * 6, index * 6 + 6):
                relative_indices.append(source_index - index * 4)
            output[identity] = {"vertices": draw.vertices.slice(index * 8, index * 8 + 8),
                "uvs": uv, "colors": draw.colors.slice(index * 16, index * 16 + 16), "indices": relative_indices}
    return output

static func _evaluate_dynamic(draws: Array, groups: Array, radians: float) -> Array:
    var removed: Dictionary = {}
    var insertions: Dictionary = {}
    for group: Dictionary in groups:
        for index: int in group.remove:
            removed[index] = true
        var rear: Dictionary = group.rear.template.duplicate(true)
        var front: Dictionary = group.front.template.duplicate(true)
        for mesh: Dictionary in [rear, front]:
            mesh.merge({"vertices": [], "uvs": [], "colors": [], "indices": []})
        for segment: Dictionary in group.segments:
            var vertices: Array = evaluate_array(segment.vertices, radians)
            var mesh: Dictionary = rear if (vertices[5] + vertices[7]) * 0.5 < float(group.cutoff) else front
            var base: int = int(mesh.vertices.size()) / 2
            mesh.vertices.append_array(vertices)
            mesh.uvs.append_array(segment.uvs)
            mesh.colors.append_array(segment.colors)
            for triangle_index: int in segment.indices:
                mesh.indices.append(base + triangle_index)
        for pair: Array in [[rear, group.rear], [front, group.front]]:
            if pair[0].vertices.is_empty():
                continue
            var slot: int = pair[1].insert
            if not insertions.has(slot):
                insertions[slot] = []
            insertions[slot].append(pair[0])
    var core: Array = []
    for index: int in draws.size():
        if not removed.has(index):
            core.append(draws[index])
    var result: Array = []
    for slot: int in core.size() + 1:
        result.append_array(insertions.get(slot, []))
        if slot < core.size():
            result.append(core[slot])
    return result

static func compare_frames(actual: Dictionary, expected: Dictionary) -> float:
    if actual.draws.size() != expected.draws.size():
        return INF
    var worst: float = 0.0
    for index: int in actual.draws.size():
        var left: Dictionary = actual.draws[index]
        var right: Dictionary = expected.draws[index]
        for field: String in STATIC_FIELDS:
            if left.get(field) != right.get(field):
                return INF
        for field: String in ["transform", "vertices"]:
            if not left.has(field) and not right.has(field):
                continue
            if not left.has(field) or not right.has(field) or left[field].size() != right[field].size():
                return INF
            if left.get("type") == "mesh":
                # 引擎把镜像写进真实trail顶点，播放器也可写进绘制矩阵。
                # 验实际世界顶点及同一UV/颜色/索引，而非要求两种等价因式分解相同。
                if field == "transform":
                    continue
                var l: Array = left.transform
                var r: Array = right.transform
                for coordinate: int in range(0, left.vertices.size(), 2):
                    var lx: float = left.vertices[coordinate]
                    var ly: float = left.vertices[coordinate + 1]
                    var rx: float = right.vertices[coordinate]
                    var ry: float = right.vertices[coordinate + 1]
                    worst = maxf(worst, absf(l[0] * lx + l[2] * ly + l[4] - r[0] * rx - r[2] * ry - r[4]))
                    worst = maxf(worst, absf(l[1] * lx + l[3] * ly + l[5] - r[1] * rx - r[3] * ry - r[5]))
                continue
            for coordinate: int in left[field].size():
                worst = maxf(worst, absf(float(left[field][coordinate]) - float(right[field][coordinate])))
    return worst

static func _point_envelope(draws: Array[Dictionary], change: Dictionary) -> Array[Vector2]:
    # Sprite角点或实际网格顶点。源定向只改变矩阵/顶点之一时，世界点也属于同一基。
    var point_sets: Array = []
    for draw: Dictionary in draws:
        var transform: Array = draw.transform
        var local: Array = draw.get("vertices", [])
        if draw.type == "sprite":
            var r: Array = draw.destRect
            local = [r[0], r[1], r[0] + r[2], r[1], r[0] + r[2], r[1] + r[3], r[0], r[1] + r[3]]
        var points: Array = []
        for index: int in range(0, local.size(), 2):
            points.append(transform[0] * local[index] + transform[2] * local[index + 1] + transform[4])
            points.append(transform[1] * local[index] + transform[3] * local[index + 1] + transform[5])
        point_sets.append(points)
    var coefficients: Array = fit_array(point_sets)
    var output: Array[Vector2] = []
    if change.has("transform") and change.has("vertices"):
        # 通用保守区间：不能把两个变化数组的乘积误当单一正弦。
        var tr: Array = _ranges(change.transform)
        var vr: Array = _ranges(change.vertices)
        for index: int in range(0, vr.size(), 2):
            var x: Vector2 = _product(tr[0], vr[index]) + _product(tr[2], vr[index + 1]) + tr[4]
            var y: Vector2 = _product(tr[1], vr[index]) + _product(tr[3], vr[index + 1]) + tr[5]
            output.append(Vector2(x.x, y.x))
            output.append(Vector2(x.y, y.y))
    else:
        var ranges: Array = _ranges(coefficients)
        for index: int in range(0, ranges.size(), 2):
            output.append(Vector2(ranges[index].x, ranges[index + 1].x))
            output.append(Vector2(ranges[index].y, ranges[index + 1].y))
    return output

static func _ranges(coefficients: Array) -> Array:
    var output: Array = []
    for index: int in coefficients[0].size():
        var radius: float = Vector2(coefficients[1][index], coefficients[2][index]).length()
        var constant: float = coefficients[0][index]
        var quadratic: float = coefficients[3][index]
        if absf(quadratic) <= TOLERANCE:
            output.append(Vector2(constant - radius + minf(0.0, quadratic), constant + radius + maxf(0.0, quadratic)))
            continue
        if _bounds_weights.is_empty():
            for degree: int in 360:
                var angle: float = deg_to_rad(float(degree))
                _bounds_weights.append(Vector3(cos(angle), sin(angle), sin(angle) * sin(angle)))
        var low: float = INF
        var high: float = -INF
        for weights: Vector3 in _bounds_weights:
            var value: float = constant + coefficients[1][index] * weights.x + coefficients[2][index] * weights.y + quadratic * weights.z
            low = minf(low, value)
            high = maxf(high, value)
        # 最近采样最多半度，导数界确保包络覆盖连续角度，不改变渲染角度精度。
        var padding: float = (radius + absf(quadratic)) * PI / 360.0
        output.append(Vector2(low - padding, high + padding))
    return output

static func _product(a: Vector2, b: Vector2) -> Vector2:
    var values: Array[float] = [a.x * b.x, a.x * b.y, a.y * b.x, a.y * b.y]
    return Vector2(values.min(), values.max())
