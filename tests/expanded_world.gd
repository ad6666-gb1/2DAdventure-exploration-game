extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var maps: Script = load("res://src/core/world_map.gd")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var zones: Node = root.get_node("ZoneManager")
	var clock: Node = root.get_node("TimeManager")
	rules.call("apply",{"map_scale":12,"natural_nights":true})
	if int(rules.call("to_dict").get("map_scale",0))!=10:
		_fail("map scale must be configurable and bounded")
		return
	var home: Dictionary = maps.call("generate","home_island",49831,0,1,true,true,10)
	if home.get("width",0)!=3640 or home.get("height",0)!=2940 or home.terrain.size()>18000:
		_fail("100-fold island must retain its full dimensions without a whole-map dictionary")
		return
	var spawn: Vector2 = maps.call("spawn_point",home)
	var close: Array[Vector2] = [spawn]
	maps.call("stream",home,close)
	var initial: int = home.props.size()
	if initial<20 or initial>1600:
		_fail("streaming must populate nearby terrain at bounded size")
		return
	var sample: String = ""
	for key: String in home.props:
		if not home.props[key].get("food_patch",false):
			sample = key
			break
	maps.call("remember_prop",home,sample,{})
	home.props.erase(sample)
	var inland: Array[Vector2] = [Vector2(home.width,home.height)*16.0]
	maps.call("stream",home,inland)
	if home.props.size()>1600 or home.props.size()<20:
		_fail("deep interior must populate without retaining both active regions")
		return
	maps.call("stream",home,close)
	if home.props.has(sample):
		_fail("harvested props respawned on chunk reload")
		return
	var harbor: Vector2i = maps.call("harbor_tile",home)
	if not maps.call("walkable",home,zones.call("center",harbor)) or maps.call("surface",home,Vector2i(0,0))!="water":
		_fail("harbor must be reached across a grounded terrain surface")
		return
	clock.call("reset",rules)
	clock.set("elapsed",1100.0)
	clock.get("ready_leases")["player"] = true
	clock.call("advance",1.0,["player"])
	if int(clock.get("day"))!=1 or float(clock.get("elapsed"))<=1100.0:
		_fail("resting may not skip the night")
		return
	clock.set("elapsed",1439.5)
	clock.call("advance",1.0,["player"])
	if int(clock.get("day"))!=2:
		_fail("natural dawn does not advance the calendar")
		return
	if not _wide_routes(maps,zones):
		return
	if not _session_round_trip(rules):
		return
	print("PASS seven 100-fold islands, local resource streaming, harvest persistence and natural dawn")
	quit()

func _wide_routes(maps: Script,zones: Node) -> bool:
	var db: Node = root.get_node("ConfigDB")
	for biome: Dictionary in db.call("rows","biomes"):
		var area: Dictionary = maps.call("generate",biome.id,49831,0,1,true,true,10)
		if int(area.width)!=int(biome.width)*70 or int(area.height)!=int(biome.height)*70 or area.props.size()>1600:
			_fail("expanded region dimensions or streaming budget are incorrect for "+str(biome.id))
			return false
		var dock: Vector2i = maps.call("harbor_tile",area)
		var boss: Vector2i = maps.call("boss_tile",area)
		var stop: Vector2i = IslandLandmark.tile(area)
		for destination: Vector2i in [dock,boss,stop+Vector2i.DOWN]:
			if not maps.call("walkable",area,zones.call("center",destination)):
				_fail("the dock, boss and landmark must sit on passable land in "+str(biome.id))
				return false
		var road: Array = area.wide.road
		for index: int in range(33):
			var y: int = roundi(lerpf(float(road[0]),float(road[1]),float(index)/32.0))
			var tile := Vector2i(int(maps.call("voyage_road_x",area,y)),y)
			if maps.call("surface",area,tile) not in ["path","stone_paving","boards","footing_stone"]:
				_fail("a main route sample did not connect across "+str(biome.id))
				return false
	return true

func _session_round_trip(rules: Resource) -> bool:
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	var slot: String = "user://test-expansion-round-trip.save"
	session.set("active_slot",slot)
	session.call("begin",rules,49831,{},true,true,true)
	var player: Dictionary = session.call("add_player","world-qa","验收旅人")
	var maps: Node = root.get_node("ZoneManager")
	var home: Dictionary = maps.get("zones").home_island
	var point := Vector2(player.x,player.y)
	var land: Dictionary = {"x":point.x,"y":point.y}
	session.call("command",player.id,"quest",{"mode":"track","id":"plot"})
	var claimed: String = session.call("command",player.id,"claim_plot",land)
	if not claimed.begins_with("已") or home.get("town_houses",{}).size()<4:
		_fail("100-fold save must allow an opening plot and have a capital")
		return false
	session.call("command",player.id,"quest",{"mode":"priority","id":"plot","priority":1})
	session.call("command",player.id,"quest",{"mode":"archive","id":"plot"})
	var ground: Script = load("res://src/core/world_map.gd")
	var tile := Vector2i(int(point.x/32),int(point.y/32))
	var tile_key: String = maps.call("key",tile)
	var original: String = ground.call("surface",home,tile)
	var builder: Script = load("res://src/systems/building/construction.gd")
	var painter: Node2D = load("res://src/ui/world_view.gd").new()
	builder.call("install",home,"wood_floor",point,player.id,0)
	var bounds := Rect2(point-Vector2(64,64),Vector2(128,128))
	var foundation: Dictionary = painter.call("_founded_terrain",home,bounds)
	home.buildings.erase("floor:"+tile_key)
	var uncovered: Dictionary = painter.call("_founded_terrain",home,bounds)
	painter.free()
	if foundation.get(tile_key)!="boards" or uncovered.has(tile_key) or ground.call("surface",home,tile)!=original:
		_fail("the foundation layer must uncover the same underlying terrain when removed")
		return false
	var removed: String = home.props.keys()[0]
	ground.call("remember_prop",home,removed,{})
	home.props.erase(removed)
	if session.call("save")!=OK:
		_fail("maximum-scale archive did not write")
		return false
	var saved: Dictionary = root.get_node("SaveManager").call("read_world",slot)
	if saved.is_empty() or not saved.zones.home_island.props.is_empty():
		_fail("streaming caches leaked into the save")
		return false
	session.call("begin",rules,49831,saved,true,true,true)
	player = session.call("add_player","world-qa","验收旅人")
	home = maps.get("zones").home_island
	var progress: Dictionary = player.quest_log.entries.plot
	if not progress.get("archived",false) or int(progress.priority)!=1 or home.props.has(removed):
		_fail("quest archive, priority or harvested land did not restore")
		return false
	return true

func _fail(detail: String) -> void:
	printerr("FAIL ",detail)
	quit(1)
