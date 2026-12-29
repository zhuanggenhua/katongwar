extends RefCounted
## 仅绘制已经在物理步发生的格挡与合击。镜头太远时省略个人标记。
const Battle := preload("res://scripts/field_line/encounter.gd")
const GUARD := Color("7ffaff")
const PAIR := Color("ffda70")
const LINK := Color("64ffad")
const FLANK := Color("ffa07a")
const SHADOW := Color("152337df")

static func paint(layer: Control, battle: Battle, view: Camera3D) -> void:
	if not view: return
	for b: Battle.Contact.Foot in battle.field.soldiers:
		var shield := battle.tick_count-b.last_block
		var assist := battle.tick_count-b.last_assist
		var refill := battle.tick_count-b.last_fill<=20
		var hook := battle.tick_count-b.last_hook<=16
		if not b.man.deployed or (mini(shield,assist)>12 and not refill and not hook and b.hook<0): continue
		var point := b.man.pos+Vector3.UP*.71
		if view.is_position_behind(point): continue
		var at := view.unproject_position(point)
		if not layer.get_rect().has_point(at): continue
		var span := at.distance_to(view.unproject_position(point+view.global_basis.x*battle.pitch))
		if span<28.: continue
		if battle.tick_count-b.last_cover<=12 and b.protected_id>=0:
			var ally := battle.army[b.protected_id]
			var end := view.unproject_position(ally.pos+Vector3.UP*.71)
			layer.draw_line(at,end,SHADOW,8.,true)
			layer.draw_line(at,end,LINK,4.,true)
			layer.draw_circle(end,5.,LINK)
		if refill or hook or b.hook>=0:
			var feet := view.unproject_position(b.man.pos)
			var col := LINK if refill else FLANK
			var size := span*.33
			layer.draw_line(feet-Vector2.RIGHT*size,feet+Vector2.RIGHT*size,SHADOW,8.,true)
			layer.draw_line(feet-Vector2.RIGHT*size,feet+Vector2.RIGHT*size,col,4.,true)
			if hook: layer.draw_circle(feet,7.,FLANK)
		if shield<=12:
			var axis := b.block_axis
			var heading := view.unproject_position(point+Vector3(axis.x,0.,axis.y))-at
			var angle := heading.angle()
			var radius := span*(.53+.009*shield)
			layer.draw_arc(at,radius,angle-.73,angle+.73,16,SHADOW,6.,true)
			layer.draw_arc(at,radius,angle-.73,angle+.73,16,GUARD,3.5,true)
		if assist<=12:
			var pivot := at+Vector2.UP*(span*.60+assist*.45)
			var d := clampf(span*.092,4.,8.)
			for i in [-1,1]:
				var move := Vector2(d,d*i)
				layer.draw_line(pivot-move,pivot+move,SHADOW,6.,true)
				layer.draw_line(pivot-move,pivot+move,PAIR,3.,true)
