extends Control

const DURATION: float = 4.5
var time: float = 0.0
var still: bool = false
var coast: Texture2D
var skiff: Texture2D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0,150)
	coast = AssetLoader.texture("res://assets/sprites/ui/arrival_bay.png","arrival_bay")
	skiff = AssetLoader.texture("res://assets/sprites/ui/arrival_sail.png","arrival_sail")
	if still:
		set_process(false)

func _process(delta: float) -> void:
	time = minf(DURATION,time+delta)
	queue_redraw()
	if time>=DURATION:
		set_process(false)

func _draw() -> void:
	if size.x<1.0:
		return
	var paper: Vector2 = coast.get_size()
	var visible_height: float = minf(paper.y,paper.x*size.y/size.x)
	var source: Rect2 = Rect2(0.0,(paper.y-visible_height)*0.62,paper.x,visible_height)
	draw_texture_rect_region(coast,Rect2(Vector2.ZERO,size),source,Color(0.93,0.92,0.88))
	var reach: float = 0.50 if still else smoothstep(0.0,DURATION,time)*0.54+0.12
	var swell: float = sin(time*3.2)
	var keel: Vector2 = Vector2(size.x*reach,size.y*0.76+swell*1.5)
	for index: int in range(3):
		var wave: Vector2 = keel+Vector2(-29.0-index*12.0,index*2.7)
		draw_line(wave, wave+Vector2(-19.0-index*3.0,0.7),Color(0.88,0.94,0.82,0.50-index*0.11),1.25,true)
	draw_set_transform(keel,0.018*swell)
	var extent: Vector2 = skiff.get_size()*(75.0/maxf(1.0,float(skiff.get_height())))
	draw_texture_rect(skiff,Rect2(Vector2(-extent.x*0.50,-extent.y+3.0),extent),false)
	draw_set_transform(Vector2.ZERO)
