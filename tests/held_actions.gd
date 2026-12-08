extends SceneTree

const TRAVELER: String = "held-qa"

var failures: int = 0
var game: Node
var player: Dictionary

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	game = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.apply({"enable_raid":false})
	game.begin(rules,294111)
	game.set("expansion_mode",true)
	player = game.add_player(TRAVELER,"行囊验收")
	player.held_slot = -1
	var home: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	var avatar: Node2D = load("res://src/ui/avatar_sprite.gd").new()
	root.add_child(avatar)
	_verify_food(avatar)
	_verify_gather(home,avatar)
	_verify_combat(home,avatar)
	if failures==0:
		print("PASS five carried item slots, deliberate eating, directional gathering and held combat")
	quit(1 if failures else 0)

func _verify_food(avatar: Node2D) -> void:
	var inventory: Script = load("res://src/core/inventory.gd")
	inventory.call("give",player.bag,"berry",1,2)
	var food: String = QualityTier.stack_key("berry",2)
	for index: int in range(5):
		game.command(TRAVELER,"quick_assign",{"slot":index,"key":food})
		player.hunger = 30.0
		game.command(TRAVELER,"quick_select",{"slot":index})
		var standing: Dictionary = _actor()
		avatar.present(standing,0.016)
		_expect(avatar.held_id=="berry" and avatar.get("tool_move").get("kind","")=="carry" and float(player.hunger)==30.0 and player.bag.has(food),
			"slot %d shows the berry in hand without eating it" % (index+1))
		game.command(TRAVELER,"quick_use",{"slot":index})
		var eating: Dictionary = _actor()
		avatar.present(eating,0.016)
		_expect(player.bag.has(food) and is_equal_approx(float(player.hunger),30.0) and eating.get("actor_item","")=="berry",
			"slot %d keeps the food in hand before the bite" % (index+1))
		game.tick(.60)
		eating = _actor()
		avatar.present(eating,0.1)
		_expect(not player.bag.has(food) and float(player.hunger)>30.0 and eating.get("actor_item","")=="berry",
			"slot %d consumes exactly one berry at the bite" % (index+1))
		_expect(avatar.pose=="eat" and avatar.held_id=="berry" and avatar.tool_move.get("kind","")=="eat" and float(eating.get("action_span",0.0))>0.0,
			"the eating rig uses the consumed item even after its stack disappears")
		game.tick(1.2)
		avatar.present(_actor(),0.1)
		_expect(avatar.held_id.is_empty() and avatar.pose=="idle","the empty hand returns once the player finishes eating")
		inventory.call("give",player.bag,"berry",1,2)

func _verify_gather(home: Dictionary,avatar: Node2D) -> void:
	var tile := Vector2(784,784)
	var command: Dictionary = {"x":tile.x,"y":tile.y}
	var key: String = "24,24"
	home.terrain[key] = "grass"
	home.props[key] = {"kind":"tree","id":"wood","hp":20}
	player.x = tile.x
	player.y = tile.y+32.0
	game.command(TRAVELER,"quick_assign",{"slot":1,"key":str(player.equipment.axe)})
	game.command(TRAVELER,"quick_assign",{"slot":2,"key":str(player.equipment.pick)})
	game.command(TRAVELER,"quick_select",{"slot":2})
	var energy: float = float(player.stamina)
	game.command(TRAVELER,"gather",command)
	_expect(not player.has("gather_job") and float(player.stamina)==energy,"the pick cannot cut a tree even when the player owns an axe")
	game.command(TRAVELER,"quick_select",{"slot":1})
	game.command(TRAVELER,"gather",command)
	avatar.present(_actor(),0.016)
	_expect(avatar.heading==1 and avatar.held_id=="starter_axe" and avatar.tool_move.get("kind","")=="axe","gathering north shows the correct axe and back view")
	game.tick(1.2)
	_expect(int(home.props[key].hp)<20,"the held axe applies its strike at contact")
	home.props[key] = {"kind":"rock","id":"stone","hp":20}
	player.y = tile.y-32.0
	game.command(TRAVELER,"quick_select",{"slot":2})
	game.command(TRAVELER,"gather",command)
	avatar.present(_actor(),0.016)
	_expect(avatar.heading==0 and avatar.held_id=="starter_pick" and avatar.tool_move.get("kind","")=="pick","gathering south shows the correct pick and front view")
	game.tick(1.2)
	home.props[key] = {"kind":"bush","id":"berry","hp":1}
	game.command(TRAVELER,"quick_select",{"slot":-1})
	game.command(TRAVELER,"gather",command)
	avatar.present(_actor(),0.016)
	_expect(avatar.held_id.is_empty() and avatar.tool_move.get("kind","")=="hand","empty hands can forage")
	game.tick(1.2)
	_expect(not home.props.has(key),"empty hands can finish collecting a berry bush")

func _verify_combat(home: Dictionary,avatar: Node2D) -> void:
	var target: Vector2 = Vector2(player.x,player.y-30)
	var command: Dictionary = {"x":target.x,"y":target.y}
	var enemy: Dictionary = game.combat.create_enemy(home,"slime",target)
	var enemy_hp: float = float(enemy.hp)
	game.command(TRAVELER,"quick_select",{"slot":1})
	game.command(TRAVELER,"attack",command)
	avatar.present(_actor(),0.016)
	_expect(player.has("strike") and avatar.heading==1 and avatar.held_id.is_empty() and avatar.tool_move.get("kind","")=="unarmed",
		"holding a utility tool punches north without using the stowed sword")
	game.combat.resolve_attack(home,player,1.0)
	_expect(float(enemy.hp)<enemy_hp and float(enemy.hp)>0.0,"an unarmed strike damages without borrowing sword damage")
	game.tick(1.2)
	load("res://src/core/inventory.gd").call("give",player.bag,"bronze_bow",1)
	game.command(TRAVELER,"quick_assign",{"slot":4,"key":"bronze_bow_1"})
	game.command(TRAVELER,"quick_select",{"slot":4})
	target = Vector2(player.x,player.y+120)
	command = {"x":target.x,"y":target.y}
	_expect(game.combat.aim_preview(home,player,target).get("mode","")=="ranged","aim uses the bow in hand even with a sword equipped")
	game.command(TRAVELER,"attack",command)
	game.command(TRAVELER,"quick_select",{"slot":1})
	avatar.present(_actor(),0.016)
	_expect(player.get("attack_mode","")=="ranged" and avatar.heading==0 and avatar.held_id=="bronze_bow",
		"the bow stays in the south-facing shot while the player switches their next held item")

func _actor() -> Dictionary:
	return game.viewport_state(TRAVELER).actors[TRAVELER]

func _expect(passed: bool,message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL held actions: ",message)
