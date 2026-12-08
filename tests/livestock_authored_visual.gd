extends SceneTree

const KINDS: Array[String] = ["egg","milk","wool","honey","trout","silk"]
const ZOOM: float = 2.7
const VIEWPORT: Vector2i = Vector2i(970,464)
const CAPTURE_COUNT: int = 96
const LABELS: Array[String] = ["母鸡","乳牛","绵羊","蜜蜂","鳟鱼","蚕"]
const BEHAVIORS: Array[String] = ["待机","移动","取食"]

class Card extends Node2D:
	var statuses: Array[int] = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,Vector2(VIEWPORT)),Color("#dfd3b9"))
		var font: Font = ThemeDB.fallback_font
		draw_string(font,Vector2(21,30),"养殖生物 · 完整手绘动作",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#433529"))
		for index: int in range(KINDS.size()):
			var at: Vector2 = stock_point(index)
			var base: Rect2 = Rect2(at-Vector2(147,143),Vector2(294,178))
			draw_rect(base,Color("#ece1cb"))
			draw_line(at+Vector2(-127,0),at+Vector2(127,0),Color("#b9a57d"),1.0)
			draw_string(font,base.position+Vector2(10,24),LABELS[index],HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("#493b31"))
			draw_string(font,base.end-Vector2(56,14),BEHAVIORS[statuses[index]],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#68563d"))

	static func stock_point(index: int) -> Vector2:
		return Vector2(169.0+316.0*(index%3),190.0+211.0*floori(index/3.0))

func _initialize() -> void:
	call_deferred("_record")

func _record() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var viewport: SubViewport = SubViewport.new()
	viewport.size = VIEWPORT
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var card: Card = Card.new()
	card.statuses.assign([0,0,0,0,0,0])
	viewport.add_child(card)
	var stock: Array[Sprite2D] = []
	var visits: Array[Dictionary] = []
	for index: int in range(KINDS.size()):
		var kind: String = KINDS[index]
		var file: String = LivestockMotion.path(kind)
		if not file.begins_with(LivestockMotion.AUTHORED):
			printerr("FAIL missing imported painted livestock ",kind)
			quit(1)
			return
		var board: Node2D = Node2D.new()
		board.scale = Vector2.ONE*ZOOM
		var stage_offset: float = 4.0 if LivestockMotion.WALK_SECONDS.has(kind) else 1.5
		board.position = Card.stock_point(index)-Vector2(0,stage_offset*ZOOM)
		viewport.add_child(board)
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = load(file)
		board.add_child(sprite)
		stock.append(sprite)
		visits.append({})
	for frame: int in range(CAPTURE_COUNT):
		for index: int in range(stock.size()):
			var sprite: Sprite2D = stock[index]
			LivestockMotion.place(sprite,Vector2.ZERO,KINDS[index],1.0,"showcase",frame*.1)
			var behavior: int = sprite.frame_coords.y
			card.statuses[index] = behavior
			visits[index][behavior] = true
		card.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var picture: Image = viewport.get_texture().get_image()
		if picture.save_png(output.path_join("livestock-%03d.png" % frame))!=OK:
			quit(1)
			return
	for index: int in range(stock.size()):
		if visits[index].size()!=3:
			printerr("FAIL viewport skipped a livestock behavior ",KINDS[index])
			quit(1)
			return
	print("PASS 96 gameplay render frames of six painted livestock life cycles at consistent relative scale")
	quit()
