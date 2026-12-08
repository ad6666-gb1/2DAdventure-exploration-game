class_name EncounterMotion
extends RefCounted

const ART: String = "res://assets/sprites/enemies/motion/"
const PAINTED_ART: String = "res://assets/sprites/enemies/authored/"
const POSES: Array[String] = ["idle","walk","run","warn","attack","hurt","sleep","eat"]
const FRAMES: int = 16
const BASELINE: float = 117.0
const DRAW_HEIGHT: float = 82.0
const WALK_STRIDE: float = 0.76
const RUN_STRIDE: float = 0.99
const PROJECTION: String = "res://config/creature_gait_projection.json"
static var authored_steps: Dictionary = {}
static var projection_loaded: bool = false
static var painted_availability: Dictionary = {}
var pose: String = "idle"
var previous_action: String = "idle"
var heading: int = 0
var frame: int = 0
var phase: float = 0.0
var timer: float = 0.0
var reaction_left: float = 0.0
var strike_left: float = 0.0
var speed: float = 0.0
var moving_left: float = 0.0
var bearing: Vector2 = Vector2.ZERO

static func texture_path(kind: String, animation: String) -> String:
	var painted: String = PAINTED_ART+"%s_%s.png" % [kind,animation]
	return painted if _has_painting(painted) else baked_texture_path(kind,animation)

static func baked_texture_path(kind: String, animation: String) -> String:
	return ART+"%s_%s.png" % [kind,animation]

static func defeat_path(kind: String) -> String:
	var name: String = "down_"+kind+".png"
	var painted: String = PAINTED_ART+name
	return painted if _has_painting(painted) else FieldOutcome.ART+name

static func _has_painting(path: String) -> bool:
	if not painted_availability.has(path):
		painted_availability[path] = ResourceLoader.exists(path,"Texture2D")
	return bool(painted_availability[path])

static func painted_defeat_shadow(heading: int, progress: float, fit: float) -> Dictionary:
	var settle: float = smoothstep(0.32,0.82,progress)
	var view: int = clampi(heading,0,3)
	var motion: Vector2 = [Vector2(0,0.55),Vector2(0,-0.55),Vector2.LEFT,Vector2.RIGHT][view]
	var angle: float = [0.06,-0.06,-0.12,0.12][view]
	return {"offset":motion*5.0*settle*fit,"width":lerpf(19.7,28.0,settle)*fit,
		"depth":lerpf(0.32,0.40,settle),"angle":angle*settle,"alpha":1.0-smoothstep(0.81,1.0,progress)}

static func step_art_distance(kind: String,direction: int,running: bool) -> float:
	if not projection_loaded:
		projection_loaded = true
		if FileAccess.file_exists(PROJECTION):
			var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROJECTION))
			if source is Dictionary:
				authored_steps = source
	var views: Array = authored_steps.get(kind,[])
	if direction>=0 and direction<views.size():
		var extents: Array = views[direction]
		if extents.size()==2:
			return maxf(.1,float(extents[1 if running else 0]))
	var short_step: float = .73 if kind in ["crab","crawler","shell"] else 1.0
	return DRAW_HEIGHT*(RUN_STRIDE if running else WALK_STRIDE)*short_step

func advance(row: Dictionary, travel: Vector2, delta: float, normal_speed: float, cell_height: float) -> void:
	var action: String = str(row.get("action","idle"))
	var dash: bool = action=="run" and (row.has("dash") or bool(row.get("charging",false)))
	if dash:
		strike_left = 0.0
	elif action=="attack" and row.has("attack_left"):
		strike_left = maxf(0.0,float(row.attack_left))
	elif action=="attack" and previous_action!="attack":
		strike_left = 0.38
	if float(row.get("flash",0.0))>0.03:
		reaction_left = maxf(reaction_left,0.15)
	previous_action = action
	var distance: float = travel.length()
	speed = lerpf(speed,distance/maxf(delta,0.001),1.0-exp(-delta*15.0))
	var moving: bool = action in ["walk","run"] and distance>delta*2.7
	moving_left = 0.08 if moving else maxf(0.0,moving_left-delta)
	if action in ["warn","attack"] and row.has("target_x"):
		var aim: Vector2 = Vector2(float(row.target_x)-float(row.x),float(row.target_y)-float(row.y))
		if aim.length_squared()>1.0:
			heading = AvatarGait.direction_of(aim,heading)
	elif moving and distance>0.055:
		bearing = AvatarGait.steady_bearing(bearing,travel,delta)
		heading = AvatarGait.direction_of(bearing,heading)
	var desired: String = "idle"
	if reaction_left>0.0:
		desired = "hurt"
	elif strike_left>0.0:
		desired = "attack"
	elif action in ["warn","sleep","eat","hurt"]:
		desired = action
	elif action in ["walk","run"] and moving_left>0.0:
		var sprinting: bool = action=="run" or speed>normal_speed*(1.08 if pose=="run" else 1.20)
		desired = "run" if sprinting else "walk"
		if pose in ["walk","run"] and moving and desired!=pose:
			var stride: float = maxf(3.0,cell_height*step_art_distance(str(row.get("kind","")),heading,pose=="run")/DRAW_HEIGHT)
			if floori(phase*2.0)==floori((phase+distance/stride)*2.0):
				desired = pose
	if pose!=desired:
		pose = desired
		timer = 0.0
	timer += delta
	strike_left = maxf(0.0,strike_left-delta)
	reaction_left = maxf(0.0,reaction_left-delta)
	var pace: float
	match pose:
		"walk","run":
			var stride: float = maxf(3.0,cell_height*step_art_distance(str(row.get("kind","")),heading,pose=="run")/DRAW_HEIGHT)
			phase = fposmod(phase+distance/stride,1.0)
			pace = phase
		"warn":
			var duration: float = maxf(0.10,float(row.get("warning_duration",0.49)))
			if row.has("windup"):
				var elapsed: float = clampf(duration-float(row.windup),0.0,duration)
				timer = clampf(timer,elapsed,elapsed+0.06)
			pace = minf(0.999,timer/duration)
		"attack","hurt":
			var duration: float = maxf(0.13,float(row.get("attack_duration",0.38))) if pose=="attack" else 0.16
			if pose=="attack" and row.has("attack_left"):
				var elapsed: float = clampf(duration-float(row.attack_left),0.0,duration)
				timer = clampf(timer,elapsed,elapsed+0.075)
			pace = minf(0.999,timer/duration)
		"sleep": pace = fposmod(timer*0.51,1.0)
		"eat":
			var duration: float = maxf(0.65,float(row.get("eat_duration",1.9)))
			if row.has("eat_left"):
				var elapsed: float = clampf(duration-float(row.eat_left),0.0,duration)
				timer = clampf(timer,elapsed,elapsed+0.075)
			pace = minf(0.999,timer/duration)
		_: pace = fposmod(timer*0.73,1.0)
	frame = mini(FRAMES-1,floori(pace*FRAMES))
