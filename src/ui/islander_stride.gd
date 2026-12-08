class_name IslanderStride
extends RefCounted

const HEIGHT: float = 64.0
const SOLE: float = 217.0/224.0
const SIDE_COLUMNS: int = 12
const ROWS: PackedFloat32Array = [0.0,0.13,0.27,0.36,0.43,0.50,0.56,0.62,0.68,
	0.71,0.74,0.77,0.80,0.825,0.85,0.88,0.91,0.94,0.96875,1.0]

static var coordinates: PackedVector2Array = []
static var triangles: PackedInt32Array = []

# Distances in the walk cycle belong to the ground plane. The lift lives on a
# separate axis. Keeping them independent also plants feet in front/back views.
static func sole_motion(phase: float, stride: float, clearance: float, heading: int) -> Vector2:
	var path: Vector2 = AvatarGait.foot(phase,stride,clearance)
	match heading:
		0: return Vector2(0.0,path.x-path.y)
		1: return Vector2(0.0,-path.x-path.y)
		_: return Vector2(path.x,-path.y)

static func draw(canvas: CanvasItem, person: String, at: Vector2, scale_by: float,
		heading: int, phase: float, running: bool, amplitude: float, stride: float) -> bool:
	var view: int = mini(heading,2)
	var artwork: Texture2D = AvatarArtwork.figure({},view,person)
	var ankle_uv: Vector2 = AvatarArtwork.soles(AvatarArtwork.figure_name({},view,person))
	return draw_figure(canvas,artwork,ankle_uv,at,scale_by,heading,phase,running,amplitude,stride)

static func draw_figure(canvas: CanvasItem, artwork: Texture2D, ankle_uv: Vector2, at: Vector2, scale_by: float,
		heading: int, phase: float, running: bool, amplitude: float, stride: float, tone: Color=Color.WHITE) -> bool:
	if artwork==null:
		return false
	var view: int = mini(heading,2)
	if coordinates.is_empty():
		_build_mesh()
	var width: float = HEIGHT*float(artwork.get_width())/float(artwork.get_height())
	var ankle_x: Vector2 = (ankle_uv-Vector2.ONE*0.5)*width
	var cycle: float = phase*TAU
	var run: float = float(running)
	var strength: float = clampf(amplitude,0.0,1.0)
	var first: Vector2 = contact_step(phase,stride,running,heading)*strength
	var second: Vector2 = contact_step(phase+0.5,stride,running,heading)*strength
	if view==2:
		var neutral: float = (ankle_x.y-ankle_x.x)*0.44*strength
		first.x += neutral
		second.x -= neutral
	var boots: Array[Vector2] = [first,second]
	# Peak trunk height at the passing pose, lower when the next heel takes weight.
	var weight: float = -sin(cycle)
	var load: float = (cos(cycle*2.0)+1.0)*0.5
	var pelvis_drop: float = lerpf(-0.45,0.65+run*0.32,load)*strength
	for side: int in range(2):
		pelvis_drop = maxf(pelvis_drop,_reach_adjustment(ankle_x[side],side,view,boots[side]))
	var waist: Vector2 = Vector2(0,-17.5)
	var mirror: float = -1.0 if heading==2 else 1.0
	canvas.draw_set_transform(at,0.0,Vector2(mirror*scale_by,scale_by))
	var split: float = (ankle_uv.x+ankle_uv.y)*0.5
	var order: Array[int] = [0,1]
	if view!=2 and first.y>second.y:
		order.reverse()
	for side: int in order:
		var vertices: PackedVector2Array = []
		var ink: PackedVector2Array = []
		vertices.resize(coordinates.size())
		ink.resize(coordinates.size())
		var left: float = 0.0 if side==0 else split
		var right: float = split if side==0 else 1.0
		var angle: float = boot_pitch(phase+side*0.5,running)*strength if view==2 else 0.0
		var fit: Dictionary = leg_chain(ankle_x[side],side,view,boots[side],angle,strength,pelvis_drop)
		for index: int in range(coordinates.size()):
			var unit: Vector2 = coordinates[index]
			var uv: Vector2 = Vector2(lerpf(left,right,unit.x),unit.y)
			ink[index] = uv
			var local: Vector2 = Vector2((uv.x-0.5)*width,(uv.y-SOLE)*HEIGHT)
			var shoulder: float = smoothstep(0.38,0.59,uv.y)*(1.0-smoothstep(0.71,0.88,uv.y))
			var upper: float = 1.0-smoothstep(0.41,0.74,uv.y)
			var hair: float = 1.0-smoothstep(0.22,0.51,uv.y)
			var lean: float = (0.95+run*2.05) if view==2 else weight*(0.96+run*0.45)
			var bob: float = pelvis_drop*lerpf(0.32,0.96,smoothstep(0.40,0.72,uv.y))
			var sway: Vector2 = Vector2(lean*upper+cos(cycle-0.35)*hair*0.37,bob)
			var turn: float = 0.033+0.022*run
			sway += ((local-waist).rotated(-weight*turn)-(local-waist))*shoulder
			var outside: float = smoothstep(0.15,0.32,absf(uv.x-0.5))
			var sleeve: float = smoothstep(0.49,0.63,uv.y)*(1.0-smoothstep(0.73,0.86,uv.y))*outside
			var arm: float = -cos(cycle-0.17)*(-0.8 if uv.x>split else 1.0)
			var sleeve_swing: Vector2 = Vector2(arm*(3.5+run*2.0),-absf(arm)*(1.5+run*1.4)) if view==2 else Vector2(arm*1.35,arm*(3.2+run*1.55))
			var cloth: float = smoothstep(0.59,0.73,uv.y)*(1.0-smoothstep(0.79,0.90,uv.y))*outside
			var hem: Vector2 = Vector2(sin(cycle-0.70)*(2.6+run*1.7),cos(cycle*2.0-0.9)*1.15)*cloth
			var garment: Vector2 = local+(sway+sleeve_swing*sleeve+hem)*strength
			vertices[index] = garment.lerp(leg_point(local,fit),smoothstep(0.685,0.815,uv.y))
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),triangles,vertices,PackedColorArray([tone]),
			ink,PackedInt32Array(),PackedFloat32Array(),artwork.get_rid())
	canvas.draw_set_transform(Vector2.ZERO)
	return true

