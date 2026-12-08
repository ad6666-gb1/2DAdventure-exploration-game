class_name AvatarPreview
extends Control

var appearance: Dictionary = {}
var clock: float = 0.0
var walking: bool = false

func _process(delta: float) -> void:
	clock += delta
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = Vector2(size.x*0.5,size.y*0.80)
	var ring: PackedVector2Array = []
	for index: int in range(28):
		ring.append(center+Vector2.from_angle(float(index)*TAU/28.0)*Vector2(49,13))
	draw_colored_polygon(ring,Color(0.21,0.24,0.17,0.16))
	var zoom: float = minf(2.68,size.y/78.0)
	var views: Array[int] = [0,3,1,2]
	var view: int = views[posmod(floori(clock/2.7),4)] if walking else 0
	AvatarArt.draw_at(self,appearance,center,zoom,view,clock*1.72,"walk" if walking else "idle",
		false,null,"",1.0 if walking else 0.0,0.0,clock)

