extends RefCounted
## 在所有让位、碰撞和转列结束后，每物理步取一次净位移。渲染刷新不推进时钟。
enum Pose { IDLE, RUN, ATTACK, DEAD, HIT, WALK }
const RELEASE := .12
var heading: Vector3
var moving := false
var running := false
var walk_time := 0.
var run_time := 0.
var hit_time := INF
var _stop := 0.
var _speed := 0.
var _recover := 0.

func _init(facing: Vector3) -> void:
	heading = facing

func resolve(delta: Vector3, facing: Vector3, braced: bool, attacking: bool, profile: Full3dUnitProfile, dt: float) -> void:
	hit_time += dt
	var speed := delta.length()/dt
	_speed = lerpf(_speed,speed,1.-exp(-dt*14.))
	if attacking:
		heading = facing
		_recover = .18
	else:
		_recover = maxf(0.,_recover-dt)
		if not braced and speed>2.5: _recover = 0.
		if _recover<=0. and (braced or speed>.32):
			heading = facing
	# 一两帧解碰位移不切跑步，停住后也不让脚步时钟继续空转。
	if speed>.32 or _speed>.22:
		_stop = RELEASE
	else:
		_stop = maxf(0.,_stop-dt)
	moving = _stop>0.
	var back := delta.dot(heading)<-delta.length()*.35
	running = moving and not (braced or back) and _speed>(2.82 if running else 3.38)
	if not moving or speed<.10: return
	if running:
		run_time += delta.length()/profile.run_reference_speed
	else:
		walk_time += (-1. if back else 1.)*delta.length()/profile.walk_reference_speed

func pose(dead: bool, attacking: bool, hit_duration: float) -> int:
	if dead: return Pose.DEAD
	if attacking: return Pose.ATTACK
	if hit_time<hit_duration: return Pose.HIT
	if not moving: return Pose.IDLE
	return Pose.RUN if running else Pose.WALK
