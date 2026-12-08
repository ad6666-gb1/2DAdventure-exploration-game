class_name RoamingMerchant
extends RefCounted

const Gear = preload("res://src/systems/quality/gear.gd")
const ID: String = "roaming_merchant"
const ARRIVAL_CHANCE: float = 0.12
const TRADE_RADIUS: float = 88.0
const NOTICE_RADIUS: float = 420.0
const WALK_SPEED: float = 51.0
const BASICS: Array[Array] = [
	["berry", "seed_wheat", "fiber", "stone"],
	["roast_game", "seed_carrot", "wood", "hide"],
	["copper", "coal", "bar_bronze", "roast_game"],
	["tin", "bar_mycelium", "spore_antidote", "seed_nightcap"],
	["iron", "bar_tidal", "kelp", "broth"],
	["obsidian", "bar_ember", "emberroot", "tonic"],
	["silver", "bar_glacier", "frostbell", "tea_brew"],
	["starstone", "bar_astral", "starvine", "astral_pie"],
]

static func tick(state: Dictionary, world_seed: int, day: int, delta: float, zones: Dictionary, active_players: Array, rank: int) -> void:
	if int(state.get("day", -1)) != day:
		state.clear()
		var random: RandomNumberGenerator = RngUtil.seeded(world_seed, ID, day)
		if random.randf() >= ARRIVAL_CHANCE:
			state.merge({"day":day, "active":false})
			return
		var candidates: Array = active_players.filter(func(player: Dictionary) -> bool:
			return zones.has(player.get("zone", "")) and _awake(player))
		if candidates.is_empty():
			return
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
		var offset: int = random.randi_range(0, candidates.size() - 1)
		for index: int in range(candidates.size()):
			var visitor: Dictionary = candidates[(index + offset) % candidates.size()]
			var visit_zone: Dictionary = zones[visitor.zone]
			var arrival: Vector2 = _arrival(visit_zone, IslandPlayer.point(visitor), random)
			if not arrival.is_finite():
				continue
			state.merge({"day":day, "active":true, "id":ID, "kind":"merchant", "name":"行脚商人", "zone":visit_zone.id,
				"x":arrival.x, "y":arrival.y, "home_x":arrival.x, "home_y":arrival.y, "dx":0.0, "dy":1.0,
				"facing":1, "action":"idle", "offers":_wares(rank, random), "movement":0.0, "path":[]})
			break
		if state.is_empty():
			state.merge({"day":day, "active":false})
	if not state.get("active", false) or delta <= 0.0:
		return
	var zone: Dictionary = zones.get(state.zone, {})
	if zone.is_empty():
		state.active = false
		return
	_move(state, zone, active_players, delta)

static func nearby(state: Dictionary, player: Dictionary) -> bool:
	return bool(state.get("active", false)) and state.zone == player.get("zone") and _awake(player) and IslandPlayer.point(state).distance_squared_to(IslandPlayer.point(player)) <= TRADE_RADIUS * TRADE_RADIUS

static func buy(state: Dictionary, player: Dictionary, wallet: Dictionary, offer_id: String, rng: RandomNumberGenerator) -> String:
	if not nearby(state, player):
		return "请靠近行脚商人"
	for offer: Dictionary in state.offers:
		if offer.id != offer_id:
			continue
		if int(offer.n) <= 0:
			return "今日已售完"
		var price: int = int(offer.price)
		if int(wallet.get("gold", 0)) < price:
			return "金币不足"
		var item: Dictionary = ConfigDB.entry("items", str(offer.id))
		if not str(item.get("blueprint_for", "")).is_empty() and Inventory.count(player.bag, str(item.id)) > 0:
			return "背包里已有这份图纸"
		if Inventory.give(player.bag, str(offer.id), 1, int(offer.q), rng) != 1:
			return "背包已满"
		wallet.gold = int(wallet.gold) - price
		offer.n = int(offer.n) - 1
		return "已购入 · %s · %d 金币" % [item.name, price]
	return "行脚商人没有这件货物"

static func sale_quote(player: Dictionary, key: String) -> int:
	var stack: Dictionary = player.bag.get(key, {})
	if stack.is_empty() or key in player.get("equipment", {}).values() or key == Inventory.held_key(player):
		return 0
	var item: Dictionary = ConfigDB.entry("items", str(stack.id))
	if item.is_empty() or int(item.base_price) <= 0 or not str(item.get("blueprint_for", "")).is_empty():
		return 0
	if "bound" in item.tags or "key" in item.tags or "starter" in item.tags or str(item.id).begins_with("starter_"):
		return 0
	var quality: int = clampi(int(stack.q), 0, QualityTier.PRICE.size() - 1)
	return maxi(1, roundi(float(item.base_price) * QualityTier.PRICE[quality] * 0.48))

static func sell(state: Dictionary, player: Dictionary, wallet: Dictionary, key: String, count: int) -> String:
	if not nearby(state, player):
		return "请靠近行脚商人"
	var price: int = sale_quote(player, key)
	if price <= 0:
		return "行脚商人不收这件物品"
	if count <= 0 or count > 99:
		return "出售数量须为 1 至 99"
	var name: String = str(ConfigDB.entry("items", str(player.bag[key].id)).name)
	if not Inventory.remove(player.bag, key, count):
		return "行囊没有这么多物品"
	var revenue: int = price * count
	wallet.gold = int(wallet.get("gold", 0)) + revenue
	return "已出售 · %s ×%d · %d 金币" % [name, count, revenue]

