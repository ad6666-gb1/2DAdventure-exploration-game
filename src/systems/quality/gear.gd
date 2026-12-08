class_name IslandGear
extends RefCounted

const WEARABLE_SLOTS: Array[String] = ["head", "body", "legs", "boots", "cape", "offhand", "ring", "neck"]
const LEGACY_SLOTS: Dictionary = {"head":"hood", "body":"coat"}
const UPGRADE_METALS: Array[String] = ["bronze", "mycelium", "tidal", "ember", "glacier", "astral"]
const PITY_LIMIT: int = 3
const REFORGE_CORE: String = "reforging_core"
const STAT_CAPS: Dictionary = {"move":0.35, "stamina":0.6, "cost":0.0, "damage":0.45,
	"speed":0.4, "crit":0.35, "resist":0.55, "yield":0.5, "quality":0.55}
const STAT_NAMES: Dictionary = {"move":"移速", "stamina":"体力恢复", "cost":"体力消耗", "damage":"伤害",
	"speed":"动作速度", "crit":"会心率", "resist":"抗性", "yield":"产量", "quality":"品质", "armor":"护甲"}

static func slot(item: Dictionary) -> String:
	match str(item.get("category", "")):
		"weapon": return "weapon"
		"tool", "armor":
			var tags: Array = item.get("tags", [])
			var found: String = str(item.get("equipment_slot", tags.back() if not tags.is_empty() else ""))
			return {"hood":"head", "coat":"body"}.get(found, found)
	return ""

static func normalize_slots(player: Dictionary) -> void:
	var slots: Dictionary = player.get("equipment", {})
	for name: String in LEGACY_SLOTS:
		var old: String = LEGACY_SLOTS[name]
		if slots.has(old) and not slots.has(name):
			slots[name] = slots[old]
		slots.erase(old)

static func modifier(stack: Dictionary, stat: String) -> float:
	var amount: float = 0.0
	for id: String in stack.get("affixes", []):
		var affix: Dictionary = ConfigDB.entry("affixes", id)
		amount += float(affix.get("stat_modifiers", {}).get(stat, 0.0))
	return amount

static func attuned(player: Dictionary, stat: String) -> float:
	var amount: float = 0.0
	for name: String in WEARABLE_SLOTS:
		var stack: Dictionary = equipped(player, name)
		if stack.is_empty():
			continue
		var item: Dictionary = ConfigDB.entry("items", str(stack.id))
		var base: float = float(item.stats.get(stat, 0.0))
		amount += base * QualityTier.power(int(stack.q)) * upgrade_power(stack) + modifier(stack, stat)
	return clampf(amount, -0.4 if stat == "cost" else 0.0, float(STAT_CAPS.get(stat, 0.5)))

static func equipped(player: Dictionary, name: String) -> Dictionary:
	var slots: Dictionary = player.get("equipment", {})
	var key: String = str(slots.get(name, slots.get(LEGACY_SLOTS.get(name, ""), "")))
	if key.is_empty():
		return {}
	var stack: Dictionary = player.get("bag", {}).get(key, {})
	return stack if slot(ConfigDB.entry("items", str(stack.get("id", "")))) == name else {}

static func protection(player: Dictionary) -> float:
	var total: float = 0.0
	for name: String in WEARABLE_SLOTS:
		var stack: Dictionary = equipped(player, name)
		if stack.is_empty():
			continue
		var stats: Dictionary = ConfigDB.entry("items", str(stack.id)).stats
		total += float(stats.get("armor", 0.0)) * QualityTier.power(int(stack.q)) * upgrade_power(stack) * (1.0 + modifier(stack, "armor"))
	return total

static func upgrade_power(stack: Dictionary) -> float:
	var item: Dictionary = ConfigDB.entry("items", str(stack.get("id", "")))
	var level: int = clampi(int(stack.get("upgrade", 0)), 0, int(item.get("max_upgrade", 3)))
	return 1.0 + level * float(item.get("upgrade_growth", 0.12))

static func recipe_mastery(player: Dictionary, recipe_id: String) -> int:
	return int(player.get("craft_mastery", {}).get(recipe_id, 0))

static func mastery_level(completed: int) -> int:
	return int(completed >= 3) + int(completed >= 8) + int(completed >= 16)

static func crafted_affix_count(item: Dictionary, tier: int, mastery: int, rng: RandomNumberGenerator) -> int:
	if slot(item).is_empty() or not item.get("affix_eligible", true):
		return 0
	var minimum: int = clampi(maxi(int(item.get("min_affixes", 0)), tier - 1), 0, 3)
	if item.category == "tool":
		minimum = maxi(1, minimum)
	while minimum > 0 and minimum < 3 and rng.randf() < 0.14 + 0.1 * mastery:
		minimum += 1
	return minimum

