extends SceneTree

var destination: String
var main: Node
var ui: Node
var world: Node

func _initialize() -> void:
	call_deferred("_tour")

func _tour() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Missing screenshot destination")
		quit(1)
		return
	destination = args[0]
	DirAccess.make_dir_recursive_absolute(destination)
	DisplayServer.window_set_size(Vector2i(1024,576) if "--small" in args else Vector2i(1280,800))
	main = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	ui = main.get("ui")
	world = main.get("session")
	world.set("active_slot","user://visual-tour.save")
	if "--routes-only" in args:
		await _route_proof()
		return
	if "--motion-only" in args:
		main.call("_start","solo",{"name":"艾尔德","seed":49831,"enable_raid":false,"legacy_fixture":true})
		main.set_physics_process(false)
		await _record_motion(world.get("players").values()[0])
		print("PASS 126 captured locomotion frames")
		quit()
		return
	if "--life-only" in args:
		main.call("_start","solo",{"name":"艾尔德","seed":49831,"enable_raid":false,"legacy_fixture":true})
		main.set_physics_process(false)
		var areas: Dictionary = root.get_node("ZoneManager").get("zones")
		var view_camera: Camera2D = main.get("painter").get("camera")
		await _living_world_proof(areas.home_island,world.get("players").values()[0],view_camera,true)
		print("PASS captured 56 frames of social activity and fixture interactions")
		quit()
		return
	await _capture("01-title")
	ui.call("open_setup","solo")
	await _capture("02-world-setup")
	ui.call("open_appearance","setup")
	await _capture("03-avatar")
	ui.call("close_panel")
	var original: Dictionary = ui.get("appearance").duplicate()
	ui.set("appearance",{"gender":1,"hair":4,"face":1,"eyes":2,"skin":2,"hair_color":1,
		"outfit":2,"outfit_color":1,"accessory":3})
	ui.call("open_appearance","setup")
	await _capture("21-avatar-variant")
	ui.set("appearance",original)
	ui.call("close_panel")
	ui.call("open_setup","host")
	await _capture("04-host-settings")
	ui.call("open_lobby")
	await _capture("05-local-lobby")
	ui.call("close_panel")
	main.call("_start","solo",{"name":"艾尔德","seed":49831,"enable_raid":false,"legacy_fixture":true})
	main.set_physics_process(false)
	await _capture("06-home")
	for row: Array in [["bag","","07-inventory"],["build","","08-construction"],["craft","20,19","09-workbench"],
		["storage","33,21","10-storage"],["shop","31,19","11-shop"],["board","","12-guild"],["map","","13-map"],["pause","","14-pause"]]:
		var demo: Dictionary = world.get("players").values()[0]
		var zones: Dictionary = root.get_node("ZoneManager").get("zones")
		if not str(row[1]).is_empty():
			var use_at: Dictionary = zones.home_island.buildings[row[1]]
			demo.x = use_at.x
			demo.y = float(use_at.y)+26.0
		await process_frame
		ui.call("show_panel",row[0],row[1])
		await _capture(row[2])
		ui.call("close_panel")
	var player: Dictionary = world.get("players").values()[0]
	var zones: Dictionary = root.get_node("ZoneManager").get("zones")
	var home: Dictionary = zones.home_island
	player.x = 1008.0
	player.y = 647.0
	home.visitors["qa_buyer"] = {"id":"qa_buyer","kind":"merchant","x":1046.0,"y":647.0,"state":"haggle",
		"action":"idle","facing":1,"offer":28,"patience":18.0,"item":"wheat"}
	await process_frame
	await _capture("17-islanders")
	var camera: Camera2D = main.get("painter").get("camera")
	var zoom: Vector2 = camera.zoom
	camera.zoom = Vector2(2.4,2.4)
	await _capture("19-character-detail")
	camera.zoom = zoom
	ui.call("show_panel","haggle","qa_buyer")
	var paper: Control = ui.get("frame")
	var portrait: TextureRect = paper.find_child("DialoguePortrait",true,false) as TextureRect
	if portrait==null or portrait.texture==null or portrait.texture.resource_path!=WorldArt.catalog_path("npcs",{"id":"merchant"}):
		printerr("FAIL seated dialogue is missing the buyer's full portrait")
		quit(1)
		return
	await _capture("15-haggle")
	ui.call("close_panel")
	home.visitors.erase("qa_buyer")
	var room: Rect2 = WorldArt.home_shelter(home)
	player.x = room.end.x+42.0
	player.y = room.end.y-12.0
	await _capture("20-shelter-scale",0.62)
	await _placement_proof(home,player,camera)
	await _stock_proof(home,player,camera)
	await _encounter_proof(home,player,camera)
	await _living_world_proof(home,player,camera,false)
	ui.call("open_display","pause")
	await _capture("16-display")
	ui.call("close_panel")
	ui.call("close_panel")
	for biome_row: Dictionary in root.get_node("ConfigDB").call("rows","biomes"):
		var biome: String = str(biome_row.id)
		var next: Dictionary = load("res://src/core/world_map.gd").call("generate",biome,49831,1,1)
		world.get("combat").populate(next,49831)
		zones[next.id] = next
		player.zone = next.id
		player.x = float(next.width)*16.0
		player.y = float(next.height)*16.0
		await _capture("zone-"+biome)
	player.zone = "home_island"
	player.x = 845.0
	player.y = 713.0
	await _capture("18-movement-start")
	main.call("_return")
	await create_timer(0.3).timeout
	var fallbacks: Dictionary = root.get_node("AssetLoader").get("fallback_hits")
	if not fallbacks.is_empty():
		printerr("FAIL a live scene used missing artwork: ",fallbacks)
		quit(1)
		return
	print("PASS rendered title, all panels, six biomes and optional game motion")
	quit()

