extends SceneTree
var failures: Array[String] = []
var checks: int = 0
var event_count: int = 0

func _initialize() -> void:
    call_deferred(&"run")

func verify(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        failures.append(message)
        if failures.size()<12:print("FAIL ",message)

func component(value: Variant, index: int) -> float:
    if value is Dictionary:
        return float(value[["x","y","z"][index]])
    return float(value)

func source_value(keys: Array, time: float, index: int) -> float:
    if time <= float(keys[0]["time"]):return component(keys[0]["value"],index)
    if time >= float(keys[-1]["time"]):return component(keys[-1]["value"],index)
    for i: int in range(keys.size()-1):
        var a: Dictionary = keys[i]
        var b: Dictionary = keys[i+1]
        if time > float(b["time"]):continue
        var dt: float = float(b["time"])-float(a["time"])
        var u: float = (time-float(a["time"]))/dt
        var x: float = component(a["value"],index)
        var y: float = component(b["value"],index)
        var m: float = component(a["outSlope"],index)
        var n: float = component(b["inSlope"],index)
        return (2*u*u*u-3*u*u+1)*x+(u*u*u-2*u*u+u)*dt*m+(-2*u*u*u+3*u*u)*y+(u*u*u-u*u)*dt*n
    return 0.0

func observe_strike(_strike: LegionStrike) -> void:
    event_count += 1

func run() -> void:
    var battle: LegionBattle = load("res://scenes/battle.tscn").instantiate()
    root.add_child(battle)
    current_scene = battle
    battle.set_physics_process(false)
    battle.field.set_process(false)
    var actor: LegionSoldier = battle.regiments[0].soldiers[0]
    var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/character_maker/conversion_report.json"))
    verify(report["clips"].size()==20,"20 native clips")
    var maximum_position_error: float = 0.0
    var maximum_angle_error: float = 0.0
    for clip_name: String in report["clips"]:
        var clip: Dictionary = report["clips"][clip_name]
        var duration: float = clip["duration"]
        for sample_index: int in range(17):
            var t: float = maxf(0.0,minf(duration-0.000001,duration*float(sample_index)/16.0))
            actor._play_native(StringName(clip_name))
            actor.animation.seek(t,true)
            for track: Dictionary in clip["tracks"]:
                var part: Node2D = actor.get_node("Visual/"+str(track["path"]))
                var kind: String = track["source_kind"]
                var keys: Array = track["source_keys"]
                if kind=="m_PositionCurves":
                    var expected: Vector2 = Vector2(source_value(keys,t,0)*100.0,-source_value(keys,t,1)*100.0)
                    maximum_position_error=maxf(maximum_position_error,part.position.distance_to(expected))
                    verify(part.position.distance_to(expected)<0.035,"position "+clip_name+":"+track["path"])
                elif kind=="m_EulerCurves":
                    var expected: float = -deg_to_rad(source_value(keys,t,2))
                    var error: float = absf(angle_difference(part.rotation,expected))
                    maximum_angle_error=maxf(maximum_angle_error,error)
                    if error>0.001 and failures.size()<3:print("ROT DETAIL ",clip_name," ",track["path"]," t=",t," actual=",part.rotation," expected=",expected)
                    verify(error<0.001,"rotation "+clip_name+":"+track["path"])
                elif kind=="m_ScaleCurves":
                    var expected: Vector2 = Vector2(source_value(keys,t,0),source_value(keys,t,1))
                    verify(part.scale.distance_to(expected)<0.0015,"scale "+clip_name+":"+track["path"])
                elif track["property"]=="self_modulate:a":
                    verify(absf(part.self_modulate.a-source_value(keys,t,0))<0.002,"alpha "+clip_name+":"+track["path"])
    # Source Attack event is at 1.0s. Damage must not happen at the start of the swing.
    actor._play_native(&"Idle")
    actor.strike_ready.connect(observe_strike)
    actor.begin_attack(battle.regiments[4].soldiers[0],10,false)
    var remaining := actor.attack_time
    var recovery := actor.cooldown
    actor.step_visual(2.0)
    verify(actor.attack_time == remaining and actor.cooldown == recovery and event_count == 0, "visual-only refresh cannot advance combat")
    actor.step_battle(0.9)
    verify(event_count==0,"no damage during anticipation")
    actor.step_battle(0.15)
    verify(event_count==1,"source hit event delivered at contact")
    actor.step_battle(0.8)
    verify(event_count==1,"one hit event per attack cycle")
    var pose_time: float = actor.animation.current_animation_position
    for i: int in range(3):await process_frame
    verify(is_equal_approx(pose_time,actor.animation.current_animation_position),"manual animation clock does not advance while paused")
    actor._play_native(&"Walk")
    actor.animation.seek(0.25,true)
    actor._play_native(&"Idle")
    verify(actor.get_node("Visual/HandRight/Sword").position.distance_to(Vector2(4.100007,-2.599996))<0.01,"state reset removes previous weapon pose")
    actor.receive_hit(999,actor.position-Vector2(100,0))
    actor.step_visual(0.3)
    verify(actor.animation.current_animation_position>0.29,"dead unit still advances death animation")
    var gravestone: Sprite2D = actor.get_node("Visual/Dead/Gravestone")
    verify(is_equal_approx(gravestone.offset.y,-float(gravestone.texture.get_height())*0.5),"original bottom-center sprite pivot retained")
    var last_enemy: LegionSoldier = battle.regiments[4].soldiers[0]
    last_enemy.receive_hit(999,last_enemy.position+Vector2(100,0))
    for i: int in range(4,8):battle.regiments[i].routing=true
    battle.started=true
    battle._check_victory()
    var before: float = last_enemy.animation.current_animation_position
    battle._physics_process(0.5)
    verify(battle.ended and last_enemy.animation.current_animation_position>before+0.49,"last death finishes after victory")
    before=last_enemy.animation.current_animation_position
    battle.tactical_pause=true
    battle._physics_process(0.4)
    verify(is_equal_approx(before,last_enemy.animation.current_animation_position),"pause also freezes post-battle visuals")
    verify(battle.regiments[0].soldiers[1].animation.current_animation==&"Victory","winner uses source victory animation")
    print("NATIVE CURVE ERROR: position ",maximum_position_error," px; rotation ",rad_to_deg(maximum_angle_error)," deg")
    print("RESULT: ",checks-failures.size(),"/",checks," passed; failures=",failures.size())
    battle.free()
    await process_frame
    quit(0 if failures.is_empty() else 1)