static func boot_point(point: Vector2, pivot: Vector2, travel: Vector2, pitch: float) -> Vector2:
	return pivot+(point-pivot).rotated(pitch)+travel

static func contact_step(phase: float, stride: float, running: bool, heading: int) -> Vector2:
	var painted_stride: float = minf(stride*(0.69 if running else 0.64),39.0 if running else 29.0)
	var path: Vector2 = AvatarGait.foot(phase,painted_stride,5.35 if running else 3.45)
	match heading:
		0: return Vector2(0,path.x*.27-path.y*.76)
		1: return Vector2(0,-path.x*.27-path.y*.76)
		_: return Vector2(path.x,-path.y)

static func _leg_rest(x: float, side: int, view: int) -> Array[Vector2]:
	var hip: Vector2 = Vector2(x*0.87,-16.5)
	var hinge: Vector2 = Vector2(x+(1.8 if view==2 else (0.25 if side==0 else -0.25)),-10.15)
	var ankle: Vector2 = Vector2(x,-4.95)
	return [hip,hinge,ankle]

static func _reach_adjustment(x: float, side: int, view: int, reach: Vector2) -> float:
	var rest: Array[Vector2] = _leg_rest(x,side,view)
	var full: float = rest[0].distance_to(rest[1])+rest[1].distance_to(rest[2])-0.24
	var shift: float = rest[2].x+reach.x-rest[0].x
	return rest[2].y+reach.y-rest[0].y-sqrt(maxf(0.1,full*full-shift*shift))

static func leg_chain(x: float, side: int, view: int, reach: Vector2, pitch: float, gait: float,
		pelvis_drop: float=0.0) -> Dictionary:
	var rest: Array[Vector2] = _leg_rest(x,side,view)
	var hip: Vector2 = rest[0]
	var hinge: Vector2 = rest[1]
	var ankle: Vector2 = rest[2]
	var heel: Vector2 = Vector2(-2.8,4.95).rotated(pitch)
	var toe: Vector2 = Vector2(3.65,4.95).rotated(pitch)
	var goal: Vector2 = ankle+reach-Vector2(0,maxf(heel.y,toe.y)-4.95)
	var upper: float = hip.distance_to(hinge)
	var lower: float = hinge.distance_to(ankle)
	var root: Vector2 = hip+Vector2(0,pelvis_drop)
	var pole: Vector3 = Vector3.RIGHT if view==2 else Vector3(-0.12 if side==0 else 0.12,0,1)
	var solved: Array[Vector3] = HeroBodyRig.solve_arm(Vector3(root.x,root.y,0),Vector3(goal.x,goal.y,0),
		upper,lower,pole)
	var pelvis: Vector2 = hip.lerp(HeroBodyRig.orthographic(solved[0]),gait)
	var knee: Vector2 = hinge.lerp(HeroBodyRig.orthographic(solved[1]),gait)
	var sole: Vector2 = ankle.lerp(HeroBodyRig.orthographic(solved[2]),gait)
	return {"hip":hip,"hinge":hinge,"ankle":ankle,"pelvis":pelvis,"knee":knee,"sole":sole,"pitch":pitch,
		"thigh_angle":(hinge-hip).angle_to(knee-pelvis),"shin_angle":(ankle-hinge).angle_to(sole-knee)}

static func leg_point(point: Vector2, fit: Dictionary) -> Vector2:
	var thigh: Vector2 = fit.pelvis+(point-Vector2(fit.hip)).rotated(fit.thigh_angle)
	var shin: Vector2 = fit.knee+(point-Vector2(fit.hinge)).rotated(fit.shin_angle)
	var toe: Vector2 = boot_point(point,fit.ankle,Vector2(fit.sole)-Vector2(fit.ankle),fit.pitch)
	return thigh.lerp(shin,smoothstep(-13.0,-8.1,point.y)).lerp(toe,smoothstep(-9.0,-6.7,point.y))

static func boot_pitch(phase: float, running: bool) -> float:
	var step: float = fposmod(phase,1.0)
	var heel: float = -0.14*(1.0-smoothstep(0.0,0.12,step))
	var toe: float = smoothstep(0.47,0.61,step)*(1.0-smoothstep(0.61,0.76,step))*0.20
	var swing: float = -smoothstep(0.77,0.98,step)*0.14
	return (heel+toe+swing)*(1.27 if running else 1.0)

static func _build_mesh() -> void:
	var pitch: int = SIDE_COLUMNS+1
	for y: int in range(ROWS.size()):
		for x: int in range(pitch):
			coordinates.append(Vector2(float(x)/SIDE_COLUMNS,ROWS[y]))
			if x<SIDE_COLUMNS and y+1<ROWS.size():
				var index: int = y*pitch+x
				triangles.append_array(PackedInt32Array([index,index+1,index+pitch,index+1,index+pitch+1,index+pitch]))