func _route_proof() -> void:
	main.call("_start","solo",{"name":"巡岛","seed":49831,"enable_raid":false})
	main.set_physics_process(false)
	var player: Dictionary = world.get("players").values()[0]
	var manager: Node = root.get_node("ZoneManager")
	var maps: Script = load("res://src/core/world_map.gd")
	var areas: Dictionary = manager.get("zones")
	var painter: Node = main.get("painter")
	for biome: String in IslandLandmark.PLACES:
		var zone: Dictionary = areas.home_island if biome=="home_island" else maps.call("generate",biome,49831,0,1,true,true)
		areas[zone.id] = zone
		player.zone = zone.id
		var ground: Vector2 = manager.call("center",IslandLandmark.tile(zone))
		player.x = ground.x
		player.y = ground.y+64.0 if biome!="home_island" else ground.y+32.0
		if not maps.call("walkable",zone,Vector2(player.x,player.y)):
			printerr("FAIL no walkable approach to ",biome)
			quit(1)
			return
		await _capture("landmark-"+biome)
		var sprite: Sprite2D = painter.get("entries").get("landmark")
		var path: String = IslandLandmark.ART+biome+".png"
		if sprite==null or sprite.texture.resource_path!=path or sprite.position!=ground+Vector2(0,6):
			printerr("FAIL missing or ungrounded landmark ",biome)
			quit(1)
			return
		var sprite_box: Rect2i = WorldArt.visible_sprite_box(sprite.texture)
		var foot: Vector2 = sprite.offset-Vector2(sprite.texture.get_size())*0.5+Vector2(sprite_box.get_center().x,sprite_box.end.y)
		if absf(foot.y*sprite.scale.y)>1.0:
			printerr("FAIL landmark silhouette is above its footing ",biome)
			quit(1)
			return
		var choice: Dictionary = main.call("_target",Vector2(player.x,player.y),ground-Vector2(0,32))
		var detail: String = world.call("command",str(player.id),"interact",{"x":ground.x,"y":ground.y,"target_id":IslandLandmark.TARGET})
		if choice.get("kind","")!="landmark" or detail!=IslandLandmark.PLACES[biome].detail or player.action!="inspect":
			printerr("FAIL landmark inspection did not use the live interaction ",biome)
			quit(1)
			return
		player.action = "idle"
		ui.call("show_panel","map")
		await _capture("chart-"+biome)
		var chart: Control = ui.get("last_map")
		if chart==null or chart.get("terrain_image")==null:
			printerr("FAIL no live chart for ",biome)
			quit(1)
			return
		ui.call("close_panel")
		if biome in ["home_island","meadow"]:
			var harbor: Vector2i = maps.call("harbor_tile",zone)
			var berth: Vector2i = Vector2i(int(zone.anchorage[0]),int(zone.anchorage[1]))
			var boards: Vector2 = manager.call("center",harbor)
			player.x = boards.x
			player.y = boards.y
			await _capture("dock-"+biome,0.96)
			var skiff: Sprite2D = painter.get("entries").get("voyage-skiff")
			var target: Dictionary = main.call("_target",boards,boards)
			if skiff==null or skiff.texture.resource_path!="res://assets/sprites/ui/arrival_sail.png" \
				or manager.call("tile_at",skiff.position)!=berth or zone.terrain.get(manager.call("key",berth))!="water" \
				or target.get("kind","")!="harbor":
				printerr("FAIL visible sailing dock is missing its moored skiff or interaction: ",biome)
				quit(1)
				return
	if not root.get_node("AssetLoader").get("fallback_hits").is_empty():
		printerr("FAIL a map landmark loaded placeholder art")
		quit(1)
		return
	print("PASS seven landmark contact anchors, seven live map panels and two interactive coastal docks")
	quit()

