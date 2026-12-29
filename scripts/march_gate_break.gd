extends Node3D
## 闸板的预分割破坏表现。只从传入进度求姿势，重开、暂停与跳帧均不保留冲量。
const FIRST := .33
const SECOND := .65
# 两根靠墙立柱留在导槽中，其余十一根与横撑一起断成五片。
const SECTIONS: Array[Vector2i] = [Vector2i(1,2), Vector2i(3,4), Vector2i(5,7),
		Vector2i(8,9), Vector2i(10,11)]
var _shards: Array[MeshInstance3D] = []
var _centers: Array[Vector3] = []

func attach(panel: MeshInstance3D) -> void:
	_shards.append(panel)
	_centers.append(panel.get_aabb().get_center())

# 前两击把力传给相邻木排，撞点下的木楔先松开，第三击向城内倾倒。
func pose(progress: float) -> void:
	var strike := 0
	var t := progress/FIRST
	if progress>=SECOND:
		strike = 2
		t = inverse_lerp(SECOND,1.,progress)
	elif progress>=FIRST:
		strike = 1
		t = inverse_lerp(FIRST,SECOND,progress)
	var wave := sin(t*TAU*2.5)*exp(-t*5.)*(1.-t)
	position.x = -.115*wave
	var stress := strike+smoothstep(0.,.19,t)
	for i in _shards.size():
		var center := _centers[i]
		var panel := _shards[i]
		var reach := minf(absf(center.z)*.28,1.)
		var force := 1.-reach*.81
		var fall := 0.
		if strike==2:
			fall = clampf(inverse_lerp(.035+reach*.16,.85+reach*.15,t),0.,1.)
		var shrink := 1.-smoothstep(.74,1.,fall)
		panel.visible = shrink>.02
		if not panel.visible:
			continue
		# 断口上端先内翻，下缘短暂支地，落地后小块在尘埃中收掉，留出行军道。
		var tilt := (stress*.075+wave*.25)*force
		var turn := lerpf(tilt, PI*.5, smoothstep(0.,.85,fall))
		var part := sin(fall*PI)
		# 两击之间以第二道横撑为支点，下一击仍能接触槌面。
		var kick := (force*.44*wave-(1.655-center.y)*sin(tilt))*(1.-fall)
		var point := center
		point.x -= kick + (2.2+1.7*force)*fall*(2.-fall)
		point.z += signf(center.z)*minf(.17,stress*.047+part*.12)
		point.y = (center.y*cos(turn)+.27*sin(turn))*shrink + .37*part
		var spin := Basis(Vector3.UP,(i-2)*.095*part)
		var rot := spin*Basis(Vector3.BACK,turn)
		var basis_scaled := rot.scaled(Vector3.ONE*shrink)
		panel.transform = Transform3D(basis_scaled,point-basis_scaled*center)
