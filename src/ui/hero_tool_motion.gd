class_name HeroToolMotion
extends RefCounted

const PATH: String = "res://assets/sprites/characters/tools/"
# time, grip x/y offset, tool degrees, upper-body lean, knee bend
const TRACKS: Dictionary = {
	"axe": [[0,0,0,49,0,0],[.12,-3,-6,9,-1,.5],[.29,-7,-18,-102,-3,1],[.42,-8,-20,-110,-3,1.6],[.47,-2,-17,-55,-1,2],[.55,12,4,117,3,4],[.63,14,8,139,4,5],[.78,6,5,97,2,2.2],[1,0,0,49,0,0]],
	"pick": [[0,0,0,46,0,0],[.14,-1,-8,14,-1,.8],[.29,-3,-22,-63,-2,1.8],[.43,-4,-23,-76,-2,2],[.49,3,-13,19,1,2.6],[.56,13,5,131,4,5],[.66,12,7,143,4,6],[.79,4,1,83,1,2],[1,0,0,46,0,0]],
	"hoe": [[0,0,0,48,0,0],[.17,2,-10,0,-1,1],[.32,1,-8,42,0,2],[.45,13,8,131,3,6],[.61,8,10,147,3,6],[.76,1,6,120,1,3],[1,0,0,48,0,0]],
	"water": [[0,0,0,-5,0,0],[.16,4,-4,-11,0,1],[.33,9,-5,16,1,2],[.48,12,-3,47,3,4],[.66,12,-2,55,3,4],[.80,8,0,21,2,2],[1,0,0,-5,0,0]],
	"plant": [[0,0,0,-2,0,0],[.16,-1,-5,-18,-1,1],[.31,7,-8,14,1,2],[.45,14,1,78,2,5],[.58,16,3,86,3,5.5],[.77,7,2,28,1,3],[1,0,0,-2,0,0]],
	"fertilize": [[0,0,0,0,0,0],[.18,-4,-7,-15,-1,2],[.34,4,-7,20,1,2],[.46,12,2,77,3,3],[.60,15,4,102,3,5],[.76,9,5,64,2,3],[1,0,0,0,0,0]],
	"harvest": [[0,0,0,37,0,0],[.16,-2,-2,19,0,3],[.31,1,3,41,1,6],[.45,13,10,116,4,8],[.58,7,8,151,2,7],[.75,2,0,83,1,4],[1,0,0,37,0,0]],
	"hand": [[0,0,0,0,0,0],[.19,1,-2,0,1,3],[.34,7,4,0,3,7],[.45,13,11,0,5,9],[.58,11,6,0,3,7],[.78,3,-3,0,1,3],[1,0,0,0,0,0]],
	"melee": [[0,0,0,9,0,0],[.18,-5,-7,-38,-1,1],[.37,-12,-12,-110,-4,2],[.44,-11,-12,-103,-4,3],[.52,14,-1,67,4,5],[.62,17,5,128,5,5],[.82,6,3,76,2,2],[1,0,0,9,0,0]],
	"ranged": [[0,0,0,22,0,0],[.18,5,-6,1,0,1],[.36,12,-11,-22,-1,2],[.47,10,-12,-28,-2,2],[.52,15,-11,-23,1,2],[.66,13,-10,-19,1,1],[.83,6,-4,4,1,1],[1,0,0,22,0,0]],
	"magic": [[0,0,0,13,0,0],[.19,-4,-8,-17,-1,1],[.36,-6,-19,-70,-4,2],[.44,-4,-20,-63,-3,2],[.52,14,-6,69,4,4],[.66,13,-3,78,4,4],[.84,6,-1,45,1,1],[1,0,0,13,0,0]],
	"unarmed": [[0,0,0,0,0,0],[.22,-5,-5,0,-2,1],[.39,-8,-9,0,-3,2],[.52,17,-8,0,5,3],[.60,13,-8,0,4,3],[.73,6,-5,0,1,2],[1,0,0,0,0,0]],
	"eat": [[0,0,0,6,0,0],[.18,-2,-5,3,0,0],[.42,-8,-17,-16,0,0],[.59,-9,-18,-21,0,0],[.70,-9,-17,-12,0,0],[.86,-4,-8,0,0,0],[1,0,0,6,0,0]],
}
const LENGTHS: Dictionary = {"axe":38.0,"pick":36.0,"hoe":35.0,"water":26.0,"plant":17.0,"fertilize":17.0,"harvest":28.0,
	"melee":32.0,"ranged":32.0,"magic":45.0,"eat":14.0,"torch":30.0,"item":17.0,"spear":41.0,"crossbow":30.0}
