class_name IslandCombat
extends RefCounted

const WEAPON_TIMINGS: Dictionary = {
	"melee":Vector2(0.23,0.39), "ranged":Vector2(0.31,0.47), "magic":Vector2(0.34,0.51),
}
const UNARMED: Dictionary = {"damage":9.0,"stamina_cost":2.0,"attack_speed":0.43,"range":42.0}
const Arsenal = preload("res://src/systems/combat/creature_arsenal.gd")
const Ecology = preload("res://src/systems/combat/creature_ecology.gd")

var rng: RandomNumberGenerator
var serial: int = 0
var rules: WorldRulesConfig
var boss_slain: Callable
var damage_player: Callable

func _init(generator: RandomNumberGenerator, config: WorldRulesConfig, defeated: Callable, hurt: Callable) -> void:
	rng = generator
	rules = config
	boss_slain = defeated
	damage_player = hurt

static func technique(kind: String,phase: int=0) -> Dictionary:
	return Arsenal.technique(kind,phase)

func populate(zone: Dictionary, world_seed: int) -> void:
	var biome: Dictionary = ConfigDB.entry("biomes", zone.biome)
	if biome.is_empty():
		return
	var layout: RandomNumberGenerator = RngUtil.seeded(world_seed, str(zone.id) + ":animals", int(zone.cycle))
	var spawn: Vector2 = WorldMap.spawn_point(zone)
	var lair: Vector2 = ZoneManager.center(WorldMap.boss_tile(zone))
	var budget: int = clampi(roundi(sqrt(float(zone.width)*float(zone.height))*0.69),23,185)
	var points: Array[Vector2] = []
	for index: int in range(budget):
		var kind: String = str(biome.enemy_pool[index % biome.enemy_pool.size()])
		var habitat: String = Ecology.habitat(kind)
		var backup: Vector2 = Vector2.INF
		for attempt: int in range(16):
			var tile := Vector2i(layout.randi_range(4,int(zone.width)-5),layout.randi_range(5,int(zone.height)-6))
			var point: Vector2 = ZoneManager.center(tile)
			if point.distance_squared_to(spawn)<=230.0*230.0 or point.distance_squared_to(lair)<=122.0*122.0 or not WorldMap.walkable(zone,point):
				continue
			var crowded: bool = false
			for occupied: Vector2 in points:
				if occupied.distance_squared_to(point)<68.0*68.0:
					crowded = true
					break
			if crowded:
				continue
			backup = point
			if WorldMap.habitat(zone,tile)==habitat:
				break
		if backup.is_finite():
			create_enemy(zone,kind,backup)
			points.append(backup)
			if zone.biome=="winter" and index%13==0:
				var burrow: Vector2 = backup+Vector2(64.0,48.0)
				if WorldMap.walkable(zone,burrow):
					create_enemy(zone,"hare",burrow).wild_game = true
	create_enemy(zone,str(biome.boss_id),lair)

func create_enemy(zone: Dictionary, kind: String, position: Vector2, scale_hp: float = 1.0) -> Dictionary:
	var model: Dictionary = ConfigDB.entry("enemies",kind)
	var id: String = _serial("enemy")
	var hp: float = float(model.max_hp) * scale_hp
	var row: Dictionary = {"id":id,"kind":kind,"x":position.x,"y":position.y,"origin_x":position.x,"origin_y":position.y,
		"hp":hp,"max_hp":hp,"action":"idle","facing":1,"windup":0.0,"cooldown":0.0,"flash":0.0,
		"dx":0.0,"dy":1.0,
		"phase":0,"wandering":rng.randf_range(0.0,17.0),"slowed":0.0,"credit":{},"target_x":position.x,
		"target_y":position.y,"warning":0.0}
	Ecology.prime(row,rng.randf_range(62.0,96.0),float(zone.get("ecology_clock",0.0)))
	zone.enemies[id] = row
	return row

