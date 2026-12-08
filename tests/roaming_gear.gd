extends SceneTree

var failures: PackedStringArray = []
var inventory: Script
var crafting: Script
var islander: Script

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	inventory = load("res://src/core/inventory.gd")
	crafting = load("res://src/systems/building/crafting.gd")
	islander = load("res://src/entities/player.gd")
	var world: Script = load("res://src/core/world_map.gd")
	var zone: Dictionary = world.generate("home_island", 2036, 0, 1)
	load("res://src/systems/building/construction.gd").reindex(zone)
	root.get_node("TimeManager").reset(load("res://src/core/world_rules.gd").new())
	var player: Dictionary = islander.create("customer", "旅人", world.spawn_point(zone))
	var rng := RandomNumberGenerator.new()
	rng.seed = 871
	_test_crafting(player, zone, rng)
	if ResourceLoader.exists("res://src/systems/quality/gear.gd"):
		_test_gear(load("res://src/systems/quality/gear.gd"), player, rng)
		_test_survival_bonuses(player)
		_test_farm_bonuses(world, zone, player, rng)
		_test_motion_and_attack(player, zone, rng)
	else:
		_check(false, "Reforging and equipment slots are unavailable")
	if ResourceLoader.exists("res://src/systems/market/roaming_merchant.gd"):
		_test_merchant(load("res://src/systems/market/roaming_merchant.gd"), player, zone, rng)
	else:
		_check(false, "Daily roaming merchant is unavailable")
	if failures.is_empty():
		print("PASS roaming merchant rotation, trading, gear crafting, reforging and upgrades")
	else:
		printerr("FAIL roaming gear: ", failures)
	quit(0 if failures.is_empty() else 1)

func _test_crafting(player: Dictionary, zone: Dictionary, rng: RandomNumberGenerator) -> void:
	var station: Dictionary = {"kind":"workbench", "x":player.x, "y":player.y}
	var db: Node = root.get_node("ConfigDB")
	var recipe: Dictionary = db.entry("recipes", "bronze_pick")
	player.bag.clear()
	for component: Dictionary in recipe.inputs:
		inventory.give(player.bag, component.item_id, int(component.count), 0)
	var before: Dictionary = player.bag.duplicate(true)
	var estimate: Dictionary = crafting.estimate(zone, player, station, "bronze_pick")
	_check(estimate.get("ready", false) and player.bag == before, "Previewing quality leaves all materials available")
	_check(crafting.enqueue(zone, player, station, "bronze_pick", rng, {}) == "开始加工", "Can craft with rough materials")
	station.job.seconds = 0.0
	crafting.collect(player, station, rng)
	var key: String = player.bag.keys()[0]
	var tool: Dictionary = player.bag[key]
	_check(int(tool.q) <= 1, "Fixture must craft a low-quality tool")
	_check(int(tool.q) >= int(estimate.get("minimum", 5)) and int(tool.q) <= int(estimate.get("maximum", -1)), "The displayed quality range predicts the finished item")
	_check(tool.affixes.size() >= 1 and tool.affixes.size() <= 3, "Low-quality crafted tools must have 1–3 affixes")
	_check(tool.get("instance_uuid", "") == key, "Crafted tools have a stable instance identity")
	for id: String in tool.affixes:
		_check(db.entry("affixes", id).target_type == "tool", "Tool only rolls relevant affixes")
	_check(int(player.get("craft_mastery", {}).get("bronze_pick", 0)) == 1, "Collecting a completed job improves recipe mastery")