const GRIPS: Dictionary = {"axe":Vector2(.17,.82),"pick":Vector2(.50,.81),"hoe":Vector2(.15,.82),
	"water":Vector2(.11,.43),"plant":Vector2(.28,.54),"fertilize":Vector2(.28,.56),"harvest":Vector2(.24,.82),
	"melee":Vector2(.37,.75),"ranged":Vector2(.48,.47),"magic":Vector2(.42,.70),"eat":Vector2(.49,.76),
	"torch":Vector2(.40,.72),"item":Vector2(.45,.72),"spear":Vector2(.49,.61),"crossbow":Vector2(.38,.67)}
const DEPTH: Dictionary = {"axe":8.2,"pick":9.5,"hoe":7.0,"water":5.5,"plant":6.7,"fertilize":7.8,"harvest":6.4,"hand":6.4}
static var textures: Dictionary = {}

static func texture_path(kind: String) -> String:
	match kind:
		"melee": return "res://assets/sprites/items/starter_sword.png"
		"ranged": return "res://assets/sprites/items/bronze_bow.png"
		"magic": return "res://assets/sprites/items/bronze_staff.png"
		"eat": return "res://assets/sprites/items/berry.png"
	return PATH+kind+".png"

static func contact_time(kind: String) -> float:
	match kind:
		"axe": return 0.55
		"pick": return 0.56
		_: return 0.45

static func resolved(kind: String, item: String, progress: float, target: Vector2) -> Dictionary:
	if kind!="till_plant":
		return {"kind":kind,"item":item,"elapsed":progress,"target":target}
	const SWITCH: float = 0.57
	var preparing: bool = progress<SWITCH
	return {"kind":"hoe" if preparing else "plant","item":item if preparing else "",
		"elapsed":progress/SWITCH if preparing else (progress-SWITCH)/(1.0-SWITCH),"target":target}

static func sample(kind: String, progress: float) -> Dictionary:
	var track: Array = TRACKS.get(kind,TRACKS.hand)
	var t: float = clampf(progress,0,1)
	for index: int in range(1,track.size()):
		var after: Array = track[index]
		if t>float(after[0]):
			continue
		var before: Array = track[index-1]
		var unit: float = smoothstep(float(before[0]),float(after[0]),t)
		var depth: float = 0.0
		if t>0.0 and t<1.0:
			depth = float(DEPTH.get(kind,6.4))*(smoothstep(.21,.46,t)*(1.0-smoothstep(.56,1.0,t))-.27*sin(PI*smoothstep(0.0,.33,t)))
		return {"grip":Vector2(lerpf(before[1],after[1],unit),lerpf(before[2],after[2],unit)),
			"angle":deg_to_rad(lerpf(before[3],after[3],unit)),"lean":lerpf(before[4],after[4],unit),"bend":lerpf(before[5],after[5],unit),"depth":depth}
	return {"grip":Vector2.ZERO,"angle":0.0,"lean":0.0,"bend":0.0,"depth":0.0}

static func carry(data: Dictionary,view: int) -> Dictionary:
	var swing: float = sin(float(data.get("step",0.0))*TAU)*float(data.get("gait",0.0))
	var idle: float = sin(float(data.get("elapsed",0.0))*2.4)*0.42
	var upright: bool = str(data.get("prop","item")) in ["torch","spear","magic"]
	return {"grip":Vector2(3.1+swing*2.8,-3.5+idle-absf(swing)*1.6),
		"angle":deg_to_rad((-12.0 if upright else 26.0)+swing*8.0),
		"lean":swing*.32,"bend":0.0,"depth":-2.0 if view==1 else 2.0,"head_nod":idle*.45}

static func directed(track: Dictionary,kind: String,view: int,progress: float) -> void:
	if kind=="carry":
		return
	if kind=="eat":
		var bite: float = smoothstep(.25,.47,progress)*(1.0-smoothstep(.69,.88,progress))
		track.head_nod = bite*(0.74 + sin(progress*56.0)*.35)
		track.arm_depth = (-2.5 if view==1 else 2.0)*bite
		return
	if view==2:
		return
	var reach: Vector2 = track.grip
	var contact: float = smoothstep(.30,.52,progress)*(1.0-smoothstep(.63,.91,progress))
	var low: bool = kind in ["axe","pick","hoe","water","hand","plant","fertilize","harvest"]
	if view==1:
		track.arm_grip = Vector2(reach.x*.55-contact*2.0,reach.y-contact*(5.5 if low else 7.8))
		track.arm_depth = -absf(float(track.depth))-contact*5.0
	else:
		track.arm_grip = Vector2(reach.x*.78+contact*2.4,reach.y+contact*(3.2 if low else 2.3))
		track.arm_depth = absf(float(track.depth))+contact*4.5

