extends RefCounted

const HARM: Color = Color("#ef8f66")
const READY: Color = Color("#dfbd73")
const AIM: Color = Color("#c7dfaa")
const OBSTRUCTED: Color = Color("#d28c74")
const HAZARD_TONES: Dictionary = {"bog":Color("#d5a46e"),"echo":Color("#d5aab5"),
	"tide":Color("#93d2c8"),"ember":Color("#f19f62"),"frost":Color("#bbd9e8"),"astral":Color("#cfb4ea")}

static func hazard_tone(style: String) -> Color:
	return HAZARD_TONES.get(style,HARM)

static func aim(canvas: CanvasItem, solution: Dictionary) -> void:
	if solution.is_empty():
		return
	var origin: Vector2 = solution.origin
	var end: Vector2 = solution.end
	var direction: Vector2 = origin.direction_to(end)
	var gap: float = origin.distance_to(end)
	var color: Color = OBSTRUCTED if solution.blocked else AIM
	if solution.mode=="magic" and not solution.blocked:
		color = Color("#d5c0ee")
	if gap>18.0:
		for along: int in range(14,floori(gap-3.0),13):
			var begin: Vector2 = origin+direction*float(along)
			var finish: Vector2 = origin+direction*minf(float(along)+6.0,gap-2.0)
			canvas.draw_line(begin,finish,Color("#2e3c2b"),3.3,true)
			canvas.draw_line(begin,finish,Color(color,0.88),1.2,true)
	var size: Vector2 = Vector2(12,5) if not str(solution.target_id).is_empty() else Vector2(7,3.5)
	var rim: PackedVector2Array = []
	for index: int in range(21):
		rim.append(end+Vector2.from_angle(TAU*float(index)/20.0)*size)
	canvas.draw_polyline(rim,Color("#263528"),3.8,true)
	canvas.draw_polyline(rim,color,1.5,true)
	for side: float in [-1.0,1.0]:
		canvas.draw_line(end+Vector2(side*(size.x+2.0),0),end+Vector2(side*(size.x+6.0),0),color,1.5,true)

static func enemy(canvas: CanvasItem, row: Dictionary, position: Vector2) -> void:
	var width: float = float(row.get("warning",0.0))
	if width<=0.0:
		return
	var fraction: float = _elapsed(float(row.get("warning_duration",0.5)),float(row.get("windup",0.25)))
	var center: Vector2 = Vector2(float(row.get("warning_x",row.get("target_x",position.x))),
		float(row.get("warning_y",row.get("target_y",position.y))))
	var angle: float = float(row.get("warning_angle",0.0))
	var reach: float = float(row.get("warning_length",0.0))
	var color: Color = hazard_tone(str(row.get("warning_style",""))).lightened(0.16*fraction)
	match str(row.get("warning_shape","circle")):
		"lane":
			_lane(canvas,center,angle,reach,width,fraction,color)
		"cone":
			var half: float = float(row.get("warning_half_angle",0.79))
			var points: PackedVector2Array = _fan(center,angle,half,reach)
			canvas.draw_colored_polygon(points,Color(color,0.13+fraction*0.13))
			canvas.draw_polyline(points,color,1.9,true)
			canvas.draw_arc(center,reach*maxf(0.05,fraction),angle-half,angle+half,15,Color(color,0.76),1.4,true)
		"fan","burst","parallel","cross":
			for ray: Array in row.get("warning_points",[]):
				_lane(canvas,Vector2(float(ray[0]),float(ray[1])),float(ray[3]),float(ray[2]),width,fraction,color)
		"paired":
			for lobe: Array in row.get("warning_points",[]):
				_circle(canvas,Vector2(float(lobe[0]),float(lobe[1])),width,fraction,color)
		"ring":
			var inner: float = float(row.get("warning_inner",0.0))
			canvas.draw_arc(center,(inner+width)*0.5,0,TAU,48,Color(color,0.17+fraction*0.14),width-inner,true)
			canvas.draw_arc(center,inner,0,TAU,32,color,1.6,true)
			canvas.draw_arc(center,width,0,TAU,48,color,1.8,true)
			canvas.draw_arc(center,lerpf(inner,width,fraction),0,TAU,44,Color(color,0.76),1.15,true)
		_:
			_circle(canvas,center,width,fraction,color)

