extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var model: Script = load("res://src/core/world_session.gd")
	var session: Node = model.new()
	root.add_child(session)
	session.set("active_slot","user://qa-interior.save")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	session.call("begin",rules,49831,{},true,true,true)
	var player: Dictionary = session.call("add_player","room-qa","室内验收")
	var maps: Node = root.get_node("ZoneManager")
	var home: Dictionary = maps.get("zones").home_island
	var hall: Dictionary = home.town_houses["capital:merchant"]
	var doorway := Vector2(hall.x,hall.y+20.0)
	player.x = doorway.x
	player.y = doorway.y
	session.call("command",player.id,"enter_room",{"id":hall.id})
	var indoor: Dictionary = maps.get("zones").get(player.zone,{})
	if player.zone==home.id or indoor.get("interior",{}).get("theme")!="guild":
		_fail("the guild entrance did not lead to its indoor map")
		return
	if indoor.get("settlers",{}).size()<2 or not indoor.buildings.values().any(func(row: Dictionary)->bool: return row.kind=="noticeboard"):
		_fail("guild reception, leadership and commission board are required")
		return
	var doors: Script = load("res://src/core/building_interiors.gd")
	session.call("_new_day",9,false)
	if home.town_houses.size()<8:
		_fail("not all districts built their professional houses")
		return
	var layouts: Dictionary = {}
	for building: Dictionary in home.town_houses.values():
		var entry: Dictionary = doors.call("entry",home,building.id)
		var layout: Dictionary = doors.call("layout",home,entry)
		var theme: String = layout.get("interior",{}).get("theme","")
		if theme.is_empty() or layouts.has(theme) or layout.buildings.size()<8:
			_fail("the town has a missing, empty or duplicated floor plan")
			return
		layouts[theme] = true
	var catalogue: Dictionary = doors.get_script_constant_map().WORKSHOPS
	for kind: String in catalogue:
		var doorway_fixture: Dictionary = {"kind":kind,"owner":player.id,"x":doorway.x,"y":doorway.y}
		var layout: Dictionary = doors.call("layout",home,{"site":kind,"resident":"","title":kind,
			"theme":catalogue[kind],"door":doorway,"owner":player.id,"origin":doorway_fixture})
		if layout.is_empty() or layout.buildings.is_empty():
			_fail("workshop or tower has no room assets: "+kind)
			return
	var save: Dictionary = session.call("_save_snapshot").duplicate(true)
	session.call("begin",rules,49831,save,true,true,true)
	player = session.call("add_player","room-qa","室内验收")
	if player.zone!=indoor.id:
		_fail("the indoor location did not restore")
		return
	var exit: Array = indoor.interior.exit
	player.x = exit[0]
	player.y = exit[1]
	session.call("command",player.id,"exit_room",{})
	if player.zone!=home.id or Vector2(player.x,player.y).distance_to(doorway)>96.0:
		_fail("the indoor exit did not return to its own door")
		return
	if not _check_player_room(session,maps,player):
		return
	print("PASS eight city plans, workshops and towers, furnished player room, guild services and indoor save")
	quit()

func _check_player_room(session: Node,maps: Node,player: Dictionary) -> bool:
	var home: Dictionary = maps.get("zones").home_island
	var origin: Vector2i = maps.call("tile_at",load("res://src/core/world_map.gd").call("spawn_point",home))
	var center: Vector2i = origin+Vector2i(-14,-5)
	var door: Vector2i = center+Vector2i(0,2)
	var builder: Script = load("res://src/systems/building/construction.gd")
	var fixture: Dictionary = {}
	for y: int in range(-2,3):
		for x: int in range(-2,3):
			var tile: Vector2i = center+Vector2i(x,y)
			var key: String = maps.call("key",tile)
			home.terrain[key] = "grass"
			home.props.erase(key)
			if absi(x)==2 or absi(y)==2:
				var installed: Dictionary = builder.call("install",home,"wood_door" if tile==door else "wood_wall",maps.call("center",tile),player.id,0)
				if tile==door:
					fixture = installed
	player.x = fixture.x
	player.y = float(fixture.y)+26.0
	session.call("command",player.id,"enter_room",{"id":fixture.id})
	var cabin: Dictionary = maps.get("zones").get(player.zone,{})
	if cabin.get("interior",{}).get("theme","")!="cabin" or cabin.interior.owner!=player.id:
		_fail("player-built walls and door did not produce their own room")
		return false
	load("res://src/core/inventory.gd").call("give",player.bag,"wood",5)
	var target := Vector2(player.x,player.y-32.0)
	if not str(session.call("command",player.id,"place",{"id":"wood_floor","x":target.x,"y":target.y})).begins_with("已"):
		_fail("the owner could not furnish the linked room")
		return false
	return true

func _fail(reason: String) -> void:
	printerr("FAIL interiors: ",reason)
	quit(1)
