extends SceneTree

const PLAYER_ID: String = "combat-render"
var destination: String
var game: Node
var world: Node2D
var player: Dictionary
var home: Dictionary

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	destination = args[0] if not args.is_empty() else "user://combat-visual"
	DirAccess.make_dir_recursive_absolute(destination)
	root.size = Vector2i(1060,690)
	game = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,49831,{},true)
	player = game.call("add_player",PLAYER_ID,"灰帆旅人")
	home = root.get_node("ZoneManager").zones.home_island
	home.enemies.clear()
	world = load("res://src/ui/world_view.gd").new()
	root.add_child(world)
	world.set("local_id",PLAYER_ID)
	world.get("camera").zoom = Vector2(1.88,1.88)
	var origin: Vector2 = Vector2(player.x,player.y)
	var target: Vector2 = origin+Vector2(143,12)
	var aim: Dictionary = {"x":target.x,"y":target.y}
	var db: Node = root.get_node("ConfigDB")
	var combat: RefCounted = game.get("combat")
	var loot: Script = load("res://src/core/inventory.gd")
	game.call("command",PLAYER_ID,"attack",aim.merged({"heavy":true}))
	_step(20)
	if player.action!="attack" or not player.has("strike"):
		_fail("heavy sword did not hold a readable anticipation")
		return
	if not await _capture("01-sword-windup.png"):
		return
	_step(51)
	loot.call("give",player.bag,"bronze_bow",1,1)
	game.call("command",PLAYER_ID,"bag_use",{"key":"bronze_bow_1"})
	var foe: Dictionary = combat.call("create_enemy",home,"boar",target)
	var reticle: Dictionary = combat.call("aim_preview",home,player,target)
	if reticle.get("target_id","")!=foe.id:
		_fail("bow did not mark the target it would actually hit")
		return
	world.set("combat_aim",target)
	game.call("command",PLAYER_ID,"attack",aim)
	_step(11)
	if not player.has("strike") or not home.projectiles.is_empty():
		_fail("the bow released before showing its armed pose")
		return
	if not await _capture("02-bow-range-and-draw.png"):
		return
	_step(58)
	home.enemies.clear()
	home.projectiles.clear()
	world.set("combat_aim",Vector2.INF)
	var attacks: Array[Array] = [
		["boar","lane",origin+Vector2(104,11),"03-boar-charge.png"],
		["wolf","cone",origin+Vector2(-43,21),"04-wolf-cone.png"],
		["spore","lane",origin+Vector2(-114,-18),"05-spore-shot.png"],
		["slime","circle",origin+Vector2(21,-23),"06-slime-area.png"],
	]
	for attack: Array in attacks:
		home.enemies.clear()
		var row: Dictionary = combat.call("create_enemy",home,attack[0],attack[2])
		_step(7)
		if row.get("warning_shape","")!=attack[1] or not float(row.get("windup",0.0))>0.0:
			_fail("wrong pattern or no anticipation for "+str(db.call("entry","enemies",attack[0]).name))
			return
		var ready: bool = false
		var cache: Variant = root.get_node("AssetLoader").get("animation_atlases")
		for frame: int in range(150):
			if cache.request(EncounterMotion.texture_path(str(attack[0]),"warn"),7)!=null:
				ready = true
				break
			await process_frame
		if not ready:
			_fail("missing painted anticipation for "+str(attack[0]))
			return
		world.call("update_view",game.call("viewport_state",PLAYER_ID),0.016)
		if not await _capture(attack[3]):
			return
	home.enemies.clear()
	var mover: Vector2 = Vector2(player.x,player.y)
	player.attack_left = 0.0
	player.move = [1.0,0.0]
	player.sprint = true
	_step(12)
	var chase_target: Vector2 = mover+Vector2(220.0,0.0)
	world.set("combat_aim",chase_target)
	game.call("command",PLAYER_ID,"attack",{"x":chase_target.x,"y":chase_target.y})
	var avatar: Node = world.get("avatars").get(PLAYER_ID)
	for frame: int in range(14):
		_step(1)
		await process_frame
		if avatar!=null and avatar.get("combat_steps") and frame>5:
			break
	if avatar==null or not avatar.get("combat_steps") or player.x<mover.x+15.0:
		_fail("moving weapon stance did not retain painted locomotion cels")
		return
	if not await _capture("07-running-bow-draw.png"):
		return
	print("PASS captured held sword and bow, valid ranged aim, charge lane, attack cone, impact area and painted running weapon gait")
	quit()

func _step(count: int) -> void:
	for index: int in range(count):
		game.call("tick",1.0/60.0)
		world.call("update_view",game.call("viewport_state",PLAYER_ID),1.0/60.0)

func _capture(filename: String) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image.save_png(destination.path_join(filename))!=OK:
		_fail("could not save "+filename)
		return false
	return true

func _fail(reason: String) -> void:
	printerr("FAIL combat visuals: ",reason)
	quit(1)
