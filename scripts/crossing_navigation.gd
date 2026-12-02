class_name CrossingNavigation
extends RefCounted
## A crossing is a corridor, not a new formation decision at every grid corner.
static func prepare(r: LegionRegiment, field: LegionBattlefield, goal: Vector2) -> void:
    if r.crossing_phase==1 and goal.x*r.crossing_direction< -156.0:
        r.crossing_phase=0
        r.crossing_id=-1
        r.travel_columns=r.columns
    elif r.crossing_phase==2 and goal.x*r.crossing_direction< -156.0:
        r.crossing_direction=-r.crossing_direction
    if r.crossing_phase!=0:return
    if absf(r.center.x)>156.0 and r.center.x*goal.x>0.0 and absf(goal.x)>156.0:return
    var route: PackedVector2Array = field.path_to(r.center,goal)
    var crossing_y: float = 96.0
    var found: bool = false
    var previous: Vector2 = r.center
    for point: Vector2 in route:
        if minf(previous.x,point.x)<128.0 and maxf(previous.x,point.x)>-128.0:
            var fraction: float = clampf(-previous.x/(point.x-previous.x),0.0,1.0) if absf(point.x-previous.x)>0.001 else 0.5
            var intersection: Vector2 = previous.lerp(point,fraction)
            if (intersection.y>12.0 and intersection.y<180.0) or (intersection.y> -365.0 and intersection.y< -285.0):
                crossing_y = -325.0 if intersection.y< -200.0 else 96.0
                found = true
                break
        previous=point
    if not found and absf(r.center.x)>156.0:return
    if not found:crossing_y = -325.0 if r.center.y< -200.0 else 96.0
    r.crossing_id = 1 if crossing_y<0.0 else 0
    r.crossing_y = crossing_y
    r.crossing_direction = 1.0 if goal.x>r.center.x else -1.0
    r.crossing_files = mini(r.columns,2 if r.crossing_id==1 else 4)
    r.crossing_phase = 2 if absf(r.center.x)<156.0 else 1
    r.crossing_front = Vector2(r.crossing_direction,0)
    if absf(r.center.x)<156.0 and absf(r.facing.x)>0.5:
        r.crossing_front = Vector2(signf(r.facing.x),0)
    r.layout_count=maxi(r.layout_count,r.living_count())
    r.travel_columns = r.crossing_files

static func half_depth(r: LegionRegiment) -> float:
    return float(ceili(float(maxi(r.layout_count,r.living_count()))/float(maxi(1,r.crossing_files)))-1)*16.0

static func exit_x(r: LegionRegiment) -> float:
    var files: int = mini(r.columns,maxi(1,r.living_count()))
    var width: float = float(files-1)*19.0
    var depth: float = float(ceili(float(r.living_count())/float(files))-1)*16.0
    var turning_radius: float = Vector2(width,depth).length()
    return maxf(230.0,152.0+maxf(half_depth(r),turning_radius)+32.0)

static func steering_goal(r: LegionRegiment, army: Array[LegionRegiment], goal: Vector2) -> Vector2:
    if r.crossing_phase==0:return goal
    var bank: float = exit_x(r)
    var front: Vector2 = Vector2(r.crossing_direction,0)
    if r.crossing_phase==1:
        var ahead: int = 0
        for other: LegionRegiment in army:
            if other==r or other.team!=r.team or other.withdrawn or other.routing or other.living_count()==0:continue
            if other.crossing_id!=r.crossing_id or other.crossing_phase==0:continue
            if other.crossing_direction!=r.crossing_direction and other.crossing_phase!=2:continue
            var their_distance: float = other.center.distance_to(Vector2(-r.crossing_direction*exit_x(other),r.crossing_y))
            var own_distance: float = r.center.distance_to(Vector2(-r.crossing_direction*bank,r.crossing_y))
            if other.crossing_phase==2 or their_distance<own_distance-1.0 or (absf(their_distance-own_distance)<=1.0 and other.id<r.id):ahead+=1
        var approach: Vector2 = Vector2(-r.crossing_direction*(bank+float(ahead)*120.0),r.crossing_y)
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
        if ahead==0 and not occupied and absf(approach.x+r.crossing_direction*bank)<1.0 and r.center.distance_to(approach)<12.0 and r.settled and r.facing.dot(front)>0.98:
            r.crossing_phase=2
        else:return approach
    var end: Vector2 = Vector2(r.crossing_direction*bank,r.crossing_y)
    # A melee target on the bridge is a contact line; do not march through it.
    if r.target!=null and goal.x*r.crossing_direction<bank:
        end.x = clampf(goal.x,-bank,bank)
    elif r.target==null and absf(goal.x)<152.0 and absf(goal.y-r.crossing_y)<85.0:
        end.x=goal.x
    return end

static func finish_if_clear(r: LegionRegiment) -> bool:
    if r.crossing_phase!=2:return false
    for s: LegionSoldier in r.soldiers:
        if s.alive and s.position.x*r.crossing_direction<152.0:return false
    for i: int in r.living_count():
        var expanded: Vector2 = r.center+FormationPlanner.offset(i,r.columns,r.living_count(),r.desired_facing)
        if expanded.x*r.crossing_direction<152.0:return false
    var needs_reform: bool = r.layout_count!=r.living_count() or r.columns!=r.crossing_files
    r.crossing_phase=0
    r.crossing_id=-1
    r.travel_columns=r.columns
    r.layout_count=r.living_count()
    if needs_reform:r.slot_signature=Vector2i(-1,-1)
    return true
