extends Node2D

const TEAL: Color = Color("#dbdfaa")
const GOLD: Color = Color("#ffe391")
const INK: Color = Color("#303225")
var objective: Dictionary = {}
var focused: Dictionary = {}
var phase: float = 0.0

func update_marks(task: Dictionary,item: Dictionary,delta: float,reduced_motion: bool) -> void:
	var changed: bool = objective!=task or focused!=item
	objective = task
	focused = item
	if not reduced_motion:
		phase += delta*3.1
	if changed or (not reduced_motion and not objective.is_empty()):
		queue_redraw()

func _draw() -> void:
	if not focused.is_empty():
		var item: Vector2 = focused.pos
		var footprint: Transform2D = Transform2D(0.0,Vector2(1.0,0.42),0.0,item+Vector2(0,4))
		draw_set_transform_matrix(footprint)
		draw_arc(Vector2.ZERO,16.0,0.0,TAU,28,Color(INK,0.82),3.5,true)
		draw_arc(Vector2.ZERO,16.0,0.0,TAU,28,TEAL,1.4,true)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	if objective.is_empty():
		return
	var anchor: Vector2 = Vector2(objective.pos)+Vector2(0,-24.0+2.4*sin(phase))
	draw_set_transform(anchor)
	var points: PackedVector2Array = [Vector2(-7,-8),Vector2(0,-4),Vector2(7,-8),
		Vector2(7,-1),Vector2(0,6),Vector2(-7,-1)]
	draw_colored_polygon(points,GOLD)
	points.append(points[0])
	draw_polyline(points,INK,1.5,true)
	draw_set_transform(Vector2.ZERO)
	draw_circle(Vector2(objective.pos)+Vector2(0,5),2.3,GOLD)