func attack(zone: Dictionary, player: Dictionary, target: Vector2, heavy: bool) -> String:
	if float(player.attack_left)>0.0 or not target.is_finite():
		return ""
	if float(player.action_left)>0.0 and player.action in ["tool","roll","eat"]:
		return ""
	var weapon: Dictionary = _weapon(player)
	var unarmed: bool = weapon.is_empty()
	var item_id: String = str(weapon.get("id",""))
	var item: Dictionary = ConfigDB.entry("items",item_id)
	var mode: String = "melee" if unarmed else str(item.tags[0])
	var stats: Dictionary = UNARMED if unarmed else item.stats
	var quality: float = 1.0 if unarmed else QualityTier.power(int(weapon.q))
	var cost: float = 10.0 if heavy else float(stats.stamina_cost)
	var damage: float = float(stats.damage) * quality * (1.65 if heavy else 1.0)
	damage *= IslandGear.upgrade_power(weapon) * (1.0 + IslandGear.attuned(player, "damage"))
	var speed: float = 1.0 + IslandGear.attuned(player, "speed")
	var cooldown: float = float(stats.attack_speed) * (1.42 if heavy else 1.0)
	for id: String in weapon.get("affixes",[]):
		var mods: Dictionary = ConfigDB.entry("affixes",id).stat_modifiers
		damage *= 1.0 + float(mods.get("damage",0.0))
		speed *= 1.0 + float(mods.get("speed",0.0))
		cost *= 1.0 + float(mods.get("cost",0.0))
		if rng.randf() < float(mods.get("crit",0.0)):
			damage *= 1.6
	if not Survival.spend(player,cost):
		return "体力不足"
	var critical: float = IslandGear.attuned(player, "crit")
	if critical > 0.0 and rng.randf() < critical:
		damage *= 1.6
	var p: Vector2 = IslandPlayer.point(player)
	var aim: Vector2 = p.direction_to(target)
	if aim.is_zero_approx():
		aim = Vector2(float(player.dx),float(player.dy)).normalized()
	if absf(aim.x)>0.05:
		player.facing = -1 if aim.x<0.0 else 1
	player.dx = aim.x
	player.dy = aim.y
	var timing: Vector2 = WEAPON_TIMINGS.get(mode,WEAPON_TIMINGS.melee)
	var tempo: float = Survival.attack_interval(player)
	var windup: float = (timing.y if heavy else timing.x)*tempo
	var recovery: float = (0.33 if heavy else 0.26)*minf(tempo,1.25)
	windup /= speed
	recovery /= speed
	player.attack_left = maxf(cooldown*tempo/speed,windup+recovery)
	player.action = "attack"
	player.action_left = windup+recovery
	player.combat_span = windup+recovery
	player.combat_windup = windup
	player.combat_heavy = heavy
	player.attack_mode = mode
	player.attack_item = item_id
	player.combat_aim_x = target.x
	player.combat_aim_y = target.y
	player.action_seq = int(player.get("action_seq",0))+1
	player.strike = {"mode":mode,"wait":windup,"damage":damage,"range":stats.get("range",65),
		"owner":player.id,"heavy":heavy,"unarmed":unarmed,"zone":zone.id,"x":aim.x,"y":aim.y}
	return ""

func resolve_attack(zone: Dictionary, player: Dictionary, delta: float) -> void:
	if not player.has("strike"):
		return
	var hit: Dictionary = player.strike
	if str(hit.get("zone",zone.id))!=str(zone.id) or float(player.roll_left)>0.0 or float(player.downed)>0.0 or player.sleeping:
		player.erase("strike")
		return
	hit.wait = float(hit.wait) - delta
	if float(hit.wait) > 0.0:
		return
	player.erase("strike")
	var p: Vector2 = IslandPlayer.point(player)
	var aim: Vector2 = Vector2(float(hit.get("x",player.dx)),float(hit.get("y",player.dy)))
	if hit.mode in ["ranged","magic"]:
		var shot: Vector2 = p.direction_to(Vector2(float(player.combat_aim_x),float(player.combat_aim_y)))
		if not shot.is_zero_approx():
			aim = shot
			player.dx = aim.x
			player.dy = aim.y
	mark_contact(player,str(hit.mode))
	match str(hit.mode):
		"melee":
			var struck: bool = false
			var close: float = 17.0 if bool(hit.get("unarmed",false)) else 28.0
			for id: String in zone.enemies.keys():
				var enemy: Dictionary = zone.enemies[id]
				var n: Vector2 = IslandPlayer.point(enemy)
				var distance: float = p.distance_to(n)
				if distance<float(hit.range) and (p.direction_to(n).dot(aim)>0.2 or distance<close):
					hurt_enemy(zone,id,float(hit.damage),hit.owner,p)
					struck = true
			if struck:
				player.impact = 0.12
		"ranged":
			_bolt(zone,p,aim,620,float(hit.damage),float(hit.range),hit.owner,0)
		"magic":
			_bolt(zone,p,aim,345,float(hit.damage),float(hit.range),hit.owner,58 if hit.heavy else 37)

static func mark_contact(player: Dictionary, kind: String) -> void:
	player.contact_kind = kind
	player.contact_seq = int(player.get("action_seq",0))
	player.contact_left = 0.26

