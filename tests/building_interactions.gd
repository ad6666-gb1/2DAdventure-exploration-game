extends SceneTree

var errors: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,91937)
	var actor: Dictionary = game.call("add_player","resident","住民")
	var map: Node = root.get_node("ZoneManager")
	var home: Dictionary = map.get("zones")["home_island"]
	var catalog: Node = root.get_node("ConfigDB")
	var install: Script = load("res://src/systems/building/construction.gd")
	var point: Vector2 = Vector2(784,784)
	var key: String = "24,24"
	home.terrain[key] = "grass"
	home.props.erase(key)
	home.portals.erase(key)
	var count: int = 0
	for spec: Dictionary in catalog.call("rows","buildings"):
		home.buildings.clear()
		home.occupancy.clear()
		home.farms.clear()
		actor.x = point.x+27.0
		actor.y = point.y+14.0
		var thing: Dictionary = install.call("install",home,spec.id,point,"resident",0)
		var result: String = _interact(game,thing.id,point)
		_expect(not result.is_empty() and float(thing.get("use_span",0))>0 and not str(thing.get("use_kind","")).is_empty(),"interactive item %s" % spec.id)
		if actor.get("sleeping",false):
			_interact(game,thing.id,point)
		game.call("move","resident",Vector2.RIGHT,false)
		game.call("move","resident",Vector2.ZERO,false)
		count += 1
	_expect(count == 96,"all 96 placeables including the wayfarer lantern were exercised")
	home.buildings.clear()
	home.occupancy.clear()
	home.farms.clear()
	var floor_tile: Dictionary = install.call("install",home,"wood_floor",point,"resident",0)
	var light: Dictionary = install.call("install",home,"lantern",point,"resident",0)
	actor.x = point.x+30.0
	actor.y = point.y
	var default_lit: bool = bool(light.get("lit",false))
	_interact(game,light.id,point)
	_expect(light.get("lit",false)!=default_lit and light.get("use_kind")=="flame" and not floor_tile.has("use_kind"),"exact target toggles lamp without selecting overlapping floor")
	_interact(game,floor_tile.id,point)
	_expect(floor_tile.get("use_kind")=="surface","co-located floor can be selected explicitly")
	actor.x = point.x+300.0
	_interact(game,light.id,point)
	_expect(light.get("lit",false)!=default_lit,"remote request cannot toggle object")
	actor.x = point.x+30.0
	game.call("tick",2.5)
	_expect(not light.has("use_kind") and light.get("lit",false)!=default_lit,"animation expires while switch state persists")
	var chair: Dictionary = install.call("install",home,"chair",point+Vector2(0,12),"resident",0)
	actor.x = point.x+26.0
	actor.y = point.y+12.0
	_interact(game,chair.id,point+Vector2(0,12))
	_expect(actor.get("seat_site")==chair.id and actor.action=="sit" and chair.get("seated_by")=="resident","chair keeps a real seated actor on its contact point")
	game.call("tick",0.75)
	_expect(actor.action=="sit" and absf(float(actor.y)-point.y-14.0)<0.01,"seated pose persists after entrance animation")
	game.call("move","resident",Vector2.RIGHT,false)
	_expect(not actor.has("seat_site") and not chair.has("seated_by"),"moving leaves the occupied seat")
	game.call("move","resident",Vector2.ZERO,false)
	var window: Dictionary = install.call("install",home,"wood_window",point,"resident",1)
	actor.x = point.x+26.0
	actor.y = point.y
	_interact(game,window.id,point)
	_expect(window.get("shutters_open")==true and window.get("use_kind")=="shutter","side-view window toggles its shutters")
	_interact(game,window.id,point)
	_expect(window.get("shutters_open")==false,"side-view window closes")
	var door: Dictionary = install.call("install",home,"wood_door",point,"resident",1)
	_interact(game,door.id,point)
	_expect(door.open,"door opens from outside the occupied tile")
	actor.x = point.x
	_interact(game,door.id,point)
	_expect(door.open,"door stays open while somebody stands in the opening")
	actor.x = point.x+26.0
	_interact(game,door.id,point)
	_expect(not door.open,"door can close once the opening is clear")
	var span: Vector2 = Vector2(1010,784)
	var second_tile: Vector2 = span+Vector2(32,0)
	var workbench: Dictionary = install.call("install",home,"workbench",span,"resident",0)
	actor.x = second_tile.x+104.0
	actor.y = second_tile.y
	_interact(game,workbench.id,second_tile)
	_expect(workbench.get("use_kind")=="work","both halves of a wide workstation are interactive")
	var pen: Dictionary = install.call("install",home,"animal_pen",point,"resident",0)
	actor.x = point.x+26.0
	actor.y = point.y
	actor.seed = "carrot"
	var inventory: Script = load("res://src/core/inventory.gd")
	inventory.call("give",actor.bag,"stock_egg",1)
	_interact(game,pen.id,point)
	_expect(home.farms.get(key,{}).get("seed")=="egg" and actor.seed=="carrot" and inventory.call("count",actor.bag,"stock_egg")==0,"facility automatically uses compatible livestock without changing the selected seed")
	_interact(game,pen.id,point)
	_expect(inventory.call("count",actor.bag,"stock_egg")==0,"tending livestock does not duplicate stock")
	_interact(game,light.id,point)
	var saved_lit: bool = bool(light.lit)
	var slot: String = "user://test-building-interactions.save"
	game.set("active_slot",slot)
	_expect(game.call("save")==OK,"interaction state saves")
	var save_manager: Node = root.get_node("SaveManager")
	var loaded: Dictionary = save_manager.call("read_world",slot)
	game.call("begin",rules,91937,loaded)
	var loaded_lamp: Dictionary = map.get("zones")["home_island"].buildings[light.id]
	_expect(loaded_lamp.get("lit")==saved_lit and not loaded_lamp.has("use_kind"),"loaded light state persists and does not replay an expired animation")
	print("Building interaction failures: ",errors," of ",count," placeables")
	quit(0 if errors==0 else 1)

func _interact(game: Node,id: String,point: Vector2) -> String:
	return game.call("command","resident","interact",{"target_id":id,"x":point.x,"y":point.y})

func _expect(passed: bool,label: String) -> void:
	if not passed:
		errors += 1
		printerr("FAIL ",label)
