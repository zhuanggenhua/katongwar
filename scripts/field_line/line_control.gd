extends RefCounted
## 借邻段实际接战位置约束脱战分队。仅发布软目标，不改写物理脚点。
const Sector := preload("res://scripts/field_line/sector.gd")
const Plan := preload("res://scripts/field_line/army_plan.gd")
const Front := preload("res://scripts/field_line/front_report.gd")

# 只向士气正在逼近撤退线且仍在交战的防段前置机动力量。
static func _depths(side: int,units: Array[Sector],f: Front,plan: Plan) -> PackedFloat32Array:
	var depth := PackedFloat32Array()
	depth.resize(Front.BANDS)
	depth.fill(6.5)
	if not plan.resolve.cover: return depth
	for s in units:
		if s.team!=side or s.controlled() or s.members.is_empty() or s.nerve.unavailable() or s.engaged==0: continue
		if s.nerve.morale<plan.resolve.withdraw+15.:
			depth[f.band(s.centre.y)] = 4.5
	return depth

# 跟随实际前排的后沿，预留一排供换防。当前方已无建制或发生后撤时保持原有接防纵深。
static func _staging_depth(s: Sector, z: float, units: Array[Sector], f: Front, fallback: float) -> float:
	var at := f.line[f.band(z)]
	var rear := -INF
	var width := maxf(f.width,s.formation.width*.5)
	for ally in units:
		if ally.team!=s.team or ally.standby or ally.engaged<2 or ally.nerve.unavailable(): continue
		if absf(ally.centre.y-z)>width+ally.formation.width: continue
		for b in ally.members:
			if not b.active or absf(b.p.y-z)>width+f.width: continue
			rear = maxf(rear,(at-b.p.x)*f.dir/f.width)
	if not is_finite(rear): return fallback
	return clampf(rear+1.5,3.,fallback)

static func prepare(side: int, units: Array[Sector], f: Front, plan: Plan, scattered: bool) -> void:
	var depth := _depths(side,units,f,plan)
	for s in units:
		if s.team!=side or s.controlled(): continue
		var previous := s.discipline
		s.discipline = ""
		if s.members.is_empty() or not s.members[0].active or s.nerve.unavailable() or s.column or not s.breach_order.is_empty() or s.thrust.is_finite() or s.assigned>=0 or s.request>=0: continue
		var band := f.band(s.centre.y)
		if s.standby:
			if f.joined>=4 and f.contact[band]>0:
				# 预备队在交锋面后留出撤离纵深。按本队原驻段前沿跟进，避免从邻段斜穿。
				var z := s.centre.y if s.fought else s.home.y
				var behind := _staging_depth(s,z,units,f,depth[f.band(z)])
				var at := Vector2(f.line[f.band(z)]-f.dir*behind*f.width,z)
				if s.post==Vector2.INF: s.post = s.centre
				s.post = s.post.move_toward(at,1.2*f.width)
			continue
		if f.contact[band]==0 or scattered or not s.fought or s.engaged>0 or s.distance<2.1 or f.joined<4: continue
		var line := f.line[band]
		var lead := (s.centre.x-line)*f.dir/f.width
		if lead>plan.leash or (previous=="归列" and lead>plan.leash*.4):
			s.discipline = "归列"
			s.bearing = Vector2(line+f.dir*f.width,s.centre.y)
		elif s.nerve.cohesion<57. and s.distance>=3. and s.members.size()>=5:
			s.discipline = "收拢"
			if previous!="收拢": s.bearing = s.centre

static func screen(side: int, units: Array[Sector], f: Front, scattered: bool) -> void:
	for s in units:
		if s.team!=side or s.controlled() or s.members.is_empty() or s.pursuit_target!=Vector2.INF or not s.discipline.is_empty(): continue
		if not s.members[0].active or s.nerve.unavailable() or not s.breach_order.is_empty() or s.thrust.is_finite() or s.assigned>=0 or s.column or s.standby or s.request>=0: continue
		if s.engaged>0 or s.distance<2.6 or scattered or not s.fought: continue
		var retreating := s.prey>=0 and units[s.prey].nerve.phase in [Sector.Resolve.Phase.FALL,Sector.Resolve.Phase.ROUT,Sector.Resolve.Phase.LOST]
		var band: int = f.band(s.centre.y)
		if f.joined<4 or f.contact[band]==0:
			if retreating and f.enemy_count>0:
				s.discipline = "稳线"
				s.bearing = s.centre
			continue
		var at := f.line[band]
		var forward := f.dir*(s.centre.x-at)/f.width
		# 只稳住本段实际接敌的位置，不向别处的独立交战横移。
		if not retreating and forward<2. and (s.distance<4. or f.pressure[band]<.5): continue
		s.discipline = "补线" if forward< -2. else "稳线"
		s.bearing = Vector2(at,s.centre.y)