static func _weapon(player: Dictionary) -> Dictionary:
	var weapon: Dictionary = Inventory.held_tool(player,"weapon")
	if weapon.is_empty() and not player.has("held_slot"):
		return {"id":"starter_sword","q":0,"affixes":[]}
	return weapon

static func aim_preview(zone: Dictionary, player: Dictionary, target: Vector2) -> Dictionary:
	var weapon: Dictionary = _weapon(player)
	if weapon.is_empty() or not target.is_finite():
		return {}
	var item: Dictionary = ConfigDB.entry("items",weapon.id)
	var mode: String = str(item.tags[0])
	if mode not in ["ranged","magic"]:
		return {}
	var origin: Vector2 = IslandPlayer.point(player)
	var direction: Vector2 = origin.direction_to(target)
	var distance: float = minf(origin.distance_to(target),float(item.stats.range))
	if distance<3.0:
		return {}
	var reach: float = _clear_span(zone,origin,direction,distance)
	var target_id: String = ""
	for enemy: Dictionary in zone.enemies.values():
		var gap: Vector2 = IslandPlayer.point(enemy)-origin
		var forward: float = gap.dot(direction)
		var radius: float = (33.0 if ConfigDB.entry("enemies",enemy.kind).is_boss else 22.0)
		if forward>0.0 and forward<=reach and absf(gap.cross(direction))<=radius:
			target_id = str(enemy.id)
			reach = forward
	var blocked: bool = target_id.is_empty() and reach<distance-1.0
	return {"origin":origin,"end":origin+direction*reach,"blocked":blocked,"target_id":target_id,"mode":mode}

static func _clear_span(zone: Dictionary, origin: Vector2, direction: Vector2, distance: float) -> float:
	var reached: float = 0.0
	for step: int in range(1,ceili(distance/8.0)+1):
		var next: float = minf(float(step)*8.0,distance)
		if not WorldMap.walkable(zone,origin+direction*next):
			return reached
		reached = next
	return reached

func _serial(prefix: String) -> String:
	serial += 1
	return "%s:%d" % [prefix,serial]

func _bolt(zone: Dictionary, p: Vector2, aim: Vector2, speed: float, damage: float, distance: float, owner: String,
		radius: float, hostile: bool = false, move: Dictionary = {}) -> void:
	if distance<=0.0:
		return
	var id: String = _serial("bolt")
	zone.projectiles[id] = {"id":id,"x":p.x,"y":p.y,"vx":aim.x * speed,"vy":aim.y * speed,
		"life":distance/speed,"damage":damage,"owner":owner,"radius":radius,"hostile":hostile,
		"width":move.get("width",0.0),"status":move.get("status",""),"push":move.get("push",0.0),"style":move.get("style","")}

func tick(zone: Dictionary, players: Array, delta: float, night: bool) -> void:
	Ecology.clock_tick(zone,delta)
	var projectiles: Array = zone.projectiles.keys()
	for id: String in zone.enemies.keys():
		if zone.enemies.has(id):
			_ai(zone,zone.enemies[id],players,delta,night)
	for id: String in projectiles:
		var bolt: Dictionary = zone.projectiles[id]
		var start: Vector2 = IslandPlayer.point(bolt)
		var velocity := Vector2(float(bolt.vx),float(bolt.vy))
		var direction: Vector2 = velocity.normalized()
		var planned: float = velocity.length()*minf(delta,float(bolt.life))
		var traveled: float = _clear_span(zone,start,direction,planned)
		var p: Vector2 = start+direction*traveled
		bolt.life = float(bolt.life)-delta
		IslandPlayer.move_to(bolt,p)
		if traveled<=0.0:
			zone.projectiles.erase(id)
			continue
		if bolt.hostile:
			for player: Dictionary in players:
				var at: Vector2 = IslandPlayer.point(player)
				if float(player.roll_left)<=0.0 and float(player.downed)<=0.0 and not player.sleeping and _in_lane(at,start,direction,traveled,float(bolt.get("width",20.0))):
					_enemy_hit(zone,player,float(bolt.damage),bolt,direction)
					if float(bolt.radius)>0.0:
						for neighbor: Dictionary in players:
							if neighbor.id!=player.id and at.distance_squared_to(IslandPlayer.point(neighbor))<=float(bolt.radius)*float(bolt.radius):
								_enemy_hit(zone,neighbor,float(bolt.damage)*0.55,bolt,at.direction_to(IslandPlayer.point(neighbor)))
					zone.projectiles.erase(id)
					break
		else:
			for enemy: Dictionary in zone.enemies.values():
				var at: Vector2 = IslandPlayer.point(enemy)
				var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(at,start,p)
				if nearest.distance_to(at) > (33.0 if ConfigDB.entry("enemies",enemy.kind).is_boss else 22.0):
					continue
				var prior: Vector2 = p-Vector2(float(bolt.vx),float(bolt.vy)).normalized()*24.0
				hurt_enemy(zone,enemy.id,float(bolt.damage),bolt.owner,prior)
				if float(bolt.radius) > 0:
					for other: Dictionary in zone.enemies.values():
						if other.id != enemy.id and p.distance_to(IslandPlayer.point(other)) < float(bolt.radius):
							hurt_enemy(zone,other.id,float(bolt.damage)*0.72,bolt.owner,p)
				zone.projectiles.erase(id)
				break
		if float(bolt.life)<=0.0 or traveled<planned-0.01:
			zone.projectiles.erase(id)
	for id: String in zone.drops.keys():
		var drop: Dictionary = zone.drops[id]
		drop.age = float(drop.age)+delta
		if float(drop.age) > 360.0 and not str(drop.item).begins_with("key_"):
			zone.drops.erase(id)
	_defenses(zone,delta)

