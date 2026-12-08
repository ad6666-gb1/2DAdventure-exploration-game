class_name HeroBodyRig
extends RefCounted

const HEIGHT: float = 64.0
const FLOOR: float = 217.0/224.0
const CELLS: Vector2i = Vector2i(30,34)
const COMPACT_CELLS: Vector2i = Vector2i(24,25)
static var coords: PackedVector2Array = []
static var faces: PackedInt32Array = []
static var compact_coords: PackedVector2Array = []
static var compact_faces: PackedInt32Array = []
static var linings: Dictionary = {}
static var lining_order: Array[String] = []

static func orthographic(p: Vector3) -> Vector2:
	return Vector2(p.x,p.y+p.z*.14)

static func solve_arm(shoulder: Vector3, goal: Vector3, upper: float, lower: float, pole: Vector3) -> Array[Vector3]:
	var aim: Vector3 = goal-shoulder
	var ray: Vector3 = aim.normalized() if aim.length_squared()>.00001 else Vector3.DOWN
	var distance: float = clampf(aim.length(),absf(upper-lower)+.015,upper+lower-.015)
	var reach: float = (upper*upper-lower*lower+distance*distance)/(2.0*distance)
	var length: float = sqrt(maxf(0.0,upper*upper-reach*reach))
	var turn: Vector3 = pole-ray*ray.dot(pole)
	if turn.length_squared()<.00001:
		turn = Vector3.FORWARD-ray*ray.dot(Vector3.FORWARD)
		if turn.length_squared()<.00001:
			turn = Vector3.RIGHT-ray*ray.dot(Vector3.RIGHT)
	return [shoulder,shoulder+ray*reach+turn.normalized()*length,shoulder+ray*distance]

static func posture(socket: Vector2, width: float, view: int, track: Dictionary) -> Dictionary:
	var profile: bool = view==2
	var side: float = signf(socket.x-.5) if not profile else 1.0
	if is_zero_approx(side):
		side = -1.0 if view==1 else 1.0
	var wrist := Vector3((socket.x-.5)*width,(socket.y-FLOOR)*HEIGHT,0)
	var shoulder := Vector3(wrist.x-side*(2.6 if profile else 4.7),minf(wrist.y-12.3,-27.0),0)
	var articulated: float = wrist.distance_to(shoulder)
	var upper: float = clampf(articulated*.58+1.5,7.6,13.0)
	var lower: float = clampf(articulated*.54+1.4,7.2,12.6)
	var neutral_pole := Vector3(side,.72,-.17)
	var rest: Array[Vector3] = solve_arm(shoulder,wrist,upper,lower,neutral_pole)
	var mass_reach: Vector2 = track.grip
	var reach: Vector2 = track.get("arm_grip",mass_reach)
	var bend: float = float(track.bend)
	var lean: float = float(track.lean)
	var mass_depth: float = float(track.get("depth",0.0))
	var depth: float = float(track.get("arm_depth",mass_depth))
	var core_side: float = float(track.get("core_side",side))
	var waist := Vector2(0,-18.0)
	var sway := Vector2(core_side*(lean*.41-mass_reach.x*.065),bend*.61)
	var pitch: float = core_side*clampf(lean*.051,-.23,.23)
	var yaw: float = clampf(mass_depth*.039,-.39,.39)
	var frame: Dictionary = {"rest":rest,"lengths":Vector2(upper,lower),"waist":waist,"sway":sway,
		"pitch":pitch,"yaw":yaw,"side":side,"width":width,"profile":profile,
		"neck":Vector2(core_side*1.0,-32.5),"head_turn":pitch*.55-core_side*mass_depth*.010+float(track.get("head_turn",0.0)),
		"head_nod":float(track.get("head_nod",0.0))}
	var posed_shoulder: Vector2 = torso(orthographic(rest[0]),frame)
	var upper_pose := Vector3(posed_shoulder.x,posed_shoulder.y,-depth*.18)
	var wrist_x: float = reach.x*side*(.92 if profile else .68)
	var wrist_y: float = reach.y+bend*.55
	var target := Vector3(wrist.x+wrist_x+sway.x*.78,wrist.y+wrist_y,depth)
	var pole := neutral_pole+Vector3(side*minf(absf(reach.x)*.018,.25),0,-depth*.098)
	var posed: Array[Vector3] = solve_arm(upper_pose,target,upper,lower,pole)
	frame["pose"] = posed
	var rest_screen: PackedVector2Array = []
	var pose_screen: PackedVector2Array = []
	var arm_bounds := Rect2(orthographic(rest[0]),Vector2.ZERO)
	for index: int in range(rest.size()):
		rest_screen.append(orthographic(rest[index]))
		pose_screen.append(orthographic(posed[index]))
		arm_bounds = arm_bounds.expand(rest_screen[index])
	frame["rest_screen"] = rest_screen
	frame["pose_screen"] = pose_screen
	frame["arm_bounds"] = arm_bounds.grow(6.4)
	return frame

