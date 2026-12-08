class_name IslanderGesture
extends RefCounted

const ToolRig = preload("res://src/ui/hero_body_rig.gd")
const POSES: Array[String] = ["idle","talk","work","look","listen","greet"]
const PROFILE_SOCKETS: Dictionary = {
	"farmer":Vector2(.325,.690),"merchant":Vector2(.459,.699),"chef":Vector2(.414,.680),
	"smith":Vector2(.342,.688),"guard":Vector2(.467,.712),"herbalist":Vector2(.475,.683),
	"clerk_0":Vector2(.460,.700),"clerk_1":Vector2(.432,.692),"clerk_2":Vector2(.484,.695),
	"clerk_3":Vector2(.458,.664),"clerk_4":Vector2(.462,.692),"clerk_5":Vector2(.474,.704),
	"clerk_6":Vector2(.459,.701),"clerk_7":Vector2(.405,.658),"clerk_8":Vector2(.451,.693),
	"clerk_9":Vector2(.459,.690),"clerk_10":Vector2(.452,.692),"clerk_11":Vector2(.472,.691),
}
const FRONT_SOCKETS: Dictionary = {
	"merchant":Vector2(.793,.699),"guard":Vector2(.804,.704),"chef":Vector2(.756,.697),
	"clerk_0":Vector2(.728,.708),"clerk_1":Vector2(.755,.705),"clerk_2":Vector2(.792,.687),
	"clerk_4":Vector2(.769,.703),"clerk_5":Vector2(.762,.708),"clerk_7":Vector2(.785,.692),
	"clerk_8":Vector2(.763,.667),"clerk_10":Vector2(.761,.700),"clerk_11":Vector2(.752,.710),
}
const LABOR: Dictionary = {"farmer":"garden","herbalist":"prune","smith":"forge","chef":"mix",
	"guard":"check","clerk_1":"supply","clerk_4":"supply","clerk_7":"supply","clerk_10":"supply",
	"clerk_2":"welcome","clerk_5":"welcome","clerk_8":"welcome","clerk_11":"welcome"}
const PROPS: Dictionary = {
	"forge":["res://assets/sprites/characters/tools/work_hammer.png",19.0,Vector2(.22,.83)],
	"garden":["res://assets/sprites/characters/tools/hoe.png",28.0,Vector2(.15,.81)],
	"check":["res://assets/sprites/items/starter_sword.png",24.0,Vector2(.19,.83)],
	"supply":["res://assets/sprites/characters/tools/basket.png",13.0,Vector2(.46,.19)],
	"ledger":["res://assets/sprites/characters/tools/ledger.png",11.0,Vector2(.21,.73)],
	"mix":["res://assets/sprites/characters/tools/mixing_spoon.png",17.0,Vector2(.19,.82)],
	"prune":["res://assets/sprites/characters/tools/herb_shears.png",13.0,Vector2(.22,.78)],
}
static var props: Dictionary = {}

static func sample(person: String, action: String, phase: float) -> Dictionary:
	var t: float = fposmod(phase,1.0)
	var wave: float = sin(t*TAU)
	var second: float = sin(t*TAU+.62)
	var breath: float = (1.0-cos(t*TAU))*.5
	var near: Vector2 = Vector2(.35*wave,-.62*breath)
	var far: Vector2 = Vector2(-.25*second,-.48*breath)
	var depth: float = .58*second
	var far_depth: float = -.33*wave
	var lean: float = .21*wave
	var bend: float = -.82*breath
	var glance: float = .024*second
	var nod: float = -.19*breath
	var tool_angle: float = 0.0
	match action:
		"look":
			glance += .13*wave
			lean += .57*sin(t*TAU-.34)
			depth += 1.45*wave
			near += Vector2(.76*breath,-.69*breath)
		"listen":
			var answer: float = _rebound(t,.22,.64)
			glance += .128*answer
			nod += .86*answer
			depth += 1.22*answer
			lean += .88*answer
			near += Vector2(.54*wave,-1.12*answer)
		"talk":
			var speech: float = _rebound(t,.10,.88)
			var accent: float = sin(TAU*t*2.0)*speech
			near += Vector2(4.2*speech+1.3*accent,-7.3*speech-1.2*accent)
			far += Vector2(1.5*speech,-2.5*speech+1.1*accent)
			depth += 4.2*speech
			far_depth -= 1.45*speech
			lean += .86*speech+.28*accent
			glance += .077*accent
			nod += .47*speech
		"greet":
			var lift: float = _rebound(t,.035,.94)
			var hello: float = sin(TAU*t*2.0+.05)*lift
			near += Vector2(5.5*lift+2.6*hello,-19.4*lift-.8*hello)
			far += Vector2(1.25*lift,-2.2*lift)
			depth += 6.5*lift+1.65*hello
			far_depth -= lift
			lean += -.66*lift+.29*hello
			glance -= .063*lift
		"work":
			var labor: String = str(LABOR.get(person,"ledger"))
			var lift: float = _rebound(t,.03,.52)
			var press: float = _rebound(t,.44,.94)
			if labor=="forge":
				near += Vector2(-2.4*lift+8.0*press,-19.0*lift+4.8*press)
				far += Vector2(3.1*press,-4.0*lift+1.4*press)
				depth += -2.2*lift+7.1*press
				lean += -1.5*lift+2.8*press
				bend += 4.0*press
				tool_angle = .25-1.45*lift+1.45*press
			elif labor=="garden":
				near += Vector2(8.5*press,-4.2*lift+5.7*press)
				far += Vector2(4.3*press,-1.25*lift+2.5*press)
				depth += 6.0*press
				lean += 2.8*press
				bend += 5.2*press
				nod += 1.65*press
				tool_angle = .37-.67*lift+1.15*press
			elif labor=="mix":
				near += Vector2(5.3*breath+1.55*wave,-6.0*breath+2.9*wave)
				far += Vector2(3.9*breath,-3.0*breath)
				depth += 5.7*breath+1.65*wave
				lean += 1.1*breath
				tool_angle = 0.24*wave
			elif labor=="prune":
				var snip: float = _rebound(t,.34,.78)
				near += Vector2(7.3*lift+2.0*snip,-7.4*lift+.9*snip)
				far += Vector2(3.0*breath,-4.0*lift)
				depth += 4.0*lift+1.2*snip
				lean += 1.6*lift
				nod += .55*snip
				tool_angle = -.35*lift+.29*snip
			elif labor=="supply":
				near += Vector2(6.1*lift+4.3*press,-15.0*lift-7.2*press)
				far += Vector2(4.3*lift+2.4*press,-8.0*lift-2.6*press)
				depth += 4.2*lift+1.8*press
				lean += 1.8*lift-.48*press
				tool_angle = -.15*wave
			elif labor=="check":
				near += Vector2(4.0*lift+6.2*press,-10.0*lift-7.0*press)
				far += Vector2(1.6*breath,-3.9*breath)
				depth += 3.8*press
				lean += 1.6*press
				glance -= .12*lift
				tool_angle = .24-.85*lift+.41*press
			elif labor=="welcome":
				near += Vector2(5.1*lift+8.3*press,-10.2*lift-5.5*press)
				far += Vector2(2.7*press,-1.9*press)
				depth += 4.3*press+2.6*lift
				lean += 1.2*press
				nod += 1.2*press
			else:
				near += Vector2(4.8*breath+2.6*wave,-7.2*breath-1.9*wave)
				far += Vector2(2.8*breath,-3.3*breath)
				depth += 5.1*breath
				lean += .85*breath + .55*press
				bend += 2.2*press
				glance += .07*breath
				far_depth += 2.2*press
				tool_angle = -.14+.25*wave
	return {"grip":near,"far_grip":far,"lean":lean,"bend":bend,"depth":depth,"far_depth":far_depth,
		"head_turn":glance,"head_nod":nod,"tool_angle":tool_angle}