func _closest(players: Array, p: Vector2) -> Dictionary:
	var distance: float = INF
	var match_player: Dictionary = {}
	for candidate: Dictionary in players:
		if float(candidate.downed)>0.0 or candidate.sleeping:
			continue
		var gap: float = p.distance_squared_to(IslandPlayer.point(candidate))
		if gap < distance:
			distance = gap
			match_player = candidate
	return match_player

func _ai(zone: Dictionary, enemy: Dictionary, players: Array, delta: float, night: bool) -> void:
	var model: Dictionary = ConfigDB.entry("enemies",enemy.kind)
	var p: Vector2 = IslandPlayer.point(enemy)
	var victim: Dictionary = _closest(players,p)
	var home := Vector2(float(enemy.origin_x),float(enemy.origin_y))
	var point: Vector2 = IslandPlayer.point(victim) if not victim.is_empty() else home
	var clock: float = float(zone.get("ecology_clock",0.0))
	if zone.get("voyage",false) and not model.is_boss and not model.is_raider and float(enemy.windup)<=0.0 and not enemy.has("dash"):
		var far_away: bool = victim.is_empty() or p.distance_squared_to(point)>1000.0*1000.0
		if far_away and clock<float(enemy.get("offscreen_due",0.0)):
			return
		delta = clampf(clock-float(enemy.get("activity_tick",clock-delta)),delta,0.30)
		enemy.activity_tick = clock
		enemy.offscreen_due = clock+(0.18+float(posmod(str(enemy.id).hash(),7))*0.011 if far_away else 0.0)
	enemy.cooldown = maxf(0.0,float(enemy.cooldown)-delta)
	enemy.flash = maxf(0.0,float(enemy.flash)-delta)
	enemy.slowed = maxf(0.0,float(enemy.slowed)-delta)
	if model.is_boss:
		var health: float = float(enemy.hp)/float(enemy.max_hp)
		enemy.phase = 2 if health<=0.33 else (1 if health<=0.66 else 0)
	if enemy.has("dash"):
		_advance_charge(zone,enemy,players,delta)
		return
	var structure: Dictionary = {}
	if model.is_raider and model.behavior in ["siege","looter"]:
		for building: Dictionary in zone.buildings.values():
			var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
			if (model.behavior=="siege" and (spec.is_wall or spec.is_door)) or (model.behavior=="looter" and spec.get("kind")=="shelf"):
				if structure.is_empty() or p.distance_squared_to(IslandPlayer.point(building)) < p.distance_squared_to(IslandPlayer.point(structure)):
					structure = building
		if not structure.is_empty():
			point = IslandPlayer.point(structure)
	if float(enemy.windup)>0.0:
		if not enemy.has("armed_phase"):
			enemy.windup = 0.0
			enemy.warning = 0.0
			enemy.action = "idle"
			return
		enemy.windup = maxf(0.0,float(enemy.windup)-delta)
		if float(enemy.windup)<=0.0:
			_strike(zone,enemy,model,players,structure)
			enemy.warning = 0.0
		return
	if float(enemy.get("attack_left",0.0))>0.0:
		enemy.attack_left = maxf(0.0,float(enemy.attack_left)-delta)
		if float(enemy.attack_left)>0.0:
			return
	var gap: float = p.distance_to(point)
	if enemy.get("wild_game",false) and not victim.is_empty() and gap<95.0:
		Ecology.interrupt(enemy)
		_move_enemy(zone,enemy,p-point,float(model.move_speed)*0.8,delta)
		if enemy.action=="walk":
			enemy.action = "run"
		return
	var aggro: float = float(model.aggro_range)
	var leash: float = Ecology.territory(str(enemy.kind))+155.0
	var recent: bool = float(zone.get("ecology_clock",0.0))<float(enemy.get("alert_until",0.0))
	var engaged: bool = model.is_raider or (home.distance_squared_to(point)<leash*leash and (gap<aggro or recent))
	if not enemy.get("wild_game",false) and (not victim.is_empty() or not structure.is_empty()) and engaged:
		Ecology.interrupt(enemy)
		var move: Dictionary = technique(str(enemy.kind),int(enemy.phase))
		var reach: float = _trigger_distance(move)
		if model.behavior=="skittish" and not recent and gap>reach:
			_move_enemy(zone,enemy,p-point,float(model.move_speed)*1.1,delta)
			return
		if gap<=reach and float(enemy.cooldown)<=0.0 and (not structure.is_empty() or move.pattern in ["circle","ring","cross","burst"] or _clear_span(zone,p,p.direction_to(point),maxf(0.0,gap-3.0))>=gap-5.0):
			var multiplier: float = float(model.phases[int(enemy.phase)].get("damage_mult",1.0)) if model.is_boss else 1.0
			_begin_warning(zone,enemy,move,p,point,multiplier)
			return
		if gap>reach*0.72 or not structure.is_empty():
			var speed: float = float(model.move_speed)*(0.55 if float(enemy.slowed)>0.0 else 1.0)
			_move_enemy(zone,enemy,point-p,speed,delta)
			return
		enemy.action = "idle"
		return
	Ecology.advance(zone,enemy,model,delta,night,_move_enemy,_prey_caught)