static func torso(p: Vector2, frame: Dictionary) -> Vector2:
	var waist: Vector2 = frame.waist
	var local: Vector2 = p-waist
	local.x *= cos(float(frame.yaw))
	return waist+local.rotated(float(frame.pitch))+Vector2(frame.sway)

static func body_point(p: Vector2, frame: Dictionary) -> Vector2:
	# Pelvis weight fades into the knees; painted soles land on their original plane.
	var core: Vector2 = p.lerp(torso(p,frame),1.0-smoothstep(-18.0,-.48,p.y))
	var neck: Vector2 = frame.neck
	var face: Vector2 = torso(neck,frame)+(p-neck).rotated(float(frame.head_turn))+Vector2(0,float(frame.head_nod))
	return core.lerp(face,1.0-smoothstep(-37.0,-30.0,p.y))

static func segment_distance(p: Vector2, start: Vector2, end: Vector2) -> Vector2:
	var v: Vector2 = end-start
	var distance: float = maxf(v.length_squared(),.0001)
	var along: float = clampf((p-start).dot(v)/distance,0.0,1.0)
	return Vector2(p.distance_to(start+v*along),along)

static func follow_bone(p: Vector2, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2:
	var start: Vector2 = b-a
	var finish: Vector2 = d-c
	var source: Vector2 = start.normalized()
	var forward: Vector2 = finish.normalized() if finish.length_squared()>.0001 else source
	var rel: Vector2 = p-a
	return c+forward*rel.dot(source)*finish.length()/maxf(.001,start.length())+forward.orthogonal()*rel.dot(source.orthogonal())

static func arm_point(p: Vector2, frame: Dictionary) -> Vector3:
	var limits: Rect2 = frame.arm_bounds
	if not limits.has_point(p):
		return Vector3(p.x,p.y,0.0)
	var before: PackedVector2Array = frame.rest_screen
	var after: PackedVector2Array = frame.pose_screen
	var a: Vector2 = before[0]
	var b: Vector2 = before[1]
	var c: Vector2 = before[2]
	var d: Vector2 = after[0]
	var e: Vector2 = after[1]
	var f: Vector2 = after[2]
	var upper: Vector2 = segment_distance(p,a,b)
	var lower: Vector2 = segment_distance(p,b,c)
	var blend: float = smoothstep(-2.4,2.4,upper.x-lower.x)
	var radius: float = 5.7 if frame.profile else 6.3
	var cuff: float = 1.0-smoothstep(radius*.67,radius,minf(upper.x,lower.x))
	var continuity: float = 1.0-smoothstep(0.45,4.2,a.y-p.y)
	var soft_seam: float = smoothstep(-1.7,2.3,absf(p.x)-absf(a.x))
	if frame.profile:
		soft_seam = maxf(.64,soft_seam)
	var palm: float = 1.0-smoothstep(2.3,4.0,p.distance_to(c))
	var weight: float = clampf(maxf(palm,cuff*continuity*maxf(soft_seam,upper.y*.44+lower.y*.62)),0.0,1.0)
	var moved: Vector2 = follow_bone(p,a,b,d,e).lerp(follow_bone(p,b,c,e,f),blend)
	return Vector3(moved.x,moved.y,weight)

static func skin(frame: Dictionary, tone: Color) -> Dictionary:
	if coords.is_empty():
		_mesh()
	var body: PackedVector2Array = []
	var limbs: PackedVector2Array = []
	var body_color: PackedColorArray = []
	var arm_color: PackedColorArray = []
	var lining: PackedColorArray = []
	body.resize(coords.size())
	limbs.resize(coords.size())
	body_color.resize(coords.size())
	arm_color.resize(coords.size())
	lining.resize(coords.size())
	var striding: bool = bool(frame.get("striding",false))
	for index: int in range(coords.size()):
		var uv: Vector2 = coords[index]
		var p := Vector2((uv.x-.5)*float(frame.width),(uv.y-FLOOR)*HEIGHT)
		var arm: Vector3 = arm_point(p,frame)
		var cut: float = smoothstep(.13,.87,arm.z)
		body[index] = body_point(p,frame)
		limbs[index] = Vector2(arm.x,arm.y)
		var overlap: float = 1.0-smoothstep(-14.0,-11.4,p.y) if striding else 1.0
		body_color[index] = Color(tone,(1.0-cut)*overlap)
		arm_color[index] = Color(tone,cut)
		lining[index] = Color(tone,_lining_alpha(p,float(frame.width),cut))
	return {"body":body,"limbs":limbs,"body_color":body_color,"arm_color":arm_color,"lining":lining}

static func skin_pair(near: Dictionary, far: Dictionary, tone: Color) -> Dictionary:
	if compact_coords.is_empty():
		_mesh(true)
	var body: PackedVector2Array = []
	var leading: PackedVector2Array = []
	var trailing: PackedVector2Array = []
	var body_colors: PackedColorArray = []
	var lead_colors: PackedColorArray = []
	var trail_colors: PackedColorArray = []
	var lining: PackedColorArray = []
	var count: int = compact_coords.size()
	body.resize(count)
	leading.resize(count)
	trailing.resize(count)
	body_colors.resize(count)
	lead_colors.resize(count)
	trail_colors.resize(count)
	lining.resize(count)
	for index: int in range(count):
		var uv: Vector2 = compact_coords[index]
		var p := Vector2((uv.x-.5)*float(near.width),(uv.y-FLOOR)*HEIGHT)
		var first: Vector3 = arm_point(p,near)
		var lead: float = smoothstep(.13,.87,first.z)
		var second := Vector3(p.x,p.y,0.0) if far.is_empty() else arm_point(p,far)
		var trail: float = (1.0-lead)*smoothstep(.13,.87,second.z)
		body[index] = body_point(p,near)
		leading[index] = Vector2(first.x,first.y)
		trailing[index] = Vector2(second.x,second.y)
		body_colors[index] = Color(tone,1.0-lead-trail)
		lead_colors[index] = Color(tone,lead)
		trail_colors[index] = Color(tone,trail)
		lining[index] = Color(tone,_lining_alpha(p,float(near.width),lead+trail))
	return {"body":body,"near":leading,"far":trailing,"body_color":body_colors,
		"near_color":lead_colors,"far_color":trail_colors,"lining":lining}

static func _lining_alpha(p: Vector2, width: float, cut: float) -> float:
	# Paint behind a lifted sleeve with a matching sample from the tunic at the
	# same height. The lining ends inside the character’s coat silhouette.
	var inside: float = 1.0-smoothstep(width*.212,width*.285,absf(p.x))
	var torso_band: float = smoothstep(-34.0,-30.0,p.y)*(1.0-smoothstep(-12.0,-8.5,p.y))
	return minf(1.0,cut*1.43)*inside*torso_band

static func undergarment(art: Texture2D, profile: bool) -> Texture2D:
	var key: String = "%s:%s" % [art.get_instance_id(),profile]
	if linings.has(key):
		return linings[key]
	var image: Image = art.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var size: Vector2i = image.get_size()
	var fabric: Image = Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	var top: int = maxi(0,floori((FLOOR-34.0/HEIGHT)*size.y))
	var bottom: int = mini(size.y,ceili((FLOOR-8.5/HEIGHT)*size.y)+1)
	for y: int in range(top,bottom):
		for x: int in range(floori(size.x*.21),ceili(size.x*.79)):
			var alpha: float = image.get_pixel(x,y).a
			if alpha<=.01:
				continue
			var centered: float = float(x)-float(size.x)*.5
			var original_x: int = roundi(float(size.x)*(.56 if profile else .5)+centered*(.10 if profile else .31))
			var pigment: Color = image.get_pixel(original_x,y)
			if pigment.a<.4:
				pigment = image.get_pixel(size.x/2,y)
			fabric.set_pixel(x,y,Color(pigment,alpha))
	var texture: Texture2D = ImageTexture.create_from_image(fabric)
	linings[key] = texture
	lining_order.append(key)
	if lining_order.size()>36:
		linings.erase(lining_order.pop_front())
	return texture

static func draw_layer(canvas: CanvasItem, art: Texture2D, transform: Transform2D, vertices: PackedVector2Array,
		colors: PackedColorArray, compact: bool=false) -> void:
	canvas.draw_set_transform_matrix(transform)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),compact_faces if compact else faces,vertices,colors,
		compact_coords if compact else coords,
		PackedInt32Array(),PackedFloat32Array(),art.get_rid())

static func _mesh(compact: bool=false) -> void:
	var cells: Vector2i = COMPACT_CELLS if compact else CELLS
	var vertices: PackedVector2Array = []
	var indices: PackedInt32Array = []
	var pitch: int = cells.x+1
	for y: int in range(cells.y+1):
		for x: int in range(cells.x+1):
			vertices.append(Vector2(float(x)/float(cells.x),float(y)/float(cells.y)))
			if x<cells.x and y<cells.y:
				var index: int = x+y*pitch
				indices.append_array(PackedInt32Array([index,index+1,index+pitch,index+1,index+pitch+1,index+pitch]))
	if compact:
		compact_coords = vertices
		compact_faces = indices
	else:
		coords = vertices
		faces = indices
