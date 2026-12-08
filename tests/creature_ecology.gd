extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	game.call("begin",rules,191)
	var combat: RefCounted = game.get("combat")
	var player: Dictionary = game.call("add_player","tester","巡岛客")
	var player_logic: Script = load("res://src/entities/player.gd")
	var catalogue: Node = root.get_node("ConfigDB")
	var techniques: Dictionary = {}
	if combat.has_method("technique"):
		for row: Dictionary in catalogue.call("rows","enemies"):
			for stage: int in range(3 if row.is_boss else 1):
				var move: Dictionary = combat.call("technique",str(row.id),stage)
				var id: String = str(move.get("id",""))
				_expect(not id.is_empty() and not techniques.has(id),"unique attack for %s phase %s" % [row.id,stage])
				_expect(float(move.get("windup",0))>=0.31 and float(move.get("recovery",0))>=0.34,
					"readable anticipation and recovery %s" % id)
				techniques[id] = true
	_expect(techniques.size()==52,"all 40 creatures and 12 extra boss phases have standalone attacks")
	var arena: Dictionary = {"id":"home_island","biome":"home_island","width":42,"height":42,
		"terrain":{},"buildings":{},"props":{"18,17":{"kind":"bush","id":"berry","hp":1}},
		"occupancy":{},"enemies":{},"projectiles":{},"drops":{},"voyage":true}
	var animal: Dictionary = combat.call("create_enemy",arena,"hare",Vector2(560,560))
	animal.wild_game = true
	animal.satiety = 95.0
	_step(combat,arena,150,false)
	_expect(float(animal.get("satiety",0))<95.0 and not animal.has("feeding"),"full prey follows routine without eating")
	animal.satiety = 12.0
	_step(combat,arena,400,false)
	_expect(float(animal.get("satiety",0))>24.0 and not animal.has("feeding"),"hungry prey seeks nearby food and then stops eating")
	_expect(not arena.get("food_regrowth",{}).is_empty(),"feeding consumes renewable local food availability")
	var prior: Vector2 = Vector2(player.x,player.y)
	player.move = [1.0,0.0]
	player.sprint = true
	combat.call("attack",arena,player,prior+Vector2(0,-124),false)
	var safe: Callable = func(_zone: String,_at: Vector2) -> bool: return true
	player_logic.call("pace",player,0.10,0.0,safe)
	_expect(float(player.x)>prior.x+4.0 and player.action=="attack","moving attack keeps windup while advancing")
	_expect(float(player.dy)<-0.95 and float(player.dx)<0.1,"player strike heading follows aim during movement")
	_test_geometry(combat,arena,player)
	print("Creature ecology and movement combat failures: ",failures)
	quit(failures)

func _test_geometry(combat: RefCounted,arena: Dictionary,player: Dictionary) -> void:
	arena.enemies.clear()
	var center := Vector2(700.0,700.0)
	var boss: Dictionary = combat.call("create_enemy",arena,"boss_meadow",center)
	boss.hp = float(boss.max_hp)*0.55
	player.x = center.x+18.0
	player.y = center.y
	var original: float = float(player.hp)
	combat.call("tick",arena,[player],0.016,false)
	_expect(boss.get("warning_shape","")=="ring" and float(boss.get("warning_inner",0))>18.0,
		"the boss explicitly shows the safe inside of its second-stage shockwave")
	combat.call("tick",arena,[player],1.0,false)
	_expect(float(player.hp)==original,"the center of the marked annulus stays safe")
	boss.attack_left = 0.0
	boss.cooldown = 0.0
	player.x = center.x+81.0
	combat.call("tick",arena,[player],0.016,false)
	combat.call("tick",arena,[player],1.0,false)
	_expect(float(player.hp)<original,"standing in the marked annulus takes the shockwave")
	arena.enemies.clear()
	var hunter: Dictionary = combat.call("create_enemy",arena,"wolf",center)
	hunter.satiety = 12.0
	var prey: Dictionary = combat.call("create_enemy",arena,"hare",center+Vector2(10.0,0.0))
	_step(combat,arena,135,true)
	_expect(not arena.enemies.has(prey.id) and float(hunter.satiety)>55.0,"the hungry wolf catches nearby prey and stops once fed")

func _step(combat: RefCounted,arena: Dictionary,frames: int,night: bool) -> void:
	for frame: int in range(frames):
		combat.call("tick",arena,[],0.033,night)

func _expect(condition: bool,reason: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",reason)
