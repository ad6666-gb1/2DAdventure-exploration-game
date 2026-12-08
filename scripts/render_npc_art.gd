extends SceneTree

const BATCH: int = 1

class MotionAtlas extends Node2D:
	var people: Array[String] = []
	var states: Array[String] = []

	func _draw() -> void:
		var cell: Vector2i = IslanderMotion.CELL
		for index: int in range(people.size()):
			var person: String = people[index]
			var costume: Dictionary = AvatarArt.npc_style(person)
			for state: int in range(states.size()):
				var pose: String = states[state]
				var movement: bool = pose in ["walk","run"]
				for view: int in range(4):
					var row: int = (index*states.size()+state)*4+view
					for frame: int in range(IslanderMotion.FRAMES):
						var unit: float = float(frame)/IslanderMotion.FRAMES
						var point: Vector2 = Vector2((frame+0.5)*cell.x,row*cell.y+IslanderMotion.BASELINE)
						var tempo: float = IslanderMotion.tempo(pose)
						if movement:
							var stride: float = (IslanderMotion.NPC_RUN if pose=="run" else IslanderMotion.NPC_WALK)/AvatarArt.WORLD_SCALE
							IslanderStride.draw(self,person,point,IslanderMotion.SCALE,view,unit,pose=="run",1.0,stride)
						else:
							AvatarArt.draw_at(self,costume,point,IslanderMotion.SCALE,view,unit,pose,false,null,person,
								0.0,0.0,unit/tempo)

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var catalog: Node = root.get_node("ConfigDB")
	var roster: Array[String] = []
	var details_only: bool = "--work-details" in OS.get_cmdline_user_args()
	for row: Dictionary in catalog.call("rows","npcs"):
		if row.type!="order" and (not details_only or row.id in ["chef","herbalist"]):
			roster.append(str(row.id))
	var atlas: MotionAtlas = MotionAtlas.new()
	var canvas: SubViewport = SubViewport.new()
	var cell: Vector2i = IslanderMotion.CELL
	var states: Array[String] = ["work"]
	if not details_only:
		states = IslanderMotion.POSES
	atlas.states = states
	canvas.size = Vector2i(cell.x*IslanderMotion.FRAMES,cell.y*BATCH*states.size()*4)
	canvas.transparent_bg = true
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	canvas.add_child(atlas)
	DirAccess.make_dir_recursive_absolute(IslanderMotion.PATH)
	var count: int = 0
	for start: int in range(0,roster.size(),BATCH):
		atlas.people = roster.slice(start,start+BATCH)
		atlas.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = canvas.get_texture().get_image()
		for index: int in range(atlas.people.size()):
			var person: String = atlas.people[index]
			for state: int in range(states.size()):
				var top: int = (index*states.size()+state)*4*cell.y
				var region: Image = image.get_region(Rect2i(0,top,canvas.size.x,cell.y*4))
				var path: String = IslanderMotion.texture_path(person,states[state])
				if not region.get_used_rect().has_area() or region.save_png(path)!=OK:
					printerr("Failed to save ",path)
					quit(1)
					return
				count += 1
				if states[state]=="idle":
					var excerpt: Image = region.get_region(Rect2i(0,0,6*cell.x,cell.y))
					excerpt.save_png("res://assets/sprites/characters/npcs/"+person+"_motion.png")
	print("PASS ",roster.size()," islanders, ",count," sixteen-frame four-direction action sheets")
	quit()
