extends SceneTree

class Lineup extends Node2D:
	var phase: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,get_viewport_rect().size),Color("#dfd2b7"))
		var font: Font = ThemeDB.fallback_font
		draw_string(font,Vector2(22,34),"四向步行 · 主角在上，岛民在下",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#493b31"))
		var look: Dictionary = AvatarArt.DEFAULT
		for column: int in range(4):
			var direction: int = [0,3,1,2][column]
			var view: int = mini(direction,2)
			for row: int in range(2):
				var at: Vector2 = Vector2(113+column*195,202+row*181)
				draw_rect(Rect2(at-Vector2(87,150),Vector2(172,167)),Color("#c3bc9f"))
				draw_line(at+Vector2(-64,0),at+Vector2(64,0),Color("#a89a7b"),1.0)
				if row==0:
					var name: String = AvatarArtwork.figure_name(look,view,"")
					IslanderStride.draw_figure(self,AvatarArtwork.figure(look,view,""),AvatarArtwork.soles(name),at,1.94,
						direction,phase,false,1.0,AvatarGait.WALK_CYCLE/AvatarArt.WORLD_SCALE)
				else:
					IslanderStride.draw(self,"smith",at,1.94,direction,phase,false,1.0,IslanderMotion.NPC_WALK/AvatarArt.WORLD_SCALE)

func _initialize() -> void:
	call_deferred("_record")

func _record() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(815,416)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var lineup: Lineup = Lineup.new()
	canvas.add_child(lineup)
	var unique: Dictionary = {}
	for frame: int in range(32):
		lineup.phase = float(frame)/32.0
		lineup.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var picture: Image = canvas.get_texture().get_image()
		unique[hash(picture.get_data())] = true
		if picture.save_png(output.path_join("footfall-%02d.png" % frame))!=OK:
			quit(1)
			return
	if unique.size()!=32:
		printerr("FAIL there are repeated rendered footfall poses")
		quit(1)
		return
	print("PASS 32 rendered rigid-boot poses with four headings for player and resident")
	quit()