static func _rebound(time: float, begin: float, end: float) -> float:
	var phase: float = clampf(inverse_lerp(begin,end,time),0.0,1.0)
	var arc: float = sin(phase*PI)
	return arc*arc

static func pair(person: String, direction: int, width: float, track: Dictionary) -> Dictionary:
	var view: int = mini(direction,2)
	var socket: Vector2 = FRONT_SOCKETS.get(person,Vector2(.743,.700))
	if view==1:
		socket.x = 1.0-socket.x
	elif view==2:
		socket = PROFILE_SOCKETS.get(person,Vector2(.463,.691))
	var near: Dictionary = ToolRig.posture(socket,width,view,track)
	var far: Dictionary = {}
	if view!=2:
		var off: Dictionary = track.duplicate()
		off.core_side = near.side
		off.arm_grip = track.far_grip
		off.arm_depth = track.far_depth
		far = ToolRig.posture(Vector2(1.0-socket.x,socket.y-.010),width,view,off)
	return {"near":near,"far":far}

static func draw(canvas: CanvasItem, art: Texture2D, person: String, at: Vector2, size: float, direction: int,
		pose: String, phase: float, tone: Color) -> void:
	var track: Dictionary = sample(person,pose,phase)
	var bones: Dictionary = pair(person,direction,ToolRig.HEIGHT*float(art.get_width())/float(art.get_height()),track)
	var mesh: Dictionary = ToolRig.skin_pair(bones.near,bones.far,tone)
	var transform := Transform2D(0.0,Vector2(-size if direction==2 else size,size),0.0,at)
	if not bones.far.is_empty():
		ToolRig.draw_layer(canvas,art,transform,mesh.far,mesh.far_color,true)
	if direction==1:
		if pose=="work":
			_draw_prop(canvas,person,bones.near,track,transform,-1.0)
		ToolRig.draw_layer(canvas,art,transform,mesh.near,mesh.near_color,true)
	ToolRig.draw_layer(canvas,ToolRig.undergarment(art,direction>=2),transform,mesh.body,mesh.lining,true)
	ToolRig.draw_layer(canvas,art,transform,mesh.body,mesh.body_color,true)
	if direction!=1:
		if pose=="work":
			_draw_prop(canvas,person,bones.near,track,transform,1.0)
		ToolRig.draw_layer(canvas,art,transform,mesh.near,mesh.near_color,true)
	canvas.draw_set_transform(Vector2.ZERO)

static func _draw_prop(canvas: CanvasItem, person: String, arm: Dictionary, track: Dictionary,
		transform: Transform2D, facing: float) -> void:
	var labor: String = str(LABOR.get(person,"ledger"))
	if not PROPS.has(labor):
		return
	var detail: Array = PROPS[labor]
	var path: String = detail[0]
	if not props.has(path):
		props[path] = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
	var art: Texture2D = props[path]
	if art==null:
		return
	var pixels: Vector2 = art.get_size()
	var extent: Vector2 = pixels*float(detail[1])/maxf(pixels.x,pixels.y)
	var grip: Vector2 = detail[2]
	var joints: Array[Vector3] = arm.pose
	var wrist: Vector2 = ToolRig.orthographic(joints[2])
	var perspective: float = 1.0-absf(float(track.depth))*.012
	var hold := Transform2D(float(track.tool_angle)*facing,Vector2(perspective,perspective),0.0,wrist)
	canvas.draw_set_transform_matrix(transform*hold)
	canvas.draw_texture_rect(art,Rect2(-extent*grip,extent),false)
