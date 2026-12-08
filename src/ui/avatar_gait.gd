class_name AvatarGait
extends RefCounted

const STANCE: float = 0.58
const WALK_CYCLE: float = 64.0
const RUN_CYCLE: float = 72.0

static func foot(cycle: float, distance: float, clearance: float) -> Vector2:
	var phase: float = fposmod(cycle,1.0)
	var reach: float = distance*STANCE*0.5
	if phase<=STANCE:
		return Vector2(reach-distance*phase,0.0)
	var swing: float = (phase-STANCE)/(1.0-STANCE)
	var tangent: float = -distance*(1.0-STANCE)
	var transition: float = swing*(1.0-swing)*(1.0-2.0*swing)
	var lift: float = sin(swing*PI)
	return Vector2(lerpf(-reach,reach,smoothstep(0.0,1.0,swing))+tangent*transition,lift*lift*clearance)

static func direction_of(travel: Vector2, previous: int) -> int:
	var horizontal: bool = absf(travel.x)>absf(travel.y)*(0.81 if previous>=2 else 1.23)
	return (2 if travel.x<0.0 else 3) if horizontal else (1 if travel.y<0.0 else 0)

static func steady_bearing(previous: Vector2,travel: Vector2,delta: float) -> Vector2:
	var direction: Vector2 = travel.normalized()
	if previous.is_zero_approx() or previous.dot(direction)<-0.35:
		return direction
	return previous.lerp(direction,1.0-exp(-delta*20.0)).normalized()