static func draw_tool(canvas: CanvasItem, rig: Transform2D, data: Dictionary, pose: Dictionary,
		grip: Vector2, fallback: Texture2D) -> void:
	var kind: String = str(data.get("kind","hand"))
	var id: String = str(data.get("item",""))
	var prop: String = str(data.get("prop","item"))
	if kind=="carry" or (kind in ["melee","ranged"] and prop in ["spear","crossbow"]):
		kind = prop if LENGTHS.has(prop) else "item"
	if not LENGTHS.has(kind):
		return
	if not textures.has(kind):
		var file: String = texture_path(kind)
		textures[kind] = load(file) as Texture2D if ResourceLoader.exists(file,"Texture2D") else null
	var tool: Texture2D = textures[kind]
	var starter: bool = id.begins_with("starter_") and kind in ["axe","pick","hoe","water"]
	if fallback!=null and not starter:
		tool = fallback
	if tool==null:
		return
	var pixels: Vector2 = tool.get_size()
	var extent: Vector2 = pixels*float(LENGTHS[kind])/maxf(pixels.x,pixels.y)
	var joint: Vector2 = GRIPS[kind]
	var tone: Color = Color.WHITE
	if id.begins_with("iron_") or id.begins_with("steel_") or id.begins_with("silver_"):
		tone = Color(0.93,0.98,1.10)
	elif id.begins_with("copper_"):
		tone = Color(1.12,0.94,0.86)
	canvas.draw_set_transform_matrix(rig*Transform2D(float(pose.angle),grip))
	canvas.draw_texture_rect(tool,Rect2(-extent*joint,extent),false,tone)
	canvas.draw_set_transform_matrix(rig)

static func ground_response(canvas: CanvasItem, kind: String, time: float, target: Vector2, hand: Vector2, actor: Vector2=Vector2.ZERO) -> void:
	if not target.is_finite() or target.distance_squared_to(actor)>175.0*175.0:
		return
	if kind=="water":
		water_stream(canvas,time,target,hand)
		return
	var hit: float = contact_time(kind)
	if time<hit or time>0.9:
		return
	var t: float = (time-hit)/(0.9-hit)
	var impact: Vector2 = target-Vector2(0,17 if kind=="axe" else 2)
	var tone: Color = Color("#e5c797") if kind=="axe" else (Color("#c7b9a0") if kind=="pick" else Color("#8a6e47"))
	if kind in ["hand","harvest"]:
		tone = Color("#b1a764")
	for i: int in range(7):
		var side: float = -1.0 if i%2==0 else 1.0
		var reach: float = (5.0+float(i)*1.45)*t
		var p: Vector2 = impact+Vector2(side*reach,-sin(t*PI)*(5.0+float(i)*1.7)+t*3.0)
		var color: Color = Color(tone,(1.0-t)*.79)
		if kind in ["axe","pick","harvest"]:
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(-.9,1.6),p+Vector2(1.4,-1.9),p+Vector2(2.1,.5)]),color)
		else:
			canvas.draw_circle(p,1.15,color)

static func water_stream(canvas: CanvasItem, time: float, target: Vector2, hand: Vector2) -> void:
	if time<0.32 or time>0.92:
		return
	for drop: int in range(11):
		var t: float = (time-0.32)*3.3-float(drop)*0.067
		if t<=0.0 or t>1.0:
			continue
		var end: Vector2 = target+Vector2(float(drop%3-1)*4.0,float(drop%2)*2.0)
		var at: Vector2 = hand.lerp(end,t)
		at.y -= 13.0*sin(t*PI)
		canvas.draw_circle(at,1.35-.45*t,Color(0.55,0.75,0.77,0.82-.42*t))
	if time>0.53:
		var rim: PackedVector2Array = []
		var spread: float = smoothstep(0.53,0.93,time)
		for index: int in range(21):
			rim.append(target + Vector2.from_angle(float(index)*TAU/20.0)*Vector2(3+8*spread,1+4*spread))
		canvas.draw_polyline(rim,Color(.61,.78,.76,(1-spread)*.55),1.0,true)
