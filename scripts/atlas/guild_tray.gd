extends "res://scripts/atlas/guild_taproom.gd"
## The tray stays level in world space while the carrying hand follows
## the character's facing, including the side views of the taproom.
const Party:=preload("res://scripts/atlas/party.gd")
var carrier: Party.Soldier

func prepare(body: Party.Soldier, light: Material) -> void:
    carrier=body
    name="ServiceTray"
    scale=Vector3.ONE*.83
    process_priority=101
    drum(Vector3.ZERO,.347,.37,.065,EDGING)
    drum(Vector3.UP*.05,.376,.376,.025,HONEY)
    drum(Vector3.UP*.075,.343,.343,.008,OAK)
    _mug(Vector3(-.126,.083,-.064))
    var roll:=Vector3(.147,.168,.114)
    _round(roll,Vector3(.159,.1,.114),Color("e79438"))
    for x in [-.06,.025]:
        beam(roll+Vector3(x,.086,-.041),roll+Vector3(x+.031,.09,.038),.013,.016,CREAM)
    finish()
    get_child(-1).material_override=light
    _process(0.)

func _process(_delta: float) -> void:
    if not is_visible_in_tree(): return
    if carrier.frame<0: return
    var grip:=carrier.poses.grip[carrier.frame]
    var facing:=carrier.body.basis
    # Rest the near rim on the off-hand. Project the depth offset onto
    # the floor so the tray stays level even in the overhead plan.
    position=facing.x*(grip.x+.304)+Vector3.UP*(grip.y+.224)
    position+=Vector3(facing.z.x,0,facing.z.z).normalized()*.17
