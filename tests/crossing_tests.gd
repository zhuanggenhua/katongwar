extends SceneTree
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:call_deferred(&"run")
func verify(ok: bool, label: String) -> void:
    checks+=1
    if not ok:
        failures.append(label)
        print("FAIL: ",label)

func battle() -> LegionBattle:
    var b: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(b)
    current_scene=b
    b.set_physics_process(false)
    b.started=true
    for r: LegionRegiment in b.regiments:r.withdrawn=true
    return b

func place(r: LegionRegiment, point: Vector2) -> void:
    r.withdrawn=false
    r.center=point
    r.destination=point
    r.facing=Vector2.RIGHT if r.team==0 else Vector2.LEFT
    r.desired_facing=r.facing
    r.columns=4
    r.travel_columns=4
    for i: int in r.soldiers.size():
        r.soldiers[i].slot_index=i
        r.soldiers[i].position=r.slot(i)
        r.soldiers[i].simulation_position=r.soldiers[i].position

func tick(b: LegionBattle, active: Array[LegionRegiment], combat: bool = false) -> void:
    for r: LegionRegiment in active:b._advance_regiment(r,1.0/60.0)
    for s: LegionSoldier in b.soldiers:s.simulation_position=s.position
    for r: LegionRegiment in active:b._advance_soldiers(r,1.0/60.0)
    if combat:
        b.combat.apply_ready_strikes()
        b._resolve_combat()

func on_bank(r: LegionRegiment, direction: float) -> bool:
    for s: LegionSoldier in r.soldiers:
        if s.alive and s.position.x*direction<152.0:return false
    return true