static func roll_affixes(item: Dictionary, count: int, rng: RandomNumberGenerator) -> Array:
	var eligible: Array = _pool(item)
	var result: Array = []
	while result.size() < clampi(count, 0, 3) and not eligible.is_empty():
		result.append(eligible.pop_at(rng.randi_range(0, eligible.size() - 1)))
	return result

static func give_instance(bag: Dictionary, id: String, tier: int, rng: RandomNumberGenerator, count: int) -> int:
	return give_prepared(bag, id, tier, roll_affixes(ConfigDB.entry("items", id), count, rng))

static func give_prepared(bag: Dictionary, id: String, tier: int, affixes: Array) -> int:
	if bag.size() >= Inventory.CAPACITY or slot(ConfigDB.entry("items", id)).is_empty():
		return 0
	var crypto := Crypto.new()
	var key: String = crypto.generate_random_bytes(12).hex_encode()
	while bag.has(key):
		key = crypto.generate_random_bytes(12).hex_encode()
	bag[key] = {"id":id, "n":1, "q":clampi(tier, 0, 4), "affixes":affixes.duplicate(), "instance_uuid":key}
	return 1

static func study(player: Dictionary, key: String, unlocks: Dictionary) -> String:
	var stack: Dictionary = player.bag.get(key, {})
	var item: Dictionary = ConfigDB.entry("items", str(stack.get("id", "")))
	var target: String = str(item.get("blueprint_for", ""))
	var table: String = "buildings" if item.get("blueprint_type") == "building" else "recipes"
	if target.is_empty() or ConfigDB.entry(table, target).is_empty():
		return "没有可研读的图纸"
	if unlocks.has(item.id):
		return "这份图纸已研读"
	if not Inventory.remove(player.bag, key, 1):
		return "背包里没有这份图纸"
	unlocks[item.id] = true
	return "已解锁 · " + str(item.name)

static func reforge(player: Dictionary, key: String, station: Dictionary, rng: RandomNumberGenerator) -> String:
	var stack: Dictionary = player.bag.get(key, {})
	var item: Dictionary = ConfigDB.entry("items", str(stack.get("id", "")))
	var problem: String = _station_problem(item, station)
	if not problem.is_empty():
		return problem
	var pool_size: int = mini(3, _pool(item).size())
	if pool_size == 0:
		return "这件装备没有可重铸的词条"
	var original: Array = stack.get("affixes", [])
	var count: int = clampi(original.size(), 1, pool_size)
	var misses: int = int(stack.get("reforge_misses", 0))
	if not _pay_reforge(player.bag, item):
		return "需要一枚重铸结晶，或足量强化粉尘与兽骨"
	if original.is_empty() or count == pool_size:
		misses = 0
	elif misses + 1 >= PITY_LIMIT or rng.randf() < 0.24:
		count += 1
		misses = 0
	else:
		misses += 1
	var rolled: Array = roll_affixes(item, count, rng)
	if original.size() == count and rolled.all(func(id: String) -> bool: return id in original):
		var alternatives: Array = _pool(item).filter(func(id: String) -> bool: return id not in original)
		if not alternatives.is_empty():
			rolled[0] = alternatives[rng.randi_range(0, alternatives.size() - 1)]
	stack.affixes = rolled
	stack.reforge_misses = misses
	stack.instance_uuid = stack.get("instance_uuid", key)
	return "重铸完成 · " + Inventory.title(stack)

static func upgrade(player: Dictionary, key: String, station: Dictionary) -> String:
	var stack: Dictionary = player.bag.get(key, {})
	var item: Dictionary = ConfigDB.entry("items", str(stack.get("id", "")))
	var problem: String = _station_problem(item, station)
	if not problem.is_empty():
		return problem
	var level: int = int(stack.get("upgrade", 0))
	var cost: Array = upgrade_cost(item, level)
	if cost.is_empty():
		return "这件装备已经强化至上限"
	if Inventory.consume(player.bag, cost) < 0.0:
		return "缺少强化材料 · " + _requirements(cost)
	stack.upgrade = level + 1
	stack.instance_uuid = stack.get("instance_uuid", key)
	return "强化完成 · %s +%d" % [item.name, stack.upgrade]

static func upgrade_cost(item: Dictionary, current_level: int) -> Array:
	if slot(item).is_empty() or current_level < 0 or current_level >= int(item.get("max_upgrade", 3)):
		return []
	var tier: int = maxi(0, int(item.stats.get("tier", 1)) - 1)
	var metal: String = UPGRADE_METALS[mini(UPGRADE_METALS.size() - 1, tier + current_level)]
	return [{"item_id":"bar_" + metal, "count":2 + current_level}, {"item_id":"dust", "count":2 + current_level * 2}]