static func _circle(canvas: CanvasItem,center: Vector2,radius: float,fraction: float,color: Color) -> void:
	canvas.draw_circle(center,radius,Color(color,0.13+fraction*0.15))
	canvas.draw_arc(center,radius,0,TAU,30,color,1.75,true)
	canvas.draw_arc(center,maxf(2.0,radius*fraction),0,TAU,22,Color(color,0.76),1.15,true)

static func player(canvas: CanvasItem, actor: Dictionary, p: Vector2) -> void:
	var pose: String = str(actor.get("action",""))
	if pose=="attack":
		var total: float = float(actor.get("combat_span",0.49))
		var windup: float = float(actor.get("combat_windup",0.23))
		var elapsed: float = clampf(total-float(actor.get("action_left",total)),0.0,total)
		var mode: String = str(actor.get("attack_mode","melee"))
		var angle: float = Vector2(float(actor.dx),float(actor.dy)).angle()
		var color: Color = Color("#d5c0ee") if mode=="magic" else READY
		if elapsed<windup:
			var fraction: float = clampf(elapsed/maxf(0.01,windup),0,1)
			_weight(canvas,p,fraction,color)
			if mode=="melee":
				canvas.draw_arc(p+Vector2(0,-5),33.0,angle-0.78,angle+0.78,18,Color(color,0.38),1.4,true)
		elif mode=="melee" and elapsed-windup<0.16:
			var power: float = 1.0-(elapsed-windup)/0.16
			var heavy: bool = actor.get("combat_heavy",false)
			var width: float = 0.98 if heavy else 0.78
			canvas.draw_arc(p+Vector2(0,-17),38.0 if heavy else 33.0,angle-width,angle+width,20,Color(color.lightened(0.31),power),4.0 if heavy else 2.7,true)
	elif pose=="tool":
		var kind: String = str(actor.get("tool_kind",""))
		if kind not in ["axe","pick"]:
			return
		var total: float = float(actor.get("action_span",1.0))
		var elapsed: float = _elapsed(total,float(actor.get("action_left",total)))
		var impact: float = HeroToolMotion.contact_time(kind)
		var target: Vector2 = Vector2(float(actor.get("tool_target_x",INF)),float(actor.get("tool_target_y",INF)))
		if elapsed<impact and target.is_finite():
			_weight(canvas,target,elapsed/impact,READY)

static func _elapsed(duration: float, remaining: float) -> float:
	return 1.0-clampf(remaining/maxf(0.01,duration),0,1)

static func _weight(canvas: CanvasItem, p: Vector2, fraction: float, color: Color) -> void:
	var at: Vector2 = p+Vector2(0,5)
	canvas.draw_line(at-Vector2(10,0),at+Vector2(10,0),Color("#302d23"),4.3,true)
	canvas.draw_line(at-Vector2(9,0),at+Vector2(lerpf(-9,9,fraction),0),color,2.0,true)

static func _lane(canvas: CanvasItem, origin: Vector2, angle: float, length: float, radius: float,
		fraction: float, color: Color) -> void:
	if length<0.1:
		return
	var direction: Vector2 = Vector2.from_angle(angle)
	var sideways: Vector2 = direction.orthogonal()*radius
	var end: Vector2 = origin+direction*length
	var border: PackedVector2Array = [origin-sideways,end-sideways,end+sideways,origin+sideways]
	canvas.draw_colored_polygon(border,Color(color,0.12+fraction*0.11))
	border.append(border[0])
	canvas.draw_polyline(border,Color(color,0.81),1.35,true)
	var fill: Vector2 = origin.lerp(end,fraction)
	canvas.draw_line(fill-sideways,fill+sideways,Color(color,0.84),1.6,true)

static func _fan(origin: Vector2, angle: float, half: float, reach: float) -> PackedVector2Array:
	var points: PackedVector2Array = [origin]
	for index: int in range(13):
		points.append(origin+Vector2.from_angle(angle+lerpf(-half,half,float(index)/12.0))*reach)
	points.append(origin)
	return points