func _placement_proof(home: Dictionary, player: Dictionary, camera: Camera2D) -> void:
	var craft: Script = load("res://src/systems/building/construction.gd")
	var manager: Node = root.get_node("ZoneManager")
	var origin: Vector2i = Vector2i.ZERO
	for y: int in range(15,33):
		if origin!=Vector2i.ZERO:
			break
		for x: int in range(9,35):
			var usable: bool = true
			for offset: int in range(4):
				var k: String = manager.call("key",Vector2i(x+offset,y))
				if home.terrain.get(k,"grass")!="grass" or home.props.has(k) or home.buildings.has(k) or home.farms.has(k) or home.portals.has(k):
					usable = false
					break
			if usable:
				origin = Vector2i(x,y)
				break
	if origin==Vector2i.ZERO:
		printerr("FAIL no clear grass for placing the QA buildings")
		quit(1)
		return
	var center: Vector2 = manager.call("center",origin)
	var actor_at: Vector2 = center+Vector2(51,62)
	player.x = actor_at.x
	player.y = actor_at.y
	var saved_zoom: Vector2 = camera.zoom
	camera.zoom = Vector2(2.25,2.25)
	await _capture("22-placement-before",0.55)
	var placements: Array[String] = []
	for i: int in range(3):
		var at: Vector2 = center+Vector2([0,64,96][i],0)
		var installed: Dictionary = craft.call("install",home,["furnace","arrow_tower","lantern"][i],at,str(player.id),0)
		placements.append(str(installed.id))
	var combat: RefCounted = world.get("combat")
	var drop_at: Vector2 = center+Vector2(5,70)
	combat.call("spawn_loot",home,"wheat",2,1,drop_at)
	var drop_id: String = str(home.drops.keys().back())
	var painter: Node = main.get("painter")
	var sample: Rect2 = Rect2(center-Vector2(48,48),Vector2(200,120))
	var fitted: Dictionary = painter.call("_founded_terrain",home,sample)
	for col: int in range(3):
		var k: String = manager.call("key",origin+Vector2i(col,0))
		if fitted.get(k,"grass")!="footing_stone":
			printerr("FAIL installed base does not replace grass across the occupied footprint")
			quit(1)
			return
	await _capture("23-placement-after",0.25)
	if not _seen_wheat(painter,drop_at):
		printerr("FAIL actual wheat pickup artwork did not render at the ground contact")
		quit(1)
	home.drops.erase(drop_id)
	for id: String in placements:
		home.buildings.erase(id)
	craft.call("reindex",home)
	var recovered: Dictionary = painter.call("_founded_terrain",home,sample)
	if recovered.has(manager.call("key",origin)):
		printerr("FAIL removing the building failed to restore its original ground")
		quit(1)
	var furniture: Array[String] = ["lantern","stool","chair","bench","desk"]
	var spacing: Array[float] = [-11.0,19.0,53.0,96.0,150.0]
	placements.clear()
	for index: int in range(furniture.size()):
		var piece: Dictionary = craft.call("install",home,furniture[index],center+Vector2(spacing[index],9),str(player.id),0)
		placements.append(str(piece.id))
	await _capture("26-furniture-scale",0.25)
	for id: String in placements:
		home.buildings.erase(id)
	craft.call("reindex",home)
	camera.zoom = saved_zoom

