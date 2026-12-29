extends RefCounted
## 同一批脚点与感知朝向。军团从宽口找接防队，局部从两肩找补位兵。
const Field := preload("res://scripts/field_line/open_contact.gd")
class ContactGap:
	var a: Field.Foot
	var b: Field.Foot
	var face: Vector2
	var width: float

static func collect(front: Array,p: float) -> Array[ContactGap]:
	var spans: Array[ContactGap] = []
	for left: Field.Foot in front:
		var right: Field.Foot
		var best := INF
		var axis := left.observed_face()
		var across := -axis.orthogonal()*left.dir
		for candidate: Field.Foot in front:
			if candidate==left: continue
			var delta := (candidate.p-left.p)/p
			var z := delta.dot(across)
			if z<=0. or z>13. or absf(delta.dot(axis))>minf(5.,z): continue
			var other := candidate.observed_face()
			if axis.dot(other)<.55 or delta.length_squared()>=best: continue
			best = delta.length_squared()
			right = candidate
		if not right: continue
		var width_p := (right.p-left.p).dot(across)/p
		if width_p<1.8: continue
		var span := ContactGap.new()
		span.a = left
		span.b = right
		span.face = axis
		span.width = width_p
		spans.append(span)
	return spans
