class_name PaintedAvatar
extends RefCounted

# The original front view remains available to the portrait/asset coverage checks.
const ART: String = AvatarArtwork.PARTS
const ToolRig = preload("res://src/ui/hero_body_rig.gd")
const SocialRig = preload("res://src/ui/islander_gesture.gd")
const CelPlayer = preload("res://src/ui/animated_figure.gd")
const HEIGHT: float = 64.0
const GROUND: float = 217.0/224.0
const COLUMNS: int = 14
const ROWS: PackedFloat32Array = [0.0,0.11,0.23,0.35,0.45,0.52,0.60,0.67,0.73,0.79,0.84,0.89,0.93,0.97,1.0]

static var uvs: PackedVector2Array = []
static var triangles: PackedInt32Array = []

static func draw(canvas: CanvasItem, data: Dictionary, at: Vector2, size: float, direction: int,
		cycle: float, pose: String, flash: bool, held: Texture2D, person: String,
		gait: float, pace: float, time: float, tool_move: Dictionary={}) -> void:
	var view: int = mini(direction,2)
	var profile: bool = view==2
	var mirror: float = -1.0 if direction==2 else 1.0
	var tone: Color = Color(1.12,1.09,1.06) if flash else Color.WHITE
	if tool_move.is_empty() and CelPlayer.draw(canvas,data,person,at,size,direction,pose,cycle,tone):
		return
	var artwork: Texture2D = AvatarArtwork.figure(data,view,person)
	if artwork==null:
		return
	if not person.is_empty() and pose in SocialRig.POSES:
		SocialRig.draw(canvas,artwork,person,at,size,direction,pose,time*IslanderMotion.tempo(pose),tone)
		return
	var figure: String = AvatarArtwork.figure_name(data,view,person)
	var soles: Vector2 = AvatarArtwork.soles(figure)
	var width: float = HEIGHT*float(artwork.get_width())/float(artwork.get_height())
	if not tool_move.is_empty():
		_draw_tool(canvas,artwork,at,size,mirror,view,width,AvatarArtwork.grip(figure,view),tone,held,tool_move)
		return
	if person.is_empty() and gait>.025 and pose in ["walk","run","idle"]:
		var stride_length: float = lerpf(AvatarGait.WALK_CYCLE,AvatarGait.RUN_CYCLE,pace)
		if IslanderStride.draw_figure(canvas,artwork,soles,at,size,direction,cycle,pace>=.53,gait,stride_length/size,tone):
			return
	if uvs.is_empty():
		_build_mesh()
	var motion: Vector2 = _gesture(pose,time)
	var rig: Transform2D = Transform2D(motion.x*mirror,Vector2(mirror*size,size*motion.y),0.0,at)
	canvas.draw_set_transform_matrix(rig)
	var stride: float = lerpf(AvatarGait.WALK_CYCLE,AvatarGait.RUN_CYCLE,pace)
	if not person.is_empty():
		stride = lerpf(IslanderMotion.NPC_WALK,IslanderMotion.NPC_RUN,pace)
	var clearance: float = lerpf(3.9,5.8,pace)
	var front_foot: Vector2 = AvatarGait.foot(cycle,stride,clearance)
	var rear_foot: Vector2 = AvatarGait.foot(cycle+0.5,stride,clearance)
	var soles_on_canvas: Vector2 = (soles-Vector2.ONE*0.5)*width
	var feet: Array[Vector2] = _feet(front_foot,rear_foot,soles_on_canvas,view,gait)
	var weight_shift: float = sin(cycle*TAU)
	var rest_cycle: float = time*TAU*IslanderMotion.tempo(pose)
	var resting: bool = pose in ["idle","look","listen","talk","greet","sit","work"]
	var bounce: float = -(0.60 if resting else 0.24)*(1.0+sin(rest_cycle))
	bounce -= gait*(0.48+lerpf(0.82,1.4,pace)*absf(sin(cycle*TAU)))
	var tilt: float = (1.7+pace*1.4)*gait if profile else weight_shift*0.75*gait
	var torsion: float = weight_shift*gait*(0.052 if profile else 0.083)
	var hip: Vector2 = Vector2(0,-15)
	var reach: float = _hand_motion(pose,time)
	var head_turn: float = (1.7 if pose=="look" else (0.85 if resting else 0.0))*sin(rest_cycle)
	var sitting: float = smoothstep(0.0,0.36,time) if pose=="sit" else 0.0
	var positions: PackedVector2Array = []
	positions.resize(uvs.size())
	for i: int in range(uvs.size()):
		var uv: Vector2 = uvs[i]
		var local: Vector2 = Vector2((uv.x-0.5)*width,(uv.y-GROUND)*HEIGHT)
		var foot_weight: float = smoothstep(0.755,0.961,uv.y)
		var right_weight: float = smoothstep(soles.x+0.006,soles.y-0.006,uv.x)
		var boot: Vector2 = feet[0].lerp(feet[1],right_weight)
		var trunk: float = (1.0-smoothstep(0.69,0.90,uv.y))*smoothstep(0.2,0.01,uv.y-0.21)
		var head_weight: float = 1.0-smoothstep(0.29,0.53,uv.y)
		var nod: float = sin(rest_cycle)*1.25 if pose in ["talk","listen","greet","inspect"] else 0.0
		var lean: float = head_turn*head_weight+tilt*trunk
		var body: Vector2 = Vector2(lean,bounce*(1.0-foot_weight)+nod*head_weight)
		body += Vector2(2.6*foot_weight if profile else 0.0,10.5*(1.0-foot_weight))*sitting
		var edge: float = smoothstep(0.09,0.32,absf(uv.x-0.5))
		var sleeve: float = smoothstep(0.52,0.70,uv.y)*(1.0-smoothstep(0.73,0.87,uv.y))*edge
		var arm: float = (-weight_shift*gait*lerpf(3.2,4.6,pace)+reach)*(1.0 if uv.x>=0.5 else -0.65)
		var hand_lift: float = (0.72 if pose in ["greet","operate"] else 0.29)*absf(arm)
		var detail: Vector2 = Vector2(arm*sleeve,-hand_lift*sleeve)
		var shoulder: float = smoothstep(0.32,0.56,uv.y)*(1.0-smoothstep(0.72,0.85,uv.y))
		var chest: Vector2 = ((local-hip).rotated(torsion)-(local-hip))*shoulder
		positions[i] = local+boot*foot_weight+body+detail+chest
	var colors: PackedColorArray = [tone]
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),triangles,positions,colors,uvs,
		PackedInt32Array(),PackedFloat32Array(),artwork.get_rid())
	if held!=null and pose in ["attack","tool","eat","operate"]:
		var hand: Vector2 = Vector2((8.2 if profile else 10.1)+reach*0.8,-18.2+bounce-absf(reach)*0.42)
		var swing: float = -0.44+reach*0.15
		canvas.draw_set_transform_matrix(rig*Transform2D(swing,hand))
		var natural: Vector2 = held.get_size()
		var extent: Vector2 = natural*minf(24.0/maxf(1.0,natural.y),22.0/maxf(1.0,natural.x))
		canvas.draw_texture_rect(held,Rect2(Vector2(-extent.x*0.41,-extent.y*0.76),extent),false)
	canvas.draw_set_transform(Vector2.ZERO)