func _seen_wheat(painter: CanvasItem, drop: Vector2) -> bool:
	var image: Image = root.get_texture().get_image()
	var window_point: Vector2 = root.get_final_transform()*painter.get_global_transform_with_canvas()*drop
	var region: Rect2i = Rect2i(Vector2i(window_point)-Vector2i(16,34),Vector2i(32,35))
	region = region.intersection(image.get_used_rect())
	var wheat_pixels: int = 0
	for y: int in range(region.position.y,region.end.y):
		for x: int in range(region.position.x,region.end.x):
			var sample: Color = image.get_pixel(x,y)
			if sample.r>sample.g+0.12 and sample.g>sample.b+0.14:
				wheat_pixels += 1
	return wheat_pixels>=10

func _stock_proof(home: Dictionary, player: Dictionary, camera: Camera2D) -> void:
	var craft: Script = load("res://src/systems/building/construction.gd")
	var manager: Node = root.get_node("ZoneManager")
	var catalog: Node = root.get_node("ConfigDB")
	var origin: Vector2i = Vector2i.ZERO
	for y: int in range(17,33):
		if origin!=Vector2i.ZERO:
			break
		for x: int in range(8,36):
			var usable: bool = true
			for offset: int in range(6):
				var k: String = manager.call("key",Vector2i(x+offset,y))
				if home.terrain.get(k,"grass") not in ["grass","path"] or home.props.has(k) or home.buildings.has(k) or home.farms.has(k) or home.portals.has(k):
					usable = false
					break
			if usable:
				origin = Vector2i(x,y)
				break
	if origin==Vector2i.ZERO:
		printerr("FAIL no room to showcase the six husbandry assets")
		quit(1)
		return
	var livestock: Array[String] = ["honey","egg","milk","trout","silk","wool"]
	var keys: Array[String] = []
	for index: int in range(livestock.size()):
		var tile: Vector2i = origin+Vector2i(index,0)
		var k: String = manager.call("key",tile)
		var crop: Dictionary = catalog.call("entry","crops",livestock[index])
		craft.call("install",home,crop.facility,manager.call("center",tile),str(player.id),0)
		home.farms[k] = {"seed":livestock[index],"water":1.0,"display_stage":crop.stages}
		keys.append(k)
	var center: Vector2 = manager.call("center",origin+Vector2i(2,0))
	player.x = center.x
	player.y = center.y+52.0
	var saved_zoom: Vector2 = camera.zoom
	camera.zoom = Vector2(2.35,2.35)
	await _capture("24-livestock",0.57)
	var sprites: Dictionary = main.get("painter").get("entries")
	for index: int in range(keys.size()):
		var k: String = keys[index]
		var node: Sprite2D = sprites.get("farm:"+k)
		if node==null or Vector2i(node.hframes,node.vframes)!=Vector2i(LivestockMotion.FRAMES,LivestockMotion.STATES) or node.texture.resource_path!=LivestockMotion.AUTHORED+livestock[index]+".png":
			printerr("FAIL farm still displays produce instead of active livestock: ",livestock[index])
			quit(1)
			return
		home.farms.erase(k)
		home.buildings.erase(k)
	craft.call("reindex",home)
	camera.zoom = saved_zoom

