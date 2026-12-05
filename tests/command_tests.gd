extends SceneTree
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:call_deferred(&"run")

func verify(ok: bool, text: String) -> void:
    checks += 1
    if not ok:
        failures.append(text)
        print("FAIL: ",text)

func run() -> void:
    var b: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(b)
    current_scene = b
    b.set_physics_process(false)
    var stage: BattlefieldLayout = b.field.layout
    var ford_y: float = stage.crossings[stage.ford_index].get_center().y
    var view: Vector2 = b.get_viewport_rect().size
    b._move_camera_to(stage.bounds.end)
    verify(b.camera.position.x > 1000.0 and b.camera.position.y > 750.0,"camera can reach the extended battlefield")
    var extent: Vector2 = view*0.5/b.camera.zoom
    verify((b.camera.position+extent).is_equal_approx(stage.bounds.end),"camera shows the map edge without showing outside terrain")
    b._move_camera_to(stage.bounds.get_center())
    var cursor: Vector2 = view*0.5+Vector2(220,-80)
    var anchor: Vector2 = b.get_canvas_transform().affine_inverse()*cursor
    b._zoom_camera(cursor,1.1)
    verify((b.get_canvas_transform().affine_inverse()*cursor).distance_to(anchor) < 1.0,"wheel zoom keeps the cursor over the same ground")
    b._zoom_camera(view*0.5,0.001)
    var overview: Vector2 = view/b.camera.zoom
    verify(overview.x > stage.bounds.size.x*0.90 and overview.y > stage.bounds.size.y*0.86,"zoom out can show the battlefield overview")
    var all_open: bool = true
    for s: LegionSoldier in b.soldiers:
        if not b.field.terrain_open(s.position) or not b.field.layout.deployment_zones[s.regiment.team].has_point(s.position):all_open = false
    verify(all_open,"all deployed soldiers start on valid terrain inside their team's zone")
    var a: LegionRegiment = b.regiments[0]
    var c: LegionRegiment = b.regiments[1]
    var selection: Array[LegionRegiment] = [c,a]
    var translated: Array[LegionCommand] = FormationPlanner.translate(selection,Vector2(-300,80),Vector2.RIGHT,false)
    verify(translated[0].point-translated[1].point == c.center-a.center,"group move retains relative positions independent of selection order")
    b._select_card(0)
    var add_key: InputEventKey = InputEventKey.new()
    add_key.keycode = KEY_2
    add_key.pressed = true
    add_key.shift_pressed = true
    b._unhandled_input(add_key)
    verify(a.selected and c.selected,"Shift number adds to current selection")
    var line: Array[LegionCommand] = FormationPlanner.line(selection,Vector2(-300,-40),Vector2(-300,300))
    verify(signf(line[1].point.y-line[0].point.y) == signf(a.center.y-c.center.y),"line placement retains neighbours and avoids crossing")
    verify(line[0].front.is_equal_approx(Vector2.RIGHT),"drag direction determines front")
    var total_width: float = float(line[0].columns+line[1].columns)*38.0
    verify(total_width<=380,"drag width is shared by selected regiments")
    a.selected = true
    c.selected = true
    b.issue_order(Vector2(-300,80),Vector2.LEFT)
    var slots_inside_zone: bool = true
    for r: LegionRegiment in [a,c]:
        for index: int in r.living_count():
            var slot: Vector2 = r.destination + FormationPlanner.offset(index,r.columns,r.living_count(),r.desired_facing)
            if not b.field.layout.deployment_zones[0].has_point(slot) or not b.field.terrain_open(slot):
                slots_inside_zone = false
    verify(slots_inside_zone,"cross-river deployment order keeps the complete formation on the defensive bank")
    b.issue_order(Vector2(-230,ford_y+5),Vector2.UP,0,null,true)
    verify(a.commands.size()==1 and c.commands.size()==1,"Shift command queues rather than replacing current move")
    b.issue_order(Vector2(-580,ford_y+5),Vector2.LEFT,0,null,true)
    verify(a.commands.back().point.x<0,"deployment planning preserves a queued cross-river destination")
    a.center = a.destination
    a.settled = true
    var waiting: int = a.commands.size()
    b._advance_regiment(a,1.0/60.0)
    verify(a.commands.size()==waiting,"deployment routes wait for the battle start")
    a.stop()
    verify(a.commands.is_empty() and a.target==null and a.destination==a.center,"halt clears pending route and target")
    var key: InputEventKey = InputEventKey.new()
    key.keycode = KEY_6
    key.pressed = true
    key.ctrl_pressed = true
    b._unhandled_input(key)
    a.selected = false
    c.selected = false
    key.ctrl_pressed = false
    b._unhandled_input(key)
    verify(a.selected and c.selected,"control group save and recall uses selected regiments")
    b.allegiance.set_relation(0,1,BattleAllegiances.Relation.NEUTRAL)
    verify(not b.allegiance.hostile(a,b.regiments[4]),"neutral relation prevents hostile targeting")
    b.allegiance.set_relation(0,1,BattleAllegiances.Relation.HOSTILE)
    verify(b.allegiance.hostile(b.regiments[4],a),"hostility is symmetric")
    verify(b.field.speed_at(Vector2(-510,-172))<1.0 and b.field.ranged_damage_at(Vector2(-510,-172))<1.0,"woods affect movement and ranged damage")
    verify(b.field.march_files(Vector2(0,ford_y+5),Vector2(48,ford_y+5),Vector2.RIGHT,8)<4,"shallow crossing requires a narrow marching column")
    var attacker: LegionSoldier = a.soldiers[0]
    var victim: LegionSoldier = b.regiments[4].soldiers[0]
    var hp: float = victim.health
    attacker.begin_attack(victim,20.0,false)
    a.order(Vector2(-250,90),Vector2.RIGHT)
    attacker.on_native_event("OnAttackHit")
    b.combat.apply_ready_strikes()
    verify(attacker.attack_time==0.0 and victim.health==hp,"a new move cancels windup and prevents the old hit event causing damage")
    # Traverse the actual shallow crossing and complete a second queued command.
    var mover: LegionRegiment = b.regiments[7]
    for r: LegionRegiment in b.regiments:r.withdrawn = r!=mover
    var next_destination: Vector2 = Vector2(395,ford_y+85)
    mover.submit(LegionCommand.create(Vector2(220,ford_y+5),Vector2.RIGHT,4))
    mover.submit(LegionCommand.create(next_destination,Vector2.DOWN,4),true)
    b.started = true
    var narrowest: int = 8
    for frame: int in range(3000):
        b._advance_regiment(mover,1.0/60.0)
        b._advance_soldiers(mover,1.0/60.0)
        if absf(mover.center.x)<120:narrowest = mini(narrowest,mover.travel_columns)
    print("ROUTE STATE: center=",mover.center," destination=",mover.destination," queued=",mover.commands.size()," facing=",mover.facing," settled=",mover.settled," path=",mover.path)
    verify(mover.center.distance_to(next_destination)<20 and mover.commands.is_empty(),"queued route crosses river and completes next destination")
    verify(narrowest<4 and mover.travel_columns==4,"column narrows at crossing and expands after leaving")
    var arrived: int = 0
    for s: LegionSoldier in mover.soldiers:
        if s.position.distance_to(mover.slot(s.slot_index))<45.0:arrived += 1
    verify(arrived>=mover.initial_count-1,"actual soldiers reach their final formation rather than only moving the centre")
    verify(mover.facing.dot(Vector2.DOWN)>0.95,"final facing follows committed order after arrival")
    print("COMMAND RESULT: ",checks-failures.size(),"/",checks," passed; failures=",failures)
    b.free()
    await process_frame
    quit(0 if failures.is_empty() else 1)