static func assessment(player: Dictionary, key: String) -> Dictionary:
	var stack: Dictionary = player.get("bag", {}).get(key, {})
	if stack.is_empty():
		return {}
	var item: Dictionary = ConfigDB.entry("items", str(stack.id))
	var quality: int = clampi(int(stack.q), 0, 4)
	var level: int = int(stack.get("upgrade", 0))
	var cost: Array = upgrade_cost(item, level)
	var names: PackedStringArray = []
	for id: String in stack.get("affixes", []):
		var affix: Dictionary = ConfigDB.entry("affixes", id)
		for stat: String in affix.get("stat_modifiers", {}):
			names.append("%s %s %+.0f%%" % [affix.name, STAT_NAMES.get(stat, stat), float(affix.stat_modifiers[stat]) * 100.0])
	var bonuses: PackedStringArray = []
	var power: float = QualityTier.power(quality) * upgrade_power(stack)
	for stat: String in STAT_NAMES:
		var value: float = float(item.get("stats", {}).get(stat, 0.0))
		if is_zero_approx(value) or (stat == "damage" and item.get("category") == "weapon"):
			continue
		var format: String = "基础%s %.1f" if stat == "armor" else "基础%s %+.0f%%"
		bonuses.append(format % [STAT_NAMES[stat], value * power * (1.0 if stat == "armor" else 100.0)])
	if item.get("category") == "weapon":
		bonuses.append("基础伤害 %.1f" % (float(item.stats.damage) * power))
	if item.get("category") == "tool":
		bonuses.append("基础作业效率 %.1f" % (float(item.stats.get("mining", 1)) * upgrade_power(stack)))
	var reforge_materials: Array = _reforge_materials(item)
	var misses: int = int(stack.get("reforge_misses", 0))
	var lines: PackedStringArray = ["%s · %s%s" % [item.get("name", stack.id), QualityTier.NAMES[quality], " +%d" % level if level > 0 else ""]]
	if not bonuses.is_empty():
		lines.append("  ".join(bonuses))
	if not names.is_empty():
		lines.append("  ".join(names))
	if not slot(item).is_empty() and item.get("affix_eligible", true):
		lines.append("强化材料 · " + _requirements(cost) if not cost.is_empty() else "强化已满")
		lines.append("重铸 · 重铸结晶 ×1 或 " + _requirements(reforge_materials))
		if names.size() < 3:
			lines.append("保底进度 · %d/%d" % [misses, PITY_LIMIT])
	return {"slot":slot(item), "quality":quality, "grade":QualityTier.NAMES[quality], "affixes":names, "bonuses":bonuses,
		"upgrade":level, "max_upgrade":int(item.get("max_upgrade", 3)), "upgrade_cost":cost,
		"reforge_progress":misses, "reforge_needed":PITY_LIMIT, "reforge_materials":reforge_materials, "summary":"\n".join(lines)}

static func _pool(item: Dictionary) -> Array:
	var category: String = str(item.get("category", ""))
	var role: String = slot(item)
	var ids: Array = []
	for row: Dictionary in ConfigDB.rows("affixes"):
		if row.target_type == category and (not row.has("roles") or role in row.roles):
			ids.append(row.id)
	return ids

static func _station_problem(item: Dictionary, station: Dictionary) -> String:
	if slot(item).is_empty() or not item.get("affix_eligible", true):
		return "请选择背包里的武器、工具或装备"
	var work: String = str(ConfigDB.entry("buildings", str(station.get("kind", ""))).get("station", ""))
	if work == "anvil" or (work == "workbench" and item.category == "tool"):
		return ""
	return "工具可在木工台或铁砧改造" if item.category == "tool" else "请到铁砧或铸造台改造装备"

static func _reforge_materials(item: Dictionary) -> Array:
	return [{"item_id":"dust", "count":4 + int(item.get("stats", {}).get("tier", 1))}, {"item_id":"bone", "count":2}]

static func _pay_reforge(bag: Dictionary, item: Dictionary) -> bool:
	return Inventory.consume(bag, [{"item_id":REFORGE_CORE, "count":1}]) >= 0.0 or Inventory.consume(bag, _reforge_materials(item)) >= 0.0

static func _requirements(cost: Array) -> String:
	var descriptions: PackedStringArray = []
	for part: Dictionary in cost:
		descriptions.append("%s ×%d" % [ConfigDB.entry("items", part.item_id).get("name", part.item_id), part.count])
	return "、".join(descriptions)