func _encounter_proof(home: Dictionary, player: Dictionary, camera: Camera2D) -> void:
	var combat: RefCounted = world.get("combat")
	var origin: Vector2 = _motion_route(str(player.zone))
	if not origin.is_finite():
		printerr("FAIL no open spot to showcase encounter animations")
		quit(1)
		return
	player.x = origin.x+65.0
	player.y = origin.y+80.0
	var zoom: Vector2 = camera.zoom
	camera.zoom = Vector2(1.82,1.82)
	await create_timer(0.55).timeout
	var actors: Array[String] = []
	var kinds: Array[String] = ["hare","wasp","meadow_elite","ruins_elite","raider_runner","sparker"]
	var poses: Array[String] = ["sleep","idle","warn","attack","idle","eat"]
	var cache: Variant = root.get_node("AssetLoader").get("animation_atlases")
	var prepared: bool = false
	for attempt: int in range(240):
		var ready: int = 0
		for index: int in range(kinds.size()):
			if cache.request(EncounterMotion.texture_path(kinds[index],poses[index]),5)!=null:
				ready += 1
		if ready==kinds.size():
			prepared = true
			break
		await process_frame
	if not prepared:
		printerr("FAIL encounter demonstration did not stream")
		quit(1)
		return
	for index: int in range(kinds.size()):
		var before: Array = home.enemies.keys()
		combat.call("create_enemy",home,kinds[index],origin+Vector2(index*34.0-17.0,9.0+float(index%2)*15.0))
		for id: String in home.enemies:
			if not before.has(id):
				var model: Dictionary = home.enemies[id]
				model.action = poses[index]
				model.target_x = float(model.x)+50.0
				model.target_y = float(model.y)
				if model.action=="warn":
					model.windup = 0.8
				actors.append(id)
				break
	await _capture("25-enemy-actions",0.14)
	var sprites: Dictionary = main.get("painter").get("entries")
	for index: int in range(actors.size()):
		var id: String = actors[index]
		var node: Sprite2D = sprites.get(id)
		var expected: String = EncounterMotion.texture_path(kinds[index],poses[index])
		if node==null or node.hframes!=EncounterMotion.FRAMES or node.vframes!=4 or node.texture.resource_path!=expected:
			printerr("FAIL encounter did not follow its intended action sheet: ",expected)
			quit(1)
			return
		home.enemies.erase(id)
	camera.zoom = zoom

func _capture(file: String, wait_time: float=0.14) -> void:
	await create_timer(wait_time).timeout
	await RenderingServer.frame_post_draw
	var paper: Control = ui.get("frame")
	if not str(ui.get("panel")).is_empty() and is_instance_valid(paper):
		var visible: Rect2 = root.get_visible_rect()
		if not visible.grow(2.0).encloses(paper.get_global_rect()):
			printerr("FAIL panel outside usable canvas: ",file," ",paper.get_global_rect()," in ",visible)
			quit(1)
	var image: Image = root.get_texture().get_image()
	if file.begins_with("motion/") or file.begins_with("life-motion/"):
		var center: Vector2i = image.get_size()/2
		image = image.get_region(Rect2i(center-Vector2i(224,144),Vector2i(448,288)))
	var result: Error = image.save_png(destination.path_join(file+".png"))
	if result!=OK:
		printerr("Failed to capture ",file)
		quit(1)

