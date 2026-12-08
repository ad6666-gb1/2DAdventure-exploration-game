extends SceneTree

var errors: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var session_script: Script = load("res://src/core/world_session.gd")
	if session_script == null or not session_script.can_instantiate():
		printerr("FAIL: session cannot compile")
		quit(1)
		return
	var game: Node = session_script.new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply", {"enable_raid":false})
	game.call("begin",rules,90832)
	var p: Dictionary = game.call("add_player","solo","测试玩家")
	var map: Node = root.get_node("ZoneManager")
	var home: Dictionary = map.get("zones")["home_island"]
	p.x = 912.0
	p.y = 848.0
	var done: String = game.call("command","solo","harvest",{"x":912,"y":848})
	_expect(done.contains("收获"),"starting crop harvestable")
	var placed: String = game.call("command","solo","plant",{"x":912,"y":848})
	_expect(placed.contains("已播种"),"plant a fresh crop")
	game.call("command","solo","water",{"x":912,"y":848})
	var farm: Script = load("res://src/systems/farming/farm.gd")
	farm.call("tick",home,12.0)
	done = game.call("command","solo","harvest",{"x":912,"y":848})
	_expect(done.contains("收获"),"watered crop matures and harvests")
	var item_label: String = game.call("command","solo","bag_use",{"key":"berry_1"})
	_expect(item_label.contains("食用"),"food item consumable")
	var portal: String = str(home.portals.keys()[0])
	var p2: Vector2 = map.call("center",map.call("unkey",portal))
	p.x = p2.x
	p.y = p2.y+32
	done = game.call("command","solo","travel",{"x":p2.x,"y":p2.y})
	_expect(done.contains("微风草甸") and p.zone=="biome_meadow_1","first portal travel")
	if p.zone=="biome_meadow_1":
		var meadow: Dictionary = map.get("zones")[p.zone]
		var boss: Dictionary = {}
		for e: Dictionary in meadow.enemies.values():
			if e.kind=="boss_meadow":
				boss = e
		_expect(not boss.is_empty(),"meadow boss appears")
		if not boss.is_empty():
			var combat: RefCounted = game.get("combat")
			combat.call("hurt_enemy",meadow,boss.id,9999.0,"solo")
			_expect(game.get("unlocks").has("key_meadow"),"boss unlocks fungal forest")
			_expect(meadow.drops.values().any(func(row: Dictionary) -> bool: return row.item=="key_meadow" and row.owner=="solo"),"guaranteed boss loot uses personal owner")
	var slot: String = "user://test-playthrough.save"
	game.set("active_slot",slot)
	_expect(game.call("save")==OK,"compressed save writes")
	var stored: Dictionary = root.get_node("SaveManager").call("read_world",slot)
	_expect(stored.get("players",{}).has("solo") and stored.get("unlocks",{}).has("key_meadow"),"compressed save restores exact player/world")
	print("Playthrough failures: ",errors)
	quit(errors)

func _expect(condition: bool, label: String) -> void:
	if not condition:
		errors+=1
		printerr("FAIL ",label)
