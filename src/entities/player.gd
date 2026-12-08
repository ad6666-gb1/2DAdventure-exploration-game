class_name IslandPlayer
extends RefCounted

const EAT_SPAN: float = 0.86

static func create(uuid: String, name: String, spawn: Vector2) -> Dictionary:
	return {
		"id": uuid, "name": name, "zone": ZoneManager.HOME, "x": spawn.x, "y": spawn.y,
		"hp": 100.0, "max_hp": 100.0, "stamina": 100.0, "stamina_cap": 100.0, "hunger": 100.0,
		"gold": 90, "reputation": 0.0, "bag": {}, "equipment": {}, "buffs": {},
		"move": [0.0, 0.0], "facing": 1, "dx": 1.0, "dy": 0.0, "action": "idle", "action_left": 0.0,
		"regen_delay": 0.0, "downed": 0.0, "sleeping": false, "sprint": false,
		"roll_left": 0.0, "attack_left": 0.0, "seed": "wheat",
	}

static func point(player: Dictionary) -> Vector2:
	return Vector2(float(player.x), float(player.y))

static func move_to(player: Dictionary, position: Vector2) -> void:
	player.x = position.x
	player.y = position.y

static func start_eating(player: Dictionary, item_id: String) -> void:
	player.action = "eat"
	player.action_left = EAT_SPAN
	player.action_span = EAT_SPAN
	player.action_seq = int(player.get("action_seq",0))+1
	player.actor_item = item_id

static func pace(player: Dictionary, delta: float, hours: float, walkable: Callable) -> void:
	player.action_left = maxf(0.0, float(player.action_left) - delta)
	player.attack_left = maxf(0.0, float(player.attack_left) - delta)
	player.roll_left = maxf(0.0, float(player.roll_left) - delta)
	if player.sleeping or float(player.downed) > 0.0:
		player.action = "sleep" if player.sleeping else "downed"
		return
	var direction: Vector2 = Vector2(float(player.move[0]), float(player.move[1])).limit_length(1.0)
	var rolling: bool = float(player.roll_left) > 0.0
	var attacking: bool = player.action=="attack" and float(player.action_left)>0.0
	var working: bool = player.action in ["tool","eat"] and float(player.action_left)>0.0
	if rolling:
		direction = Vector2(float(player.dx), float(player.dy))
	elif working:
		direction = Vector2.ZERO
	var sprinting: bool = not direction.is_zero_approx() and player.sprint and float(player.stamina) > 2.0
	var speed: float = 164.0 if sprinting else 110.0
	if not direction.is_zero_approx():
		speed *= 1.0 + IslandGear.attuned(player, "move")
	if attacking:
		var elapsed: float = float(player.get("combat_span",0.49))-float(player.action_left)
		var contact: float = float(player.get("combat_windup",0.23))
		var mode: String = str(player.get("attack_mode","melee"))
		var loaded_speed: float = 0.83 if mode=="melee" else 0.72
		var load: float = smoothstep(0.0,0.09,elapsed)*(1.0-smoothstep(contact,contact+0.22,elapsed))
		speed *= lerpf(1.0,loaded_speed,load)
	if rolling:
		speed = 252.0
	if player.buffs.has("speed"):
		speed *= 1.18
	if player.buffs.has("chill"):
		speed *= 0.71
	if float(player.hunger) <= 0.0:
		speed *= 0.73
	if sprinting and not rolling:
		player.stamina = maxf(0.0, float(player.stamina) - 6.0 * delta)
		player.regen_delay = 0.45
	Survival.tick(player, delta, hours, sprinting or float(player.attack_left) > 0.0)
	var previous: Vector2 = point(player)
	var change: Vector2 = direction * speed * delta
	var after_x: Vector2 = previous + Vector2(change.x, 0)
	if walkable.call(str(player.zone), after_x):
		previous = after_x
	var after_y: Vector2 = previous + Vector2(0, change.y)
	if walkable.call(str(player.zone), after_y):
		previous = after_y
	move_to(player, previous)
	var look: Vector2 = direction if not attacking else Vector2.ZERO
	if attacking and player.get("attack_mode","") in ["ranged","magic"] and player.has("strike"):
		look = previous.direction_to(Vector2(float(player.combat_aim_x),float(player.combat_aim_y)))
	if not look.is_zero_approx():
		player.dx = look.x
		player.dy = look.y
		if absf(look.x)>0.05:
			player.facing = 1 if look.x>0.0 else -1
	if rolling:
		player.action = "roll"
	elif float(player.action_left) == 0.0:
		player.action = "idle" if direction.is_zero_approx() else ("run" if sprinting else "walk")