static func _trigger_distance(move: Dictionary) -> float:
	var reach: float = float(move.reach)
	match str(move.pattern):
		"paired": return reach if move.get("targeted",false) else reach+float(move.width)*0.65
		"circle": return float(move.width)
		"bolt","fan","burst","parallel": return reach*0.85
		_: return reach

func _begin_warning(zone: Dictionary,enemy: Dictionary,move: Dictionary,origin: Vector2,target: Vector2,multiplier: float) -> void:
	var direction: Vector2 = origin.direction_to(target)
	if direction.is_zero_approx():
		direction = Vector2(float(enemy.dx),float(enemy.dy)).normalized()
	var angle: float = direction.angle()
	var reach: float = float(move.reach)
	var width: float = float(move.width)
	var pattern: String = str(move.pattern)
	var center: Vector2 = target if pattern=="target" else origin
	var lanes: Array = []
	var lobes: Array = []
	var half_angle: float = deg_to_rad(width*0.5) if pattern=="cone" else 0.0
	var spread: float = float(move.get("spread",0.0))
	var count: int = int(move.get("count",1))
	match pattern:
		"dash":
			reach = _clear_span(zone,origin,direction,minf(reach,origin.distance_to(target)+width))
		"bolt","fan","burst","parallel","cross":
			if pattern=="cross":
				count = 4
			for index: int in range(count):
				var offset: float = float(index)-float(count-1)*0.5
				var at: Vector2 = origin+direction.orthogonal()*spread*offset if pattern=="parallel" else origin
				var heading: float = angle
				if pattern=="cross" or pattern=="burst":
					heading += TAU*float(index)/float(count)+deg_to_rad(float(move.get("rotation",0.0)))
				elif pattern=="fan":
					heading += deg_to_rad(spread*offset/maxf(1.0,float(count-1)))
				var clear: float = _clear_span(zone,at,Vector2.from_angle(heading),reach) if WorldMap.walkable(zone,at) else 0.0
				if clear>0.0:
					lanes.append([at.x,at.y,clear,heading])
			if pattern=="bolt":
				reach = float(lanes[0][2]) if not lanes.is_empty() else 0.0
		"paired":
			for index: int in range(int(move.get("count",2))):
				var offset: float = float(index)-float(int(move.get("count",2))-1)*0.5
				var base: Vector2 = target if move.get("targeted",false) else origin+direction*minf(origin.distance_to(target),reach)
				var at: Vector2 = base+direction.orthogonal()*spread*offset
				if WorldMap.walkable(zone,at):
					lobes.append([at.x,at.y])
	enemy.action = "warn"
	enemy.windup = float(move.windup)
	enemy.warning_duration = float(move.windup)
	enemy.warning_shape = "lane" if pattern in ["dash","bolt"] else ("circle" if pattern=="target" else pattern)
	enemy.warning = width if pattern!="cone" else 2.0
	if pattern=="ring":
		enemy.warning = reach
	enemy.warning_inner = width if pattern=="ring" else 0.0
	enemy.warning_points = lobes if pattern=="paired" else lanes
	enemy.warning_name = move.name
	enemy.warning_style = move.get("style","")
	enemy.warning_x = center.x
	enemy.warning_y = center.y
	enemy.warning_length = reach
	enemy.warning_angle = angle
	enemy.warning_half_angle = half_angle
	enemy.target_x = target.x
	enemy.target_y = target.y
	enemy.armed_phase = int(enemy.phase)
	enemy.armed_damage = multiplier
	_face_enemy(enemy,direction)