func _living_world_proof(home: Dictionary, player: Dictionary, camera: Camera2D, record: bool) -> void:
	var market: RefCounted = world.get("market")
	var timekeeper: Node = root.get_node("TimeManager")
	var saved_time: float = timekeeper.get("elapsed")
	var saved_zoom: Vector2 = camera.zoom
	timekeeper.set("elapsed",205.0)
	var speaker: Dictionary = {}
	var listener: Dictionary = {}
	for iteration: int in range(1150):
		market.call("tick",home,world.get("players"),0.08)
		for actor: Dictionary in home.visitors.values():
			if actor.get("state","")=="chat" and actor.get("action","")=="talk":
				var other: Dictionary = home.visitors.get(actor.get("social_partner",""),{})
				if other.get("action","")=="listen":
					speaker = actor
					listener = other
					break
		if not speaker.is_empty():
			break
	if speaker.is_empty():
		printerr("FAIL no autonomous conversation appeared in the live village")
		quit(1)
		return
	var midpoint: Vector2 = Vector2(float(speaker.x)+float(listener.x),float(speaker.y)+float(listener.y))*0.5
	player.x = midpoint.x
	player.y = midpoint.y+52.0
	camera.zoom = Vector2(2.18,2.18)
	if not record:
		await _capture("27-npc-social",0.48)
	else:
		await create_timer(0.48).timeout
	if record:
		DirAccess.make_dir_recursive_absolute(destination.path_join("life-motion"))
		for index: int in range(28):
			market.call("tick",home,world.get("players"),0.10)
			await _capture("life-motion/%03d" % index,0.057)
	var origin: Vector2 = _motion_route(str(player.zone))
	if not origin.is_finite():
		printerr("FAIL no clear patch for fixture animation checks")
		quit(1)
		return
	var construction: Script = load("res://src/systems/building/construction.gd")
	var samples: Array[String] = ["lantern","bell","teaset","wheel","chair"]
	var fixtures: Array[Dictionary] = []
	var reply: String = ""
	for index: int in range(samples.size()):
		var placed: Dictionary = construction.call("install",home,samples[index],origin+Vector2(index*35.0,25),str(player.id),0)
		fixtures.append(placed)
		var at: Vector2 = Vector2(float(placed.x),float(placed.y))
		player.x = at.x+10.0
		player.y = at.y+26.0
		reply = world.call("command",str(player.id),"interact",{"target_id":placed.id,"x":at.x,"y":at.y})
	if player.get("action","")!="sit":
		printerr("FAIL a used chair does not seat the player in the live world: ",reply)
		quit(1)
		return
	camera.zoom = Vector2(1.95,1.95)
	if not record:
		await _capture("28-fixture-motion",0.3)
	else:
		await create_timer(0.3).timeout
	var entries: Dictionary = main.get("painter").get("entries")
	for fixture: Dictionary in fixtures:
		var animation: Sprite2D = entries.get("fixture-motion:"+str(fixture.id))
		if animation==null or animation.hframes!=8 or animation.texture.resource_path!=BuildingMotion.effect_path(str(fixture.use_kind)):
			printerr("FAIL a usable object did not display its painted animation: ",fixture.kind)
			quit(1)
			return
	if record:
		for index: int in range(28,56):
			await _capture("life-motion/%03d" % index,0.058)
	world.call("move",str(player.id),Vector2.RIGHT,false)
	world.call("move",str(player.id),Vector2.ZERO,false)
	for fixture: Dictionary in fixtures:
		home.buildings.erase(fixture.id)
	construction.call("reindex",home)
	timekeeper.set("elapsed",saved_time)
	camera.zoom = saved_zoom

func _record_motion(player: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(destination.path_join("motion"))
	var entity: String = str(player.id)
	var origin: Vector2 = _motion_route(str(player.zone))
	if not origin.is_finite():
		printerr("FAIL no open route for the locomotion recording")
		quit(1)
		return
	player.x = origin.x
	player.y = origin.y
	var camera: Camera2D = main.get("painter").get("camera")
	camera.zoom = Vector2(1.65,1.65)
	await create_timer(0.42).timeout
	for index: int in range(126):
		var axis: Vector2 = Vector2.ZERO
		if index>=9 and index<41:
			axis = Vector2.RIGHT
		elif index>=41 and index<61:
			axis = Vector2.DOWN
		elif index>=61 and index<79 or index>=101 and index<113:
			axis = Vector2.LEFT
		elif index>=79 and index<101:
			axis = Vector2.UP
		var run: bool = index>=29 and index<41 or index>=61 and index<79
		world.call("move",entity,axis,run)
		world.call("tick",1.0/30.0)
		await _capture("motion/%03d" % index,0.032)

func _motion_route(zone: String) -> Vector2:
	for y: int in range(416,1057,32):
		for x: int in range(576,1057,32):
			var origin: Vector2 = Vector2(x,y)
			var usable: bool = true
			for dy: int in range(-12,85,12):
				for dx: int in range(-12,151,12):
					if not world.call("_walkable",zone,origin+Vector2(dx,dy)):
						usable = false
						break
				if not usable:
					break
			if usable:
				return origin
	return Vector2.INF