func _test_gear(gear: Script, player: Dictionary, rng: RandomNumberGenerator) -> void:
	var db: Node = root.get_node("ConfigDB")
	var rough_counts: Dictionary = {}
	var affix_rng := RandomNumberGenerator.new()
	affix_rng.seed = 8728
	for _roll: int in range(250):
		var count: int = gear.crafted_affix_count(db.entry("items", "bronze_pick"), 0, 0, affix_rng)
		rough_counts[count] = true
	_check(rough_counts.size() == 3 and rough_counts.has(1) and rough_counts.has(2) and rough_counts.has(3), "The entire 1–3 range is possible even on a rough tool")
	_check(gear.slot(db.entry("items", "bronze_hood")) == "head", "Legacy hood maps to head")
	_check(gear.slot(db.entry("items", "bronze_coat")) == "body", "Legacy coat maps to body")
	player.bag.clear()
	inventory.give(player.bag, "bronze_ring", 1, 1)
	player.equipment.ring = "bronze_ring_1"
	_check(gear.attuned(player, "crit") > 0.0, "A ring grants a combat stat while equipped")
	var unlocks: Dictionary = {}
	inventory.give(player.bag, "plan_wayfarer_pick", 1, 1)
	gear.study(player, "plan_wayfarer_pick_1", unlocks)
	_check(unlocks.has("plan_wayfarer_pick") and inventory.count(player.bag, "plan_wayfarer_pick") == 0, "Studying consumes the blueprint and unlocks its output")
	gear.give_instance(player.bag, "wayfarer_pick", 0, rng, 1)
	var pick_key: String = ""
	for key: String in player.bag:
		if player.bag[key].id == "wayfarer_pick":
			pick_key = key
	if pick_key.is_empty():
		_check(false, "Wayfarer pick exists after granting an instance")
		return
	var station: Dictionary = {"kind":"workbench"}
	var tool: Dictionary = player.bag[pick_key]
	var original_affixes: Array = tool.affixes.duplicate()
	_check(not gear.reforge(player, pick_key, station, rng).begins_with("重铸完成"), "Reforging requires a core or substitute materials")
	_check(tool.affixes == original_affixes, "A failed reforge preserves the gear")
	inventory.give(player.bag, "dust", 50)
	inventory.give(player.bag, "bone", 12)
	for attempt: int in range(3):
		_check(gear.reforge(player, pick_key, station, rng).begins_with("重铸完成"), "Monster materials offer a deterministic reforge path")
	_check(tool.affixes.size() >= 2 and tool.instance_uuid == pick_key, "A third reforge promotes the affix count and preserves identity")
	inventory.give(player.bag, "reforging_core", 1)
	var dust: int = inventory.count(player.bag, "dust")
	gear.reforge(player, pick_key, station, rng)
	_check(inventory.count(player.bag, "reforging_core") == 0 and inventory.count(player.bag, "dust") == dust, "A reforge uses either a core or raw materials, never both")
	inventory.give(player.bag, "bar_bronze", 5)
	gear.upgrade(player, pick_key, station)
	_check(int(tool.get("upgrade", 0)) == 1 and gear.upgrade_power(tool) > 1.0, "Upgrading raises the equipped item's power")

func _test_survival_bonuses(player: Dictionary) -> void:
	var survival: Script = load("res://src/systems/survival/survival.gd")
	inventory.give(player.bag, "bronze_legs", 1, 1)
	inventory.give(player.bag, "bronze_neck", 1, 1)
	player.equipment.legs = "bronze_legs_1"
	player.equipment.neck = "bronze_neck_1"
	player.hunger = 100.0
	player.stamina = 50.0
	player.regen_delay = 0.0
	survival.tick(player, 0.5, 0.0, false)
	_check(is_equal_approx(float(player.stamina), 52.625), "Worn leg armor improves actual stamina recovery")
	var time: Node = root.get_node("TimeManager")
	var cost: float = 9.75 * time.midnight_cost()
	var reserve: float = float(player.stamina)
	survival.spend(player, 10.0)
	_check(is_equal_approx(float(player.stamina), reserve - cost), "Worn necklace reduces actual exertion cost")

func _test_farm_bonuses(world: Script, zone: Dictionary, player: Dictionary, rng: RandomNumberGenerator) -> void:
	var map: Node = root.get_node("ZoneManager")
	var farm: Script = load("res://src/systems/farming/farm.gd")
	var construction: Script = load("res://src/systems/building/construction.gd")
	var origin: Vector2i = map.tile_at(islander.point(player))
	var plot: Vector2i = origin
	for offset: Vector2i in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(2, 2)]:
		var tile: Vector2i = origin + offset
		var cell: String = map.key(tile)
		if world.surface(zone, tile) != "water" and construction.at(zone, tile).is_empty() and not zone.props.has(cell) and not zone.farms.has(cell) and not zone.portals.has(cell):
			plot = tile
			break
	if plot == origin:
		_check(false, "Farm fixture has an empty tile near the player")
		return
	player.bag.quality_hoe = {"id":"bronze_hoe","n":1,"q":1,"affixes":["tool_0","tool_1","tool_2"]}
	player.equipment.hoe = "quality_hoe"
	player.stamina = 1.9
	_check(farm.operate(zone, player, plot, "till", rng).begins_with("土地已耕好"), "A low-stamina player can use a hoe with reduced cost")
	var bed: Dictionary = zone.farms.get(map.key(plot), {})
	_check(float(bed.get("tool_quality", 0.0)) > 0.0 and float(bed.get("tool_yield", 0.0)) > 0.0, "Tilling carries the tool's quality and yield into the crop cycle")

func _test_motion_and_attack(player: Dictionary, zone: Dictionary, rng: RandomNumberGenerator) -> void:
	inventory.give(player.bag, "bronze_cape", 1, 1)
	player.equipment.cape = "bronze_cape_1"
	player.move = [1.0, 0.0]
	var origin: Vector2 = islander.point(player)
	islander.pace(player, 0.25, 0.0, func(_zone: String, _point: Vector2) -> bool: return true)
	_check(is_equal_approx(float(player.x) - origin.x, 28.1875), "Worn cape improves actual walking speed")
	islander.move_to(player, origin)
	var ring: String = str(player.equipment.ring)
	player.equipment.erase("ring")
	player.bag.wayfarer_attack_fixture = {"id":"wayfarer_sabre","q":1,"n":1,"affixes":[],"upgrade":3}
	player.equipment.weapon = "wayfarer_attack_fixture"
	player.stamina = 100.0
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var combat: RefCounted = load("res://src/systems/combat/combat.gd").new(rng, rules, func(_biome: String, _point: Vector2) -> void: pass, Callable())
	combat.attack(zone, player, origin + Vector2(55, 0), false)
	_check(is_equal_approx(float(player.get("strike", {}).get("damage", 0.0)), 61.19), "Upgraded weapons improve actual attack damage")
	var boss: Dictionary = combat.create_enemy(zone, "boss_meadow", origin + Vector2(55, 0))
	combat.hurt_enemy(zone, str(boss.id), 10000.0, str(player.id))
	_check(zone.drops.values().any(func(drop: Dictionary) -> bool: return drop.item == "reforging_core"), "Defeating a boss produces a real reforge core drop")
	player.equipment.ring = ring

