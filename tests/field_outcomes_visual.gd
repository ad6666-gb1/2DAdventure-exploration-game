extends SceneTree

const PLAYER_ID: String = "field-render"
var game: Node
var island: Node2D
var home: Dictionary
var player: Dictionary
var output: String

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	output = arguments[0] if not arguments.is_empty() else "user://field-outcomes"
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1000,640)
	game = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,68691)
	player = game.call("add_player",PLAYER_ID,"现场巡检")
	home = root.get_node("ZoneManager").get("zones").home_island
	island = load("res://src/ui/world_view.gd").new()
	root.add_child(island)
	island.set("local_id",PLAYER_ID)
	island.get("camera").zoom = Vector2(2.0,2.0)
	root.get_node("TimeManager").set("elapsed",355.0)
	var point: Vector2 = Vector2(784,784)
	var key: String = "24,24"
	for id: String in home.buildings.keys():
		var site: Dictionary = home.buildings[id]
		if point.distance_to(Vector2(site.x,site.y))<140.0:
			home.buildings.erase(id)
	for tile_y: int in range(20,29):
		for tile_x: int in range(20,29):
			var tile: String = "%d,%d" % [tile_x,tile_y]
			home.terrain[tile] = "grass"
			home.props.erase(tile)
			home.farms.erase(tile)
			home.portals.erase(tile)
	load("res://src/systems/building/construction.gd").call("reindex",home)
	home.props[key] = {"kind":"tree","id":"wood","hp":1,"shake":0.0}
	player.x = point.x
	player.y = point.y-52.0
	_update(.26)
	var canopy: Sprite2D = island.get("entries").get("prop:"+key)
	if canopy==null or canopy.modulate.a>.65:
		_fail("foreground foliage must reveal the locally controlled traveler")
		return
	player.x = point.x-32.0
	player.y = point.y+15.0
	_update(.26)
	if canopy.modulate.a<.95:
		_fail("foliage must recover after the traveler leaves its overlap")
		return
	game.call("command",PLAYER_ID,"gather",{"x":point.x,"y":point.y})
	for index: int in range(23):
		_update(0.086)
		var outcome: Sprite2D = island.get("entries").get("outcome:prop:"+key)
		if home.props.has(key):
			if outcome!=null:
				_fail("toppling started before axe contact")
				return
		elif outcome==null or outcome.hframes!=PlantMotion.FRAMES or not _at_foot(outcome,PlantMotion.FALL_BASE,point+Vector2(0,5)):
			_fail("the tree frame changes around its planted trunk")
			return
		if not await _capture("field-tree-%02d.png" % index):
			return
	var wheat: Dictionary = root.get_node("ConfigDB").call("entry","crops","wheat")
	home.farms[key] = {"seed":"wheat","display_stage":wheat.stages,"hours":wheat.growth_hours,
		"tool":1,"water":1.0,"fertility":0.3}
	_update(0.0)
	game.call("command",PLAYER_ID,"harvest",{"x":point.x,"y":point.y})
	for index: int in range(18):
		_update(0.044)
		var cut: Sprite2D = island.get("entries").get("outcome:crop:"+key)
		if cut==null or cut.hframes!=PlantMotion.FRAMES or not _at_foot(cut,PlantMotion.BASE,point+Vector2(0,9)):
			_fail("the harvest drawing lost the crop's old root")
			return
		if not await _capture("field-crop-%02d.png" % index):
			return
	var combat: RefCounted = game.get("combat")
	var meadow_beast: Vector2 = point+Vector2(14,10)
	var airborne: Vector2 = point+Vector2(68,-34)
	combat.call("create_enemy",home,"wolf",meadow_beast)
	var wolf: Dictionary = home.enemies.values().back()
	combat.call("create_enemy",home,"wasp",airborne)
	var wasp: Dictionary = home.enemies.values().back()
	_update(0.0)
	var cache: Variant = root.get_node("AssetLoader").get("animation_atlases")
	var warmed: bool = false
	for attempt: int in range(240):
		var wolf_atlas: Texture2D = cache.request(EncounterMotion.defeat_path("wolf"),7)
		var wasp_atlas: Texture2D = cache.request(EncounterMotion.defeat_path("wasp"),7)
		if wolf_atlas!=null and wasp_atlas!=null:
			warmed = true
			break
		await process_frame
	if not warmed:
		_fail("defeat artwork did not stream")
		return
	combat.call("hurt_enemy",home,wolf.id,9999.0,PLAYER_ID,point)
	combat.call("hurt_enemy",home,wasp.id,9999.0,PLAYER_ID,point)
	var takeoff: Dictionary = {}
	var landed: Dictionary = {}
	var painted_bodies: Dictionary = {}
	for index: int in range(19):
		_update(0.074)
		for pair: Array in [[wolf.id,meadow_beast],[wasp.id,airborne]]:
			var body: Sprite2D = island.get("entries").get("outcome:"+str(pair[0]))
			if body==null or body.vframes!=4 or not _at_foot(body,FieldOutcome.BODY_FOOT,pair[1]):
				_fail("grounded beast and airborne creature retain the correct contact on defeat")
				return
			var shadow: Dictionary = island.get("visible_art").get("outcome:"+str(pair[0]),{})
			if not shadow.has("angle") or not shadow.has("alpha"):
				_fail("live body must use its projected contact shadow")
				return
			if index==0:
				takeoff[pair[0]] = shadow
				painted_bodies[pair[0]] = str(body.get_meta("art_path","")).begins_with(EncounterMotion.PAINTED_ART)
			elif index==15:
				landed[pair[0]] = shadow
		if not await _capture("field-creature-%02d.png" % index):
			return
	for id: String in takeoff:
		var before: Vector2 = takeoff[id].p
		var after: Vector2 = landed[id].p
		var turn: float = absf(float(takeoff[id].angle)-float(landed[id].angle))
		if painted_bodies[id]:
			var start_width: float = float(takeoff[id].width)
			if before.distance_to(after)<start_width*.08 or float(landed[id].width)<start_width*1.22 or turn<.024:
				_fail("the painted defeat shadow did not broaden and settle relative to the body's size")
				return
		elif before.distance_to(after)<3 or turn<0.03:
			_fail("the projected defeat shadow did not translate and turn on impact")
			return
	game.call("tick",2.0)
	island.call("update_view",game.call("viewport_state",PLAYER_ID),0.016)
	if island.get("entries").has("outcome:"+str(wolf.id)):
		_fail("faded bodies are removed from the view")
		return
	var deposit: Vector2 = point+Vector2(-64,64)
	var ore_key: String = "22,26"
	var contact: Vector2 = deposit+Vector2(0,5)
	player.x = deposit.x-30.0
	player.y = deposit.y+14.0
	home.props[ore_key] = {"kind":"rock","id":"iron","hp":1,"shake":0.0}
	_update(0.0)
	var mineral: Sprite2D = island.get("entries").get("prop:"+ore_key)
	if mineral==null or mineral.texture.resource_path.get_file()!="iron.png":
		_fail("the blue iron deposit must show the mineral it yields")
		return
	game.call("command",PLAYER_ID,"gather",{"x":deposit.x,"y":deposit.y})
	for index: int in range(18):
		_update(.058)
		var split: Sprite2D = island.get("entries").get("outcome:prop:"+ore_key)
		if home.props.has(ore_key):
			if split!=null:
				_fail("the mineral cracked before pick contact")
				return
		elif split==null or split.texture.resource_path.get_file()!="topple_iron.png" or not _at_foot(split,FieldOutcome.PROP_FOOT,contact):
			_fail("the same mineral must crack around its original ground contact")
			return
		if index==12 and not await _capture("field-ore.png"):
			return
	if not root.get_node("AssetLoader").get("fallback_hits").is_empty():
		_fail("field render loaded a fallback texture")
		return
	print("PASS live tool contact, tree toppling, crop harvest, mineral matching and defeat shadows")
	quit(0)

func _update(delta: float) -> void:
	game.call("tick",delta)
	island.call("update_view",game.call("viewport_state",PLAYER_ID),delta)

func _at_foot(node: Sprite2D,foot: Vector2,expected: Vector2) -> bool:
	var extent: Vector2 = node.texture.get_size()/Vector2(node.hframes,node.vframes)
	var anchor: Vector2 = node.position+node.scale*(node.offset-extent*0.5+foot)
	return anchor.distance_squared_to(expected)<0.11

func _capture(name: String) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	if frame.save_png(output.path_join(name))==OK:
		return true
	_fail("could not capture %s" % name)
	return false

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)