func run() -> void:
    var b: LegionBattle = battle()
    var ford_y: float = b.field.layout.crossings[b.field.layout.ford_index].get_center().y
    var r: LegionRegiment = b.regiments[0]
    place(r,Vector2(-400,96))
    r.submit(LegionCommand.create(Vector2(350,96),Vector2.RIGHT,4))
    CrossingNavigation.prepare(r,b.field,r.destination)
    verify(r.crossing_phase==1,"straight bridge segment is detected even with no river waypoint")
    var reversals: int = 0
    var narrowest: int = 4
    for frame: int in range(1800):
        var previous: float = r.soldiers[0].position.x
        tick(b,[r])
        if r.soldiers[0].position.x<previous-0.05:reversals+=1
        narrowest=mini(narrowest,r.travel_columns)
    verify(on_bank(r,1.0) and r.center.distance_to(r.destination)<14.0,"all nine soldiers cross the bridge")
    verify(narrowest==4,"wide bridge keeps four files")
    verify(reversals==0,"straight crossing does not pull soldiers backwards to grid centres")
    var parked: Array[Vector2] = []
    for s: LegionSoldier in r.soldiers:parked.append(s.position)
    for frame: int in range(300):tick(b,[r])
    var drift: float = 0.0
    for i: int in r.soldiers.size():drift=maxf(drift,r.soldiers[i].position.distance_to(parked[i]))
    verify(drift<1.0,"settled formation stays still for five seconds")
    print("BRIDGE: reversals=",reversals," rest drift=",drift)
    b.free()

    b=battle()
    var near: LegionRegiment = b.regiments[1]
    var far: LegionRegiment = b.regiments[0]
    place(near,Vector2(-350,96))
    place(far,Vector2(-650,96))
    near.submit(LegionCommand.create(Vector2(350,96),Vector2.RIGHT,4))
    far.submit(LegionCommand.create(Vector2(500,96),Vector2.RIGHT,4))
    var backwards: bool = false
    for frame: int in range(2400):
        var previous: float = near.center.x
        tick(b,[far,near])
        if near.center.x<previous-0.05:backwards=true
    verify(not backwards,"near high-ID unit is not sent backwards to wait for a far low-ID unit")
    verify(on_bank(near,1.0) and on_bank(far,1.0),"two friendly regiments complete a continuous bridge crossing")
    b.free()

    b=battle()
    r=b.regiments[3]
    place(r,Vector2(-400,ford_y))
    r.submit(LegionCommand.create(Vector2(200,ford_y),Vector2.RIGHT,4))
    var switches: int = 0
    var old_files: int = 4
    var casualty_checked: bool = false
    for frame: int in range(2100):
        tick(b,[r])
        if r.travel_columns!=old_files:switches+=1
        old_files=r.travel_columns
        if not casualty_checked and absf(r.center.x)<50.0:
            var targets: Dictionary[int,Vector2] = {}
            for s: LegionSoldier in r.soldiers:
                if s.slot_index%2==1:targets[s.get_instance_id()]=r.slot(s.slot_index)
            for s: LegionSoldier in r.soldiers:
                if s.slot_index in [0,2,6]:s.alive=false
            r.assign_slots()
            var stable: bool = true
            for s: LegionSoldier in r.soldiers:
                if targets.has(s.get_instance_id()) and r.slot(s.slot_index)!=targets[s.get_instance_id()]:stable=false
            verify(stable,"bridge casualties do not displace other files")
            casualty_checked=true
    verify(casualty_checked,"casualty case actually reaches the middle of the crossing")
    verify(on_bank(r,1.0) and r.crossing_phase==0 and r.travel_columns==4,"near-bank ford destination releases corridor and reforms")
    verify(switches<=2,"ford narrows once and expands once")
    print("FORD: changes=",switches," end=",r.center)
    b.free()

    b=battle()
    r=b.regiments[0]
    place(r,Vector2(-400,96))
    r.submit(LegionCommand.create(Vector2(400,96),Vector2.RIGHT,4))
    var cancelled: bool = false
    var invalid: bool = false
    for frame: int in range(2100):
        if not cancelled and absf(r.center.x)<20.0:
            r.submit(LegionCommand.create(Vector2(-400,96),Vector2.LEFT,4))
            cancelled=true
        tick(b,[r])
        for s: LegionSoldier in r.soldiers:
            if not b.field.terrain_open(s.position):invalid=true
    verify(cancelled and on_bank(r,-1.0) and r.center.x< -380.0,"new order in mid-bridge turns the unit back and reaches the original bank")
    verify(not invalid,"turning back never places a soldier in water")
    b.free()

    b=battle()
    r=b.regiments[3]
    place(r,Vector2(-400,ford_y))
    r.submit(LegionCommand.create(Vector2(350,ford_y),Vector2.RIGHT,4))
    var shore_order: bool = false
    var early_expand: bool = false
    for frame: int in range(2400):
        if not shore_order and r.center.x>168.0:
            r.submit(LegionCommand.create(Vector2(360,ford_y+225),Vector2.DOWN,6))
            shore_order=true
        tick(b,[r])
        if shore_order and not on_bank(r,1.0) and (r.travel_columns!=2 or r.facing.dot(Vector2.RIGHT)<0.98):early_expand=true
    verify(shore_order and not early_expand,"new order near far bank preserves corridor until the real tail clears")
    verify(r.center.distance_to(Vector2(360,ford_y+225))<14.0 and r.travel_columns==6,"shore order eventually completes and reforms on land")
    b.free()

    b=battle()
    r=b.regiments[3]
    place(r,Vector2(-400,ford_y))
    r.submit(LegionCommand.create(Vector2(350,ford_y),Vector2.RIGHT,4))
    var depleted: bool = false
    for frame: int in range(2400):
        if not depleted and absf(r.center.x)<20.0:
            for s: LegionSoldier in r.soldiers:
                if s.slot_index>=2:s.alive=false
            r.assign_slots()
            r.submit(LegionCommand.create(Vector2(-400,ford_y),Vector2.LEFT,4))
            depleted=true
        tick(b,[r])
    verify(depleted and on_bank(r,-1.0) and r.center.x< -380.0,"two survivors can retreat from mid-ford despite an asymmetric layout")
    b.free()

    b=battle()
    r=b.regiments[0]
    place(r,Vector2(-400,96))
    r.submit(LegionCommand.create(Vector2(200,96),Vector2.RIGHT,4))
    var losses: bool = false
    var returned_to_bridge: bool = false
    var released: bool = false
    for frame: int in range(2100):
        if not losses and absf(r.center.x)<20.0:
            for s: LegionSoldier in r.soldiers:
                if s.slot_index in [1,5,2,6]:s.alive=false
            r.assign_slots()
            losses=true
        tick(b,[r])
        if losses and r.crossing_phase==0 and on_bank(r,1.0):released=true
        if released and not on_bank(r,1.0):returned_to_bridge=true
    verify(losses and released and not returned_to_bridge,"wide bridge casualty reform does not pull the cleared tail back into the corridor")
    b.free()

    b=battle()
    r=b.regiments[3]
    place(r,Vector2(-400,ford_y))
    r.submit(LegionCommand.create(Vector2(400,ford_y),Vector2.RIGHT,4))
    var resized: bool = false
    var early_resize: bool = false
    for frame: int in range(2700):
        if not resized and absf(r.center.x)<20.0:
            r.submit(LegionCommand.create(Vector2(400,ford_y),Vector2.RIGHT,1))
            resized=true
        tick(b,[r])
        if resized and r.crossing_phase==2 and r.actual_columns()!=2:early_resize=true
    verify(resized and not early_resize and on_bank(r,1.0) and r.actual_columns()==1,"mid-ford narrow order changes the actual files only after clearing the bank")
    b.free()

    b=battle()
    var holder: LegionRegiment = b.regiments[0]
    r=b.regiments[1]
    place(holder,Vector2(-225,96))
    place(r,Vector2(-500,96))
    holder.stop()
    r.submit(LegionCommand.create(Vector2(450,96),Vector2.RIGHT,4))
    for frame: int in range(900):tick(b,[holder,r])
    verify(r.center.x< -320.0 and holder.center.distance_to(Vector2(-225,96))<1.0,"rear regiment waits outside an allied formation holding the bridge mouth")
    holder.submit(LegionCommand.create(Vector2(-225,320),Vector2.DOWN,4))
    for frame: int in range(2100):tick(b,[holder,r])
    verify(on_bank(r,1.0),"queue resumes after the allied formation clears the entrance")
    b.free()

    b=battle()
    var blue: LegionRegiment = b.regiments[0]
    var red: LegionRegiment = b.regiments[4]
    place(blue,Vector2(-400,96))
    place(red,Vector2(400,96))
    blue.target=red
    red.target=blue
    var collapsed: bool = false
    for frame: int in range(1800):
        tick(b,[blue,red],true)
        if blue.travel_columns<4 or red.travel_columns<4:collapsed=true
    verify(b.statistics["attacks"]>20,"opposing bridge units really engage and hit")
    verify(not collapsed,"bridge melee does not collapse both fronts into a one-file train")
    b.free()
    print("CROSSING RESULT: ",checks-failures.size(),"/",checks," passed; failures=",failures)
    await process_frame
    quit(0 if failures.is_empty() else 1)