static func _draw_tool(canvas: CanvasItem, artwork: Texture2D, at: Vector2, size: float, mirror: float,
		view: int, width: float, socket: Vector2, tone: Color, held: Texture2D, move: Dictionary) -> void:
	var elapsed: float = float(move.get("elapsed",0.0))
	var kind: String = str(move.get("kind","hand"))
	var track_time: float = elapsed
	if kind in ["melee","ranged","magic","unarmed"]:
		var impact: float = clampf(float(move.get("contact",0.52)),0.1,0.9)
		track_time = 0.52*elapsed/impact if elapsed<=impact else lerpf(0.52,1.0,(elapsed-impact)/(1.0-impact))
	var track: Dictionary = HeroToolMotion.carry(move,view) if kind=="carry" else HeroToolMotion.sample(kind,track_time)
	HeroToolMotion.directed(track,kind,view,track_time)
	var posture: Dictionary = ToolRig.posture(socket,width,view,track)
	posture.striding = bool(move.get("striding",false))
	var mesh: Dictionary = ToolRig.skin(posture,tone)
	var joints: Array[Vector3] = posture.pose
	var wrist: Vector2 = ToolRig.orthographic(joints[2])
	var transform := Transform2D(0.0,Vector2(mirror*size,size),0.0,at)
	track.angle = float(track.angle)*(-1.0 if view==1 else 1.0)
	var behind: bool = view==1 or (view==2 and joints[2].z<-1.3)
	if behind:
		HeroToolMotion.draw_tool(canvas,transform,move,track,wrist,held)
		ToolRig.draw_layer(canvas,artwork,transform,mesh.limbs,mesh.arm_color)
	ToolRig.draw_layer(canvas,ToolRig.undergarment(artwork,view==2),transform,mesh.body,mesh.lining)
	ToolRig.draw_layer(canvas,artwork,transform,mesh.body,mesh.body_color)
	if not behind:
		HeroToolMotion.draw_tool(canvas,transform,move,track,wrist,held)
		ToolRig.draw_layer(canvas,artwork,transform,mesh.limbs,mesh.arm_color)
	canvas.draw_set_transform(Vector2.ZERO)
	var target: Vector2 = move.get("target",Vector2.INF)
	var flow: Vector2 = transform*(wrist+Vector2(10.0,-1.0).rotated(float(track.angle)))
	if kind in ["axe","pick","hoe","water","hand","plant","fertilize","harvest"]:
		HeroToolMotion.ground_response(canvas,kind,elapsed,target,flow,at)