func _test_merchant(merchant: Script, player: Dictionary, zone: Dictionary, rng: RandomNumberGenerator) -> void:
	var visits: int = 0
	var save: Dictionary = {}
	var active_day: int = 0
	var zones: Dictionary = {zone.id:zone}
	for day: int in range(1, 181):
		var state: Dictionary = {}
		merchant.tick(state, 2036, day, 0.0, zones, [player], 2)
		if state.get("active", false):
			visits += 1
			save = state
			active_day = day
	_check(visits > 3 and visits < 40, "Merchant occurs occasionally across many days")
	if save.is_empty():
		return
	var duplicate: Dictionary = {}
	merchant.tick(duplicate, 2036, active_day, 0.0, zones, [player], 2)
	_check(save == duplicate, "A seed and day generate the same arrival and goods")
	var other: Dictionary = zone.duplicate(true)
	other.id = "other_island"
	zones[other.id] = other
	var traveler: Dictionary = player.duplicate(true)
	traveler.id = "other_player"
	traveler.zone = other.id
	var multiplayer: Dictionary = {}
	var reordered: Dictionary = {}
	merchant.tick(multiplayer, 2036, active_day, 0.0, zones, [player, traveler], 2)
	merchant.tick(reordered, 2036, active_day, 0.0, zones, [traveler, player], 2)
	_check(multiplayer == reordered and multiplayer.get("zone", "") in zones, "Across two active maps one arrival is selected regardless of connection order")
	var moving: Dictionary = save.duplicate(true)
	for step: int in range(32):
		merchant.tick(moving, 2036, active_day, 0.1, zones, [player], 2)
	_check(merchant.nearby(moving, player), "A nearby merchant walks into trading distance by following the player")
	var names: Array = save.offers.map(func(offer: Dictionary) -> Variant: return offer.id)
	_check("plan_wayfarer_pick" in names and "plan_wayfarer_lantern" in names, "Merchant stocks exclusive tool plans and construction kits")
	var wallet: Dictionary = {"gold":1000}
	var plan: Dictionary = save.offers.filter(func(offer: Dictionary) -> bool: return offer.id == "plan_wayfarer_pick")[0]
	var stock: int = int(plan.n)
	var origin: Vector2 = islander.point(player)
	merchant.buy(save, player, wallet, "plan_wayfarer_pick", rng)
	_check(int(plan.n) == stock and int(wallet.gold) == 1000, "Remote purchases never spend gold or stock")
	islander.move_to(player, islander.point(save))
	merchant.buy(save, player, wallet, "plan_wayfarer_pick", rng)
	_check(int(plan.n) == stock - 1 and int(wallet.gold) == 1000 - int(plan.price), "Buy charges the server-side quote once")
	merchant.buy(save, player, wallet, "plan_wayfarer_pick", rng)
	_check(int(plan.n) == 0 and int(wallet.gold) == 1000 - int(plan.price), "A sold out blueprint cannot be replayed")
	var receipt_gold: int = int(wallet.gold)
	inventory.give(player.bag, "key_meadow", 1, 1)
	merchant.sell(save, player, wallet, "key_meadow_1", 1)
	_check(int(wallet.gold) == receipt_gold and inventory.count(player.bag, "key_meadow") == 1, "Bound progression keys cannot be sold")
	merchant.sell(save, player, wallet, "bronze_ring_1", 1)
	_check(int(wallet.gold) == receipt_gold and inventory.count(player.bag, "bronze_ring") == 1, "Equipped gear cannot be sold")
	player.equipment.erase("hoe")
	player.held_slot = 0
	player.quick_slots = ["quality_hoe"]
	merchant.sell(save, player, wallet, "quality_hoe", 1)
	_check(int(wallet.gold) == receipt_gold and player.bag.has("quality_hoe"), "The currently held item cannot be sold")
	player.erase("held_slot")
	inventory.give(player.bag, "wood", 3, 1)
	merchant.sell(save, player, wallet, "wood_1", 2)
	_check(int(wallet.gold) > receipt_gold and inventory.count(player.bag, "wood") == 1, "Selling goods credits stock removed from the bag")
	islander.move_to(player, origin)
	merchant.tick(save, 2036, active_day, 0.1, zones, [player], 2)
	_check(int(plan.n) == 0, "Ticking on the same day preserves exhausted stock")

func _check(value: bool, description: String) -> void:
	if not value:
		failures.append(description)
