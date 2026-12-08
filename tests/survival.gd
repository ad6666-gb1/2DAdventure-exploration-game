extends SceneTree
var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var clock: Node = root.get_node("TimeManager")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.set("day_duration_sec", 300)
	clock.call("reset", rules)
	_expect(is_equal_approx(clock.call("advance", 12.5, []), 1.0), "300 second days must advance one game hour in 12.5 seconds")
	var system: Script = load("res://src/systems/survival/survival.gd") as Script if ResourceLoader.exists("res://src/systems/survival/survival.gd") else null
	if system == null:
		_expect(false, "survival module required")
	else:
		var player: Dictionary = {"hp": 2.0, "max_hp": 100.0, "hunger": 0.0, "stamina": 45.0, "stamina_cap": 100.0, "regen_delay": 0.0, "buffs": {}}
		system.call("tick", player, 1.0, 1.0, false)
		_expect(player.hp == 1.0 and player.stamina == 45.0, "starvation is nonlethal and blocks regeneration")
		player.hunger = 100.0
		system.call("tick", player, 1.0, 1.0, true)
		_expect(is_equal_approx(player.hunger, 95.2), "exertion consumes 4.8 hunger per game hour")
		if system.has_method("hunger_band"):
			for sample: Array in [[20.01,"fed",1.0,5.0],[20.0,"hungry",1.22,2.75],[0.01,"hungry",1.22,2.75],[0.0,"starving",1.55,0.0]]:
				player.hunger = sample[0]
				player.stamina = 45.0
				system.call("tick",player,1.0,0.0,false)
				_expect(system.call("hunger_band",player)==sample[1] and is_equal_approx(system.call("attack_interval",player),sample[2]) and is_equal_approx(float(player.stamina),45.0+sample[3]),"hunger thresholds at 20 and zero change both attack interval and recovery")
		else:
			_expect(false,"survival needs explicit hunger bands and attack interval modifiers")
	clock.call("advance", 240.0, [])
	_expect(clock.get("countdown") == 10.0, "02:00 begins ten-second countdown")
	clock.call("advance", 10.0, [])
	_expect(clock.get("day") == 2 and clock.call("clock") == "06:00", "forced sleep begins new morning")
	_test_frontier_food(rules)
	print("Survival failures: ", failures)
	quit(failures)

func _test_frontier_food(rules: Resource) -> void:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	game.call("begin",rules,49831,{},true)
	game.set("active_slot","user://wild-food-test.save")
	var maps: Node = root.get_node("ZoneManager")
	var home: Dictionary = maps.zones.home_island
	var spawn: Vector2i = Vector2i(int(home.spawn[0]),int(home.spawn[1]))
	var food: Array = home.get("berry_sites",[])
	var game_count: int = 0
	var hunted: Dictionary = {}
	for animal: Dictionary in home.enemies.values():
		if animal.get("wild_game",false) and animal.kind=="hare":
			game_count += 1
			hunted = animal
	_expect(food.size()>=6 and game_count>=2,"new starter island has regular forage and visible huntable game (%d patches, %d animals)" % [food.size(),game_count])
	for site: String in food:
		var cell: Vector2i = maps.call("unkey",site)
		_expect(cell.distance_to(spawn)<9.0 and home.props.get(site,{}).get("id","")=="berry","marked food patches are ripe and reachably close to camp")
	var player: Dictionary = game.call("add_player","survival","营地旅人")
	if not food.is_empty():
		var cell: Vector2i = maps.call("unkey",str(food[0]))
		var bush: Vector2 = maps.call("center",cell)
		var ground: Vector2 = maps.call("center",cell+Vector2i(signi(spawn.x-cell.x),0))
		player.x = ground.x
		player.y = ground.y
		player.stamina = 0.0
		player.hunger = 0.0
		game.call("command",player.id,"gather",{"x":bush.x,"y":bush.y})
		for tick: int in range(60):
			game.call("tick",1.0/60.0)
		var food_stack: String = ""
		for key: String in player.bag:
			if player.bag[key].id=="berry":
				food_stack = key
				break
		_expect(not food_stack.is_empty() and not home.props.has(str(food[0])),"a starving player with no stamina can pick a planned food patch")
		if not food_stack.is_empty():
			game.call("command",player.id,"bag_use",{"key":food_stack})
			_expect(float(player.hunger)>0.0,"eating gathered berries ends starvation")
		game.call("_new_day",2,false)
		_expect(home.props.has(str(food[0])),"picked starter bushes return at dawn")
	if not hunted.is_empty():
		game.get("combat").call("hurt_enemy",home,hunted.id,float(hunted.hp)+1.0,player.id)
		var meat: bool = home.drops.values().any(func(loot: Dictionary) -> bool:
			return loot.item=="game_meat" and loot.n>0)
		_expect(meat,"a successfully hunted hare drops fresh game")
	var item: Dictionary = root.get_node("ConfigDB").call("entry","items","game_meat")
	_expect(item.get("category","")=="consumable" and float(item.get("stats",{}).get("hunger_restore",0))>=12.0,"wild game loot is edible without requiring a cooking station")
	game.queue_free()

func _expect(condition: bool, reason: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", reason)