func _advance_charge(zone: Dictionary, enemy: Dictionary, players: Array, delta: float) -> void:
	var dash: Dictionary = enemy.dash
	var origin: Vector2 = IslandPlayer.point(enemy)
	var axis: Vector2 = Vector2.from_angle(float(dash.angle))
	var distance: float = minf(float(dash.left),float(dash.speed)*delta)
	var traveled: float = _clear_span(zone,origin,axis,distance)
	var end: Vector2 = origin+axis*traveled
	IslandPlayer.move_to(enemy,end)
	enemy.action = "run"
	if traveled>0.001 and not dash.has("landing"):
		for player: Dictionary in players:
			var at: Vector2 = IslandPlayer.point(player)
			if not dash.hit.has(player.id) and _in_lane(at,origin,axis,traveled,float(dash.width)):
				dash.hit[player.id] = true
				_enemy_hit(zone,player,float(dash.damage),dash,axis)
	dash.left = float(dash.left)-traveled
	if dash.left<0.1 or traveled<distance-0.1:
		if dash.has("landing") and traveled>=distance-0.1:
			var landing: Array = dash.landing
			var center := Vector2(float(landing[0]),float(landing[1]))
			for player: Dictionary in players:
				var at: Vector2 = IslandPlayer.point(player)
				if at.distance_squared_to(center)<=float(landing[2])*float(landing[2]):
					_enemy_hit(zone,player,float(dash.damage),dash,center.direction_to(at))
		enemy.erase("dash")
		enemy.action = "attack"
		enemy.cooldown = maxf(float(enemy.get("attack_duration",0.58))+0.45,float(enemy.cooldown))

func _move_enemy(zone: Dictionary, enemy: Dictionary, offset: Vector2, speed: float, delta: float) -> void:
	var p: Vector2 = IslandPlayer.point(enemy)
	var step: Vector2 = offset.limit_length(speed*delta)
	var destination: Vector2 = p+step
	if not WorldMap.walkable(zone,destination):
		destination = p+step.rotated(1.1)
	if not WorldMap.walkable(zone,destination) or destination.distance_squared_to(p)<0.0001:
		enemy.action = "idle"
		return
	IslandPlayer.move_to(enemy,destination)
	_face_enemy(enemy,p.direction_to(destination))
	enemy.action = "walk"

