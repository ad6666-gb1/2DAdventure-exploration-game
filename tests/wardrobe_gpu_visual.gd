extends SceneTree

const Motion = preload("res://src/ui/animated_figure.gd")
const BACKDROP: Color = Color("#b9ae91")

class Reference extends Node2D:
	var look: Dictionary
	var direction: int
	var pose: String
	var progress: float

	func _draw() -> void:
		Motion.draw(self,look,"",Vector2.ZERO,AvatarArt.WORLD_SCALE,direction,pose,progress)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var output: PackedStringArray = OS.get_cmdline_user_args()
	var stage: SubViewport = SubViewport.new()
	stage.size = Vector2i(768,624)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var paper: ColorRect = ColorRect.new()
	paper.color = BACKDROP
	paper.size = Vector2(stage.size)
	stage.add_child(paper)
	var specimens: Array[Sprite2D] = []
	var references: Array[Reference] = []
	for index: int in range(12):
		var p: Vector2 = Vector2(64+(index%4)*192,126+(index/4)*202)
		var reference: Reference = Reference.new()
		reference.position = p
		reference.scale = Vector2.ONE*1.8
		reference.look = AvatarArt.normalize({"gender":index%2,"hair":index%5,"face":index%3,
			"eyes":index%4,"skin":index%5,"hair_color":index%6,"outfit":index%6,
			"outfit_color":index%6,"accessory":index%5})
		reference.direction = index%4
		reference.pose = "walk" if index%2==0 else "run"
		reference.progress = float(index)/12.0
		paper.add_child(reference)
		references.append(reference)
		var layer: Node2D = Node2D.new()
		layer.position = p+Vector2(82,0)
		layer.scale = reference.scale
		paper.add_child(layer)
		var sprite: Sprite2D = Sprite2D.new()
		layer.add_child(sprite)
		specimens.append(sprite)
	var passed: bool = false
	for attempt: int in range(240):
		var count: int = 0
		for index: int in range(specimens.size()):
			var person: Reference = references[index]
			if Motion.present_player(specimens[index],person.look,person.direction,person.pose,person.progress,Color.WHITE):
				count += 1
		await process_frame
		if count==specimens.size():
			passed = true
			break
	if not passed:
		_fail("wardrobe atlas preload omitted a specimen")
		return
	for person: Reference in references:
		person.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = stage.get_texture().get_image()
	for person: Reference in references:
		var left := Vector2i(person.position)+Vector2i(-40,-108)
		var painted: int = 0
		var divergence: float = 0.0
		for y: int in range(118):
			for x: int in range(80):
				var a: Color = image.get_pixelv(left+Vector2i(x,y))
				var b: Color = image.get_pixelv(left+Vector2i(x+82,y))
				if a.is_equal_approx(BACKDROP) and b.is_equal_approx(BACKDROP):
					continue
				if absf(a.r-BACKDROP.r)+absf(a.g-BACKDROP.g)+absf(a.b-BACKDROP.b)<.017 and absf(b.r-BACKDROP.r)+absf(b.g-BACKDROP.g)+absf(b.b-BACKDROP.b)<.017:
					continue
				painted += 1
				divergence += (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0
		if painted<900 or divergence/maxf(1,painted)>.050:
			_fail("wardrobe GPU palette/silhouette changed by %.4f at direction %d" % [divergence/maxf(1,painted),person.direction])
			return
	if not output.is_empty() and image.save_png(output[0])!=OK:
		_fail("could not write GPU wardrobe proof")
		return
	print("PASS 12 CPU/GPU palette, face, accessory and silhouette comparisons across four headings")
	quit()

func _fail(message: String) -> void:
	printerr("FAIL ",message)
	quit(1)