static func _feet(first: Vector2, second: Vector2, source: Vector2, view: int, gait: float) -> Array[Vector2]:
	if view!=2:
		var projected: float = (-0.29 if view==1 else 0.29)
		return [Vector2(0,first.x*projected-first.y*0.78)*gait,
			Vector2(0,second.x*projected-second.y*0.78)*gait]
	var left_foot: Vector2 = first if first.x<=second.x else second
	var right_foot: Vector2 = second if first.x<=second.x else first
	var center: float = clampf((source.x+source.y)*0.5,-3.0,3.0)
	var gap: float = right_foot.x-left_foot.x
	# When the feet pass, keep the UV cells ordered and let the boots occlude one another.
	var half_gap: float = maxf(1.3,gap*0.5)
	var mid: float = (left_foot.x+right_foot.x)*0.5
	var crossing: float = smoothstep(0.0,4.0,gap)
	var lift: float = (left_foot.y+right_foot.y)*0.5
	var left_x: float = lerpf(center-3.9,clampf(mid-half_gap,-15.7,15.7),gait)
	var right_x: float = lerpf(center+3.9,clampf(mid+half_gap,-15.7,15.7),gait)
	return [Vector2(left_x-source.x,-lerpf(lift,left_foot.y,crossing)*gait),
		Vector2(right_x-source.y,-lerpf(lift,right_foot.y,crossing)*gait)]

static func _gesture(pose: String,time: float) -> Vector2:
	match pose:
		"roll":
			var phase: float = clampf(time/0.33,0.0,1.0)
			var curl: float = sin(phase*PI)
			return Vector2(-curl*0.66,1.0-curl*0.25)
		"sleep","downed": return Vector2(1.18,0.67)
		"attack","tool": return Vector2(_hand_motion(pose,time)*0.018,1.0)
		"operate","inspect": return Vector2(_hand_motion(pose,time)*0.011,1.0)
		_: return Vector2(0.0,1.0)

static func _hand_motion(pose: String,time: float) -> float:
	match pose:
		"attack":
			return -4.0*sin(clampf(time/0.13,0.0,1.0)*PI)+8.1*sin(clampf((time-0.08)/0.27,0.0,1.0)*PI)
		"tool","eat":
			return 5.2*sin(clampf(time/0.49,0.0,1.0)*PI)
		"talk":
			return 4.5*maxf(0.0,sin(time*TAU*0.73))
		"greet":
			return 7.5*maxf(0.0,sin(time*TAU*0.77))
		"listen","look":
			return 1.3*sin(time*TAU*IslanderMotion.tempo(pose))
		"inspect":
			return 3.9*sin(clampf(time/0.86,0.0,1.0)*PI)
		"operate":
			return 6.8*sin(clampf((time-0.08)/0.75,0.0,1.0)*PI)
		"work":
			return 6.5*sin(time*TAU*0.92)
		_: return 0.0

static func _build_mesh() -> void:
	var width: int = COLUMNS+1
	for y: int in range(ROWS.size()):
		for x: int in range(width):
			uvs.append(Vector2(float(x)/COLUMNS,ROWS[y]))
			if x<COLUMNS and y<ROWS.size()-1:
				var i: int = y*width+x
				triangles.append_array(PackedInt32Array([i,i+1,i+width,i+1,i+width+1,i+width]))