func _face_enemy(enemy: Dictionary, direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	enemy.dx = direction.x
	enemy.dy = direction.y
	if absf(direction.x)>0.05:
		enemy.facing = 1 if direction.x>=0.0 else -1

func _strike(zone: Dictionary,enemy: Dictionary,model: Dictionary,players: Array,structure: Dictionary) -> void:
	var move: Dictionary = technique(str(enemy.kind),int(enemy.get("armed_phase",enemy.phase)))
	var p: Vector2 = IslandPlayer.point(enemy)
	var center := Vector2(float(enemy.warning_x),float(enemy.warning_y))
	var aim: Vector2 = Vector2.from_angle(float(enemy.warning_angle))
	var damage: float = float(model.attack_damage)*float(enemy.get("armed_damage",1.0))
	var reach: float = float(enemy.warning_length)
	var width: float = float(move.width)
	var pattern: String = str(move.pattern)
	enemy.action = "attack"
	enemy.attack_duration = float(move.recovery)
	enemy.attack_left = float(move.recovery)
	enemy.cooldown = float(move.recovery)+(0.72 if model.is_boss else 0.45)
	if pattern in ["bolt","fan","burst","parallel"]:
		for lane: Array in enemy.warning_points:
			_bolt(zone,Vector2(float(lane[0]),float(lane[1])),Vector2.from_angle(float(lane[3])),
				float(move.speed),damage,float(lane[2]),str(enemy.id),float(move.get("splash",0)),true,move)
		return
	if pattern=="dash":
		enemy.dash = {"left":reach,"speed":move.speed,"angle":aim.angle(),"width":width,"damage":damage,
			"hit":{},"status":move.get("status",""),"push":move.get("push",0.0)}
		enemy.action = "run"
		return
	if move.get("warp",false) and WorldMap.walkable(zone,center):
		IslandPlayer.move_to(enemy,center)
	if move.get("lunge",false):
		var landing: Vector2 = center-aim*width*0.5
		var step: float = _clear_span(zone,p,aim,p.distance_to(landing))
		enemy.dash = {"left":step,"speed":340.0,"angle":aim.angle(),"width":0.0,"damage":damage,
			"hit":{},"status":move.get("status",""),"push":0.0,"landing":[center.x,center.y,width]}
		enemy.action = "run"
		return
	var summon: String = str(move.get("summon",""))
	if not summon.is_empty():
		var children: int = 0
		for creature: Dictionary in zone.enemies.values():
			if creature.get("summoner","")==enemy.id:
				children += 1
		var nest: Vector2 = p+aim.orthogonal()*40.0
		if children<3 and WorldMap.walkable(zone,nest):
			create_enemy(zone,summon,nest).summoner = enemy.id
	if not structure.is_empty() and move.get("structure",false) and p.distance_squared_to(IslandPlayer.point(structure))<78.0*78.0:
		_damage_structure(zone,enemy,model,structure,damage)
		return
	for player: Dictionary in players:
		var at: Vector2 = IslandPlayer.point(player)
		var offset: Vector2 = at-center
		var lands: bool = false
		match pattern:
			"paired":
				for lobe: Array in enemy.warning_points:
					if at.distance_squared_to(Vector2(float(lobe[0]),float(lobe[1])))<=width*width:
						lands = true
						break
			"cross":
				for lane: Array in enemy.warning_points:
					var begin := Vector2(float(lane[0]),float(lane[1]))
					if _in_lane(at,begin,Vector2.from_angle(float(lane[3])),float(lane[2]),width):
						lands = true
						break
			"ring":
				var distance: float = offset.length_squared()
				lands = distance>=width*width and distance<=reach*reach
			"cone":
				lands = offset.length_squared()<=reach*reach and (offset.is_zero_approx() or offset.normalized().dot(aim)>=cos(float(enemy.warning_half_angle)))
			_:
				lands = offset.length_squared()<=width*width
		if lands:
			_enemy_hit(zone,player,damage,move,center.direction_to(at))
	if move.has("backstep"):
		_move_enemy(zone,enemy,-aim,float(move.backstep)/0.12,0.12)
		enemy.action = "attack"

static func _in_lane(point: Vector2,origin: Vector2,direction: Vector2,reach: float,width: float) -> bool:
	var offset: Vector2 = point-origin
	var along: float = offset.dot(direction)
	return along>=0.0 and along<=reach and absf(direction.cross(offset))<=width

func _enemy_hit(zone: Dictionary,player: Dictionary,damage: float,move: Dictionary,away: Vector2) -> void:
	if float(player.roll_left)>0.0 or float(player.downed)>0.0 or player.sleeping:
		return
	damage_player.call(player,damage)
	var status: String = str(move.get("status",""))
	if status=="chill" and not player.buffs.has("warmth"):
		player.buffs.chill = 5.0
	elif status=="venom" and not player.buffs.has("antidote"):
		player.buffs.venom = 6.0
	var push: float = float(move.get("push",0.0))
	if push>0.0 and not away.is_zero_approx():
		var at: Vector2 = IslandPlayer.point(player)
		IslandPlayer.move_to(player,at+away*_clear_span(zone,at,away,push))

func _damage_structure(zone: Dictionary,enemy: Dictionary,model: Dictionary,structure: Dictionary,damage: float) -> void:
	if model.behavior=="looter" and not structure.goods.is_empty():
		var key: String = str(structure.goods.keys()[0])
		var row: Dictionary = structure.goods[key].duplicate(true)
		if Inventory.remove(structure.goods,key,1):
			row.n = 1
			row.key = key
			var stolen: Array = enemy.get("stolen",[])
			stolen.append(row)
			enemy.stolen = stolen
	structure.hp = float(structure.hp)-damage*[0.65,1.0,1.55][rules.raid_difficulty]
	if float(structure.hp)<=0.0:
		zone.buildings.erase(structure.id)
		Construction.reindex(zone)

func _prey_caught(zone: Dictionary,id: String) -> void:
	var prey: Dictionary = zone.enemies.get(id,{})
	if prey.is_empty():
		return
	var heading: int = AvatarGait.direction_of(Vector2(float(prey.dx),float(prey.dy)),0)
	FieldOutcome.put(zone,id,{"type":"enemy","kind":prey.kind,"x":prey.x,"y":prey.y,"heading":heading,"side":prey.facing},0.0,1.58)
	zone.enemies.erase(id)

func hurt_enemy(zone: Dictionary, id: String, damage: float, owner: String, source: Vector2=Vector2.INF) -> void:
	if not zone.enemies.has(id):
		return
	var enemy: Dictionary = zone.enemies[id]
	var model: Dictionary = ConfigDB.entry("enemies",enemy.kind)
	var shield: bool = float(enemy.windup)>0.0 and bool(technique(str(enemy.kind),int(enemy.get("armed_phase",enemy.phase))).get("guard",false))
	enemy.hp = float(enemy.hp)-damage*(0.45 if shield else 1.0)
	enemy.flash = 0.13
	if not owner.is_empty():
		enemy.credit[owner] = true
		enemy.alert_until = float(zone.get("ecology_clock",0.0))+7.0
	if float(enemy.hp)>0.0:
		return
	var origin: Vector2 = IslandPlayer.point(enemy)
	var direction: Vector2 = Vector2(float(enemy.get("dx",0.0)),float(enemy.get("dy",1.0)))
	var heading: int = AvatarGait.direction_of(direction,0)
	var away: Vector2 = source.direction_to(origin) if source.is_finite() else Vector2.ZERO
	var side: int = int(enemy.facing) if absf(away.x)<0.045 else (-1 if away.x<0.0 else 1)
	FieldOutcome.put(zone,id,{"type":"enemy","kind":enemy.kind,"x":origin.x,"y":origin.y,"heading":heading,"side":side},
		0.0,2.05 if model.is_boss else 1.58)
	for equipment: Dictionary in enemy.get("stolen",[]):
		spawn_loot(zone,str(equipment.id),int(equipment.n),int(equipment.q),origin,"",equipment)
	var owners: Array = enemy.credit.keys() if rules.loot_ownership==WorldRulesConfig.Loot.PERSONAL_INSTANCED and not enemy.credit.is_empty() else [""]
	for peer: String in owners:
		for loot: Dictionary in model.loot_table:
			if rng.randf() <= float(loot.chance):
				var point: Vector2 = origin + Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(2,22)
				var tier: int = QualityTier.gathered(1,0,float(loot.quality_bonus),rng)
				spawn_loot(zone,str(loot.item_id),rng.randi_range(int(loot.min),int(loot.max)),tier,point,peer)
	zone.enemies.erase(id)
	if model.is_boss:
		boss_slain.call(str(zone.biome),origin)

func spawn_loot(zone: Dictionary, item: String, count: int, tier: int, point: Vector2, owner: String = "", original: Dictionary = {}) -> void:
	var id: String = _serial("drop")
	zone.drops[id] = {"id":id,"x":point.x,"y":point.y,"item":item,"n":count,"q":tier,"owner":owner,"age":0.0}
	if not original.is_empty():
		zone.drops[id].original = original

func _defenses(zone: Dictionary, delta: float) -> void:
	for building: Dictionary in zone.buildings.values():
		var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
		if spec.category!="defense":
			continue
		building.cooldown = maxf(0.0,float(building.cooldown)-delta)
		if float(building.cooldown)>0.0:
			continue
		var stats: Dictionary = spec.defense_stats
		var p: Vector2 = IslandPlayer.point(building)
		var targets: Array = zone.enemies.values().filter(func(enemy: Dictionary) -> bool:
			return not enemy.get("wild_game",false) and p.distance_to(IslandPlayer.point(enemy))<float(stats.range))
		if targets.is_empty():
			continue
		var mode: String = stats.target_mode
		targets.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
			if mode=="strongest":
				return float(a.hp)>float(b.hp)
			var first: float = p.distance_squared_to(IslandPlayer.point(a))
			var second: float = p.distance_squared_to(IslandPlayer.point(b))
			return first>second if mode=="farthest" else first<second)
		var selected: Dictionary = targets[0]
		building.cooldown = stats.cooldown
		if mode=="slow":
			selected.slowed = 2.0
		if mode in ["slow","trap"]:
			hurt_enemy(zone,selected.id,float(stats.damage),building.owner,p)
		else:
			var aim: Vector2 = p.direction_to(IslandPlayer.point(selected))
			_bolt(zone,p+aim*17.0,aim,450,float(stats.damage),float(stats.range)+30,building.owner,45.0 if mode=="splash" else 0.0)