static func _awake(player: Dictionary) -> bool:
	return not player.get("sleeping", false) and not player.has("voyage_trip") and float(player.get("downed", 0.0)) <= 0.0

static func _wares(rank: int, random: RandomNumberGenerator) -> Array:
	var offers: Array = []
	var goods: Array = BASICS[clampi(rank, 0, BASICS.size() - 1)].duplicate()
	for _index: int in range(3):
		_stock(offers, str(goods.pop_at(random.randi_range(0, goods.size() - 1))), random.randi_range(3, 8), 1)
	_stock(offers, "plan_wayfarer_lantern", 1, 1)
	if rank >= 2:
		_stock(offers, "plan_wayfarer_sabre", 1, 1)
		_stock(offers, "plan_wayfarer_pick", 1, 1)
		_stock(offers, Gear.REFORGE_CORE, random.randi_range(1, 3), 1)
	return offers

static func _stock(offers: Array, id: String, count: int, quality: int) -> void:
	var item: Dictionary = ConfigDB.entry("items", id)
	if item.is_empty():
		return
	var price: int = maxi(1, roundi(float(item.base_price) * QualityTier.PRICE[quality] * 1.3))
	offers.append({"id":id, "item":id, "n":count, "q":quality, "price":price})

static func _arrival(zone: Dictionary, traveler: Vector2, random: RandomNumberGenerator) -> Vector2:
	var start: int = random.randi_range(0, 7)
	for distance: float in [154.0, 126.0, 188.0, 100.0]:
		for index: int in range(8):
			var step: Vector2 = Vector2.from_angle(float(start + index) * TAU / 8.0) * distance
			var site: Vector2 = ZoneManager.center(ZoneManager.tile_at(traveler + step))
			if site.distance_squared_to(traveler) > TRADE_RADIUS * TRADE_RADIUS and WorldMap.walkable(zone, site):
				var route: Array = _path(zone, site, traveler)
				if not route.is_empty():
					var last: Array = route.back()
					if Vector2(float(last[0]), float(last[1])).distance_to(traveler) < 60.0:
						return site
	return Vector2.INF

static func _move(state: Dictionary, zone: Dictionary, players: Array, delta: float) -> void:
	var here: Vector2 = IslandPlayer.point(state)
	var closest: Dictionary = {}
	var distance: float = NOTICE_RADIUS
	for player: Dictionary in players:
		if player.zone != zone.id or not _awake(player):
			continue
		var range_to_player: float = here.distance_to(IslandPlayer.point(player))
		if range_to_player < distance or (range_to_player == distance and not closest.is_empty() and str(player.id) < str(closest.id)):
			closest = player
			distance = range_to_player
	if distance < 62.0:
		state.action = "idle"
		_look(state, here.direction_to(IslandPlayer.point(closest)))
		state.path = []
		state.movement = 0.0
		return
	state.movement = maxf(0.0, float(state.movement) - delta)
	if float(state.movement) <= 0.0:
		var goal := Vector2(float(state.home_x), float(state.home_y))
		if not closest.is_empty():
			goal = IslandPlayer.point(closest)
		else:
			state.wander = float(state.get("wander", 0.0)) + 0.55
			goal += Vector2.from_angle(float(state.wander)) * 67.0
		state.path = _path(zone, here, goal)
		state.movement = 0.78 if not closest.is_empty() else 1.45
	state.action = "idle"
	if state.path.is_empty():
		return
	var step: Array = state.path[0]
	var next := Vector2(float(step[0]), float(step[1]))
	var moved: Vector2 = here.move_toward(next, WALK_SPEED * delta)
	if not _clear_line(zone, here, moved):
		state.movement = 0.0
		return
	if moved.distance_squared_to(next) < 1.0:
		state.path.pop_front()
	if moved.distance_squared_to(here) > 0.0001:
		IslandPlayer.move_to(state, moved)
		_look(state, here.direction_to(moved))
		state.action = "walk"

static func _look(state: Dictionary, direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	state.dx = direction.x
	state.dy = direction.y
	if absf(direction.x) > 0.05:
		state.facing = 1 if direction.x > 0.0 else -1

static func _clear_line(zone: Dictionary, start: Vector2, target: Vector2) -> bool:
	var samples: int = maxi(1, ceili(start.distance_to(target) / 8.0))
	for step: int in range(1, samples + 1):
		if not WorldMap.walkable(zone, start.lerp(target, float(step) / samples)):
			return false
	return true

static func _path(zone: Dictionary, start: Vector2, target: Vector2) -> Array:
	if _clear_line(zone, start, target):
		return [[target.x, target.y]]
	var start_tile: Vector2i = ZoneManager.tile_at(start)
	var goal: Vector2i = ZoneManager.tile_at(target)
	var parent: Dictionary = {start_tile:start_tile}
	var queue: Array[Vector2i] = [start_tile]
	var cursor: int = 0
	var nearest: Vector2i = start_tile
	while cursor < queue.size() and cursor < 210:
		var tile: Vector2i = queue[cursor]
		cursor += 1
		if tile.distance_squared_to(goal) < nearest.distance_squared_to(goal):
			nearest = tile
		if tile == goal:
			break
		var from: Vector2 = start if tile == start_tile else ZoneManager.center(tile)
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = tile + offset
			if not parent.has(next) and _clear_line(zone, from, ZoneManager.center(next)):
				parent[next] = tile
				queue.append(next)
	var steps: Array = []
	while nearest != start_tile:
		var point: Vector2 = ZoneManager.center(nearest)
		steps.push_front([point.x, point.y])
		nearest = parent[nearest]
	return steps
