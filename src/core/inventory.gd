class_name Inventory
extends RefCounted

const CAPACITY: int = 48

static func give(bag: Dictionary, id: String, amount: int, tier: int = 1, rng: RandomNumberGenerator = null) -> int:
	var catalog: Dictionary = ConfigDB.entry("items", id)
	if catalog.is_empty() or amount <= 0:
		return 0
	tier = clampi(tier, 0, 4)
	var unique: bool = tier >= QualityTier.FINE and str(catalog.category) in ["weapon", "armor", "tool"]
	var limit: int = int(catalog.max_stack)
	var remain: int = amount
	if not unique:
		for key: String in bag:
			var stack: Dictionary = bag[key]
			if stack.id == id and int(stack.q) == tier and stack.affixes.is_empty():
				var added: int = mini(remain, limit - int(stack.n))
				stack.n = int(stack.n) + added
				remain -= added
				if remain == 0:
					return amount
	while remain > 0 and bag.size() < CAPACITY:
		var base: String = QualityTier.stack_key(id, tier)
		var key: String = base
		var affixes: Array = []
		if unique:
			key = Crypto.new().generate_random_bytes(12).hex_encode()
			var eligible: Array = ConfigDB.rows("affixes").filter(func(row: Dictionary) -> bool: return row.target_type == catalog.category)
			while affixes.size() < tier - 1 and not eligible.is_empty():
				var index: int = rng.randi_range(0, eligible.size() - 1) if rng != null else randi_range(0, eligible.size() - 1)
				affixes.append(eligible.pop_at(index).id)
		elif bag.has(key):
			var suffix: int = 2
			while bag.has("%s:%d" % [base, suffix]):
				suffix += 1
			key = "%s:%d" % [base, suffix]
		var added: int = mini(limit, remain)
		bag[key] = {"id": id, "q": tier, "n": added, "affixes": affixes}
		if unique:
			bag[key].instance_uuid = key
		remain -= added
	return amount - remain

static func remove(bag: Dictionary, key: String, amount: int) -> bool:
	if not bag.has(key) or amount < 1 or int(bag[key].n) < amount:
		return false
	bag[key].n = int(bag[key].n) - amount
	if int(bag[key].n) == 0:
		bag.erase(key)
	return true

static func count(bag: Dictionary, id: String, min_tier: int = 0) -> int:
	var total: int = 0
	for stack: Dictionary in bag.values():
		if stack.id == id and int(stack.q) >= min_tier:
			total += int(stack.n)
	return total

static func consume(bag: Dictionary, requirements: Array, min_tier: int = 0) -> float:
	var demand: Dictionary = {}
	for entry: Dictionary in requirements:
		demand[entry.item_id] = int(demand.get(entry.item_id, 0)) + int(entry.count)
	for id: String in demand:
		if int(demand[id]) < 1 or count(bag, id, min_tier) < int(demand[id]):
			return -1.0
	var score: int = 0
	var total: int = 0
	var keys: Array = bag.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(bag[a].q) < int(bag[b].q))
	for key: String in keys:
		var row: Dictionary = bag[key]
		var take: int = mini(int(row.n), int(demand.get(row.id, 0)))
		if take > 0 and int(row.q) >= min_tier:
			score += take * int(row.q)
			total += take
			demand[row.id] = int(demand[row.id]) - take
			remove(bag, key, take)
	return float(score) / float(maxi(total, 1))

static func tool(player: Dictionary, role: String) -> Dictionary:
	var result: Dictionary = {}
	var key: String = str(player.equipment.get(role, ""))
	if player.bag.has(key):
		result = player.bag[key]
	return result

static func title(stack: Dictionary) -> String:
	var names: PackedStringArray = []
	for id: String in stack.affixes:
		names.append(str(ConfigDB.entry("affixes", id).get("name", id)))
	return "%s · %s%s" % [ConfigDB.entry("items", stack.id).get("name", stack.id),
		QualityTier.NAMES[int(stack.q)], " · " + "/".join(names) if not names.is_empty() else ""]
