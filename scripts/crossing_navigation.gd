class_name CrossingNavigation
extends RefCounted
## A crossing is a corridor, not a new formation decision at every grid corner.
static func prepare(r: LegionRegiment, field: LegionBattlefield, goal: Vector2) -> void:
    var layout: BattlefieldLayout = field.layout
    var approach_edge: float = layout.crossing_margin() + 4.0
    var start_offset: float = layout.river_offset(r.center)
    var goal_offset: float = layout.river_offset(goal)
    if r.crossing_phase==1 and goal_offset*r.crossing_direction< -approach_edge:
        r.crossing_phase=0
        r.crossing_id=-1
        r.travel_columns=r.columns
    elif r.crossing_phase==2 and goal_offset*r.crossing_direction< -approach_edge:
        r.crossing_direction=-r.crossing_direction
    if r.crossing_phase!=0:return
    if absf(start_offset)>approach_edge and start_offset*goal_offset>0.0 and absf(goal_offset)>approach_edge:return
    var route: PackedVector2Array = field.path_to(r.center,goal)
    var crossing: int = -1
    var previous: Vector2 = r.center
    for point: Vector2 in route:
        for index: int in layout.crossings.size():
            var corridor: Rect2 = layout.crossings[index]
            var axis_x: float = corridor.get_center().x
            if Geometry2D.segment_intersects_segment(previous,point,Vector2(axis_x,corridor.position.y),Vector2(axis_x,corridor.end.y)) != null:
                crossing = index
                break
        if crossing >= 0:
            break
        previous=point
    if crossing < 0:
        if not layout.river_contains(r.center):return
        crossing = layout.crossing_at(r.center.y)
        if crossing < 0:return
    r.crossing_id = crossing
    r.crossing_x = layout.crossings[crossing].get_center().x
    r.crossing_y = layout.crossings[crossing].get_center().y
    r.crossing_direction = 1.0 if goal_offset>start_offset else -1.0
    r.crossing_files = mini(r.columns,layout.crossing_files[crossing])
    var inside_crossing: bool = absf(start_offset)<approach_edge and layout.crossing_at(r.center.y)==crossing
    r.crossing_phase = 2 if inside_crossing else 1
    r.crossing_front = Vector2(r.crossing_direction,0)
    if inside_crossing and absf(r.facing.x)>0.5:
        r.crossing_front = Vector2(signf(r.facing.x),0)
    r.layout_count=maxi(r.layout_count,r.living_count())
    r.travel_columns = r.crossing_files

static func half_depth(r: LegionRegiment) -> float:
    return float(ceili(float(maxi(r.layout_count,r.living_count()))/float(maxi(1,r.crossing_files)))-1)*16.0

static func exit_x(r: LegionRegiment, bank_edge: float) -> float:
    var files: int = mini(r.columns,maxi(1,r.living_count()))
    var width: float = float(files-1)*19.0
    var depth: float = float(ceili(float(r.living_count())/float(files))-1)*16.0
    var turning_radius: float = Vector2(width,depth).length()
    return bank_edge+maxf(78.0,maxf(half_depth(r),turning_radius)+32.0)

static func steering_goal(r: LegionRegiment, army: Array[LegionRegiment], goal: Vector2, bank_edge: float) -> Vector2:
    if r.crossing_phase==0:return goal
    var bank: float = exit_x(r, bank_edge)
    var front: Vector2 = Vector2(r.crossing_direction,0)
    if r.crossing_phase==1:
        var ahead: int = 0
        for other: LegionRegiment in army:
            if other==r or other.team!=r.team or other.withdrawn or other.routing or other.living_count()==0:continue
            if other.crossing_id!=r.crossing_id or other.crossing_phase==0:continue
            if other.crossing_direction!=r.crossing_direction and other.crossing_phase!=2:continue
            var their_distance: float = other.center.distance_to(Vector2(r.crossing_x-r.crossing_direction*exit_x(other,bank_edge),r.crossing_y))
            var own_distance: float = r.center.distance_to(Vector2(r.crossing_x-r.crossing_direction*bank,r.crossing_y))
            if other.crossing_phase==2 or their_distance<own_distance-1.0 or (absf(their_distance-own_distance)<=1.0 and other.id<r.id):ahead+=1
        var approach: Vector2 = Vector2(r.crossing_x-r.crossing_direction*(bank+float(ahead)*120.0),r.crossing_y)
        # Friendly units holding the entrance still occupy space even if their own
        # destination does not cross the river. Queue behind their physical footprint.
        var occupied: bool = false
        for step: int in range(6):
            occupied=false
            for other: LegionRegiment in army:
                if other==r or other.team!=r.team or other.withdrawn or other.routing or other.living_count()==0:continue
                if absf(other.center.y-r.crossing_y)>90.0:continue
                var other_files: int = maxi(1,other.actual_columns())
                var other_depth: float = float(ceili(float(maxi(other.layout_count,other.living_count()))/float(other_files))-1)*16.0
                if absf(other.center.x-approach.x)<half_depth(r)+other_depth+34.0:
                    occupied=true
                    break
            if not occupied:break
            approach.x-=r.crossing_direction*120.0
        if ahead==0 and not occupied and absf(approach.x-r.crossing_x+r.crossing_direction*bank)<1.0 and r.center.distance_to(approach)<12.0 and r.settled and r.facing.dot(front)>0.98:
            r.crossing_phase=2
        else:return approach
    var end: Vector2 = Vector2(r.crossing_x+r.crossing_direction*bank,r.crossing_y)
    var goal_x: float = goal.x-r.crossing_x
    # A melee target on the bridge is a contact line; do not march through it.
    if r.target!=null and goal_x*r.crossing_direction<bank:
        end.x = r.crossing_x+clampf(goal_x,-bank,bank)
    elif r.target==null and absf(goal_x)<bank_edge and absf(goal.y-r.crossing_y)<85.0:
        end.x=goal.x
    return end

static func finish_if_clear(r: LegionRegiment, bank_edge: float) -> bool:
    if r.crossing_phase!=2:return false
    for s: LegionSoldier in r.soldiers:
        if s.alive and (s.position.x-r.crossing_x)*r.crossing_direction<bank_edge:return false
    for i: int in r.living_count():
        var expanded: Vector2 = r.center+FormationPlanner.offset(i,r.columns,r.living_count(),r.desired_facing)
        if (expanded.x-r.crossing_x)*r.crossing_direction<bank_edge:return false
    var needs_reform: bool = r.layout_count!=r.living_count() or r.columns!=r.crossing_files
    r.crossing_phase=0
    r.crossing_id=-1
    r.travel_columns=r.columns
    r.layout_count=r.living_count()
    if needs_reform:r.slot_signature=Vector2i(-1,-1)
    return true
