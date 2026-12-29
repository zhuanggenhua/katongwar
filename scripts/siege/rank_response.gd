extends RefCounted
## 单兵只决定沿进攻方向希望走多远。净空、碰撞、地形由各通路作最后裁决。
## 正数是向敌方迈步，负数是退让。每次只读同伴上一个物理步的速度。
enum Duty { MARCH, WAIT, FOLLOW, REPLACE, FIGHT }
var duty := Duty.MARCH
# 上层仍每步检查伤害和占位。未接手目标的步兵按个人观察时刻搜索供自己进攻的空位。
const SCAN_STEPS := 11
var _scan_slot := 0
var _checked := -1
var _pace := 0.
var _waiting := false
var _readiness: float

func _init(training: float) -> void:
	_readiness = clampf(training,0.,1.)

func assign(index: int) -> void:
	_scan_slot = (index*7)%SCAN_STEPS

func observing(tick: int) -> bool:
	return (tick+_scan_slot)%SCAN_STEPS==0

# 只有真正进入射程才开始算收步时间。已接战者不用等待下一轮观察。
func ready_to_strike(tick: int, speed: float) -> bool:
	var braked := speed<=2.45 or (_checked>=0 and tick-_checked==SCAN_STEPS)
	_checked = tick
	return braked

# room 已经扣除实际脚距。前排一次探身不足以释放岗位，连续前移或减员才会引起跟进。
func follow(room: float, ahead: float, speed: float, top: float, pitch: float, dt: float, support: bool, clearance := .095) -> float:
	var close := maxf(0.,ahead)
	_pace = move_toward(_pace,close,dt*(10. if close<_pace else 6.))
	var spare := pitch*(.165 if support else clearance)
	var start := spare+pitch*(.18 if support else .13)
	if room<=spare+.025:
		_waiting = true
	elif room>=start or (_pace>.84 and room>spare+.07):
		_waiting = false
	var target := 0.
	if _waiting:
		duty = Duty.WAIT
		# 前人后退时，等回身余地确实缩小才让半步。保留硬碰撞作最后限位。
		if support and room<spare*.72 and (ahead<-.28 or speed<-.05):
			var back := minf(top,(spare-room)*5.2)
			return move_toward(minf(0.,speed),-back,dt*10.)*dt
	else:
		duty = Duty.FOLLOW
		# 身前人在跑时随速追上。停下后只走到自己的制动点，给前排留回身空间。
		var gap := maxf(0.,room-spare)
		var lead := _pace*smoothstep(.025,.35,gap)
		target = minf(top,gap*3.6+lead)
	var rate := (12.+_readiness*6.) if speed>target else (6.+_readiness*4.)
	return minf(maxf(0.,room),move_toward(maxf(0.,speed),target,rate*dt)*dt)

# 门防预留一小段可压缩排距。退让只取决于身前一人的上步速度和本排余量。
# 第一排探身时不跟，持续压缩时从第二排开始分段传递，补上真正的空位仍走常规跟随。
const BRACE_ROOM := .27
const REAR_ROOM := .34

func shield_step(room: float,ahead: float,speed: float,top: float,pitch: float,dt: float,second: bool) -> float:
	var clearance := BRACE_ROOM if second else REAR_ROOM
	var rest := pitch*clearance
	var step := follow(room,ahead,speed,top,pitch,dt,false,clearance)
	var compression := rest-room
	if compression<=pitch*.09 or (ahead>=-.08 and speed>=-.05):
		return step
	var weight := smoothstep(.09*pitch,rest,compression)
	# 后排有更大的纵深，主要根据排距收缩量退步，滤掉前兵短时间的速度起伏。
	var retreat := minf(top,weight*(compression*3.6+maxf(0.,-ahead)*.42))
	var rate := 15. if second else 9.
	return lerpf(minf(speed,0.),-retreat,1.-exp(-rate*dt))*dt

# 顶替阵亡者时先制动再进入接敌距离，出招期间只许小步探身，不能跟着空位冲刺。
func front(space: float, speed: float, top: float, committed: bool, dt: float) -> float:
	if duty==Duty.FOLLOW or duty==Duty.WAIT:
		_pace = 0.
		_waiting = false
	duty = Duty.REPLACE if space>.5 else Duty.FIGHT
	var cap := minf(top,.92) if committed else top
	var target := clampf(space*5.6,-top,cap)
	var pace := move_toward(speed,target,(14. if speed>target else 7.+_readiness*4.)*dt)
	if committed: pace = minf(pace,cap)
	return clampf(pace*dt,minf(0.,space),maxf(0.,space))

func release() -> void:
	duty = Duty.MARCH
	_pace = 0.
	_waiting = false
