class_name FormationPlanner
extends RefCounted
## Geometry only; no input or simulation mutation. Reimplemented for this project.
const FILE_PITCH: float = 38.0
const RANK_PITCH: float = 32.0

static func offset(index: int, columns: int, count: int, front: Vector2) -> Vector2:
    var files: int = clampi(columns, 1, maxi(count, 1))
    var rows: int = ceili(float(count) / float(files))
    return front.orthogonal() * (float(index % files) - float(files - 1) * 0.5) * FILE_PITCH - front * (floorf(float(index) / float(files)) - float(rows - 1) * 0.5) * RANK_PITCH

static func line(selection: Array[LegionRegiment], a: Vector2, b: Vector2) -> Array[LegionCommand]:
    var result: Array[LegionCommand] = []
    if selection.is_empty():return result
    var side: Vector2 = a.direction_to(b)
    var front: Vector2 = side.orthogonal()
    var ordered: Array[LegionRegiment] = selection.duplicate()
    ordered.sort_custom(func(x: LegionRegiment, y: LegionRegiment) -> bool: return x.center.dot(side) < y.center.dot(side))
    var total: int = 0
    for r: LegionRegiment in ordered:total += r.living_count()
    var gap: float = 22.0
    var available: float = maxf(float(selection.size()) * FILE_PITCH, a.distance_to(b) - gap * float(selection.size() - 1))
    var cursor: float = 0.0
    for r: LegionRegiment in ordered:
        var budget: float = available * float(r.living_count()) / float(maxi(total, 1))
        var files: int = clampi(roundi(budget / FILE_PITCH), 1, r.living_count())
        var point: Vector2 = a + side * (cursor + budget * 0.5)
        result.append(LegionCommand.create(point, front, files))
        cursor += budget + gap
    # Return in selection order so preview and commit address the identical regiment.
    var indexed: Array[LegionCommand] = []
    for r: LegionRegiment in selection:indexed.append(result[ordered.find(r)])
    return indexed

static func translate(selection: Array[LegionRegiment], point: Vector2, face: Vector2, append: bool) -> Array[LegionCommand]:
    var result: Array[LegionCommand] = []
    var centroid: Vector2 = Vector2.ZERO
    for r: LegionRegiment in selection:centroid += r.last_order_point() if append else r.center
    centroid /= float(maxi(selection.size(), 1))
    for r: LegionRegiment in selection:
        var origin: Vector2 = r.last_order_point() if append else r.center
        result.append(LegionCommand.create(point + origin - centroid, face, r.columns))
    return result
