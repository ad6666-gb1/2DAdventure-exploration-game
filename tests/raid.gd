extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":true,"raid_interval_days":3,"raid_trigger_mode":1,"raid_difficulty":0})
	game.call("begin",rules,991)
	var region: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	var clock: Node = root.get_node("TimeManager")
	clock.set("day",3)
	clock.set("elapsed",980.0)
	var raid: RefCounted = game.get("raid")
	var combat: RefCounted = game.get("combat")
	raid.call("tick",region,[],18.0,combat)
	if not region.enemies.is_empty():
		printerr("FAIL: empty home must not start a presence-gated raid")
		quit(1)
		return
	var player: Dictionary = game.call("add_player","resident","岛民")
	raid.call("tick",region,[player],16.1,combat)
	if region.enemies.size()!=4 or int(raid.get("state").wave)!=1:
		printerr("FAIL: casual raid should start the first wave at the four entrances")
		quit(1)
		return
	var turret: Dictionary = region.buildings["15,24"]
	var at: Vector2 = Vector2(float(turret.x)+41.0,float(turret.y))
	var mover: Dictionary = region.enemies.values()[0]
	mover.x = at.x
	mover.y = at.y
	region.props.erase("16,24")
	region.props.erase("17,24")
	var health_before: float = float(mover.hp)
	for step: int in range(40):
		combat.call("tick",region,[],0.016,false)
	if float(mover.hp)>=health_before:
		printerr("FAIL: placed arrow tower failed to hit a raider")
		quit(1)
		return
	region.enemies.clear()
	raid.call("tick",region,[player],0.016,combat)
	if int(raid.get("state").wave)!=2 or region.enemies.size()!=5:
		printerr("FAIL: clearing first raid wave must trigger second wave")
		quit(1)
		return
	print("PASS presence-gated raid, two waves and tower damage")
	quit()

