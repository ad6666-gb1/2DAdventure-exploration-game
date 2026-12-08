class_name IslandFarm
extends RefCounted

static func soil() -> Dictionary:
	return {"seed": "", "water": 0.0, "fertility": 0.0, "hours": 0.0, "tool": 1, "display_stage": 0}

static func tick(zone: Dictionary, hours: float) -> void:
	if hours <= 0.0:
		return
	var seasons: Array[String] = ["spring","summer","autumn","winter"]
	var season: String = seasons[posmod(floori(float(TimeManager.day-1)/7.0),4)]
	for farm: Dictionary in zone.farms.values():
		if str(farm.seed).is_empty():
			continue
		var spec: Dictionary = ConfigDB.entry("crops", farm.seed)
		var rate: float = float(spec.water_consume_per_day) / 24.0
		var watered: float = minf(hours, float(farm.water) / maxf(rate, 0.01))
		var preferred: float = 1.2 if zone.biome in spec.preferred_biomes or (zone.biome == ZoneManager.HOME and spec.husbandry) else 0.82
		var favorite: String = str(spec.get("preferred_season","all"))
		if favorite!="all":
			preferred *= 1.10 if favorite==season else 0.95
		farm.water = maxf(0.0, float(farm.water) - watered * rate)
		farm.hours = minf(float(spec.growth_hours), float(farm.hours) + watered * preferred * (1.0 + float(farm.fertility) * 0.18))
		farm.display_stage = mini(int(spec.stages), floori(float(farm.hours) / float(spec.growth_hours) * (float(spec.stages) - 0.001)) + 1)

static func operate(zone: Dictionary, player: Dictionary, tile: Vector2i, action: String, rng: RandomNumberGenerator) -> String:
	var key: String = ZoneManager.key(tile)
	if not Construction.bounds(zone, tile) or WorldMap.surface(zone,tile) == "water" or zone.props.has(key) or zone.portals.has(key) or zone.get("dock_tiles",{}).has(key) or zone.get("town_reserved",{}).has(key):
		return "请选择可耕作的地面"
	if ZoneManager.center(tile).distance_to(IslandPlayer.point(player)) > 126.0:
		return "离地块太远"
	var seed: Dictionary = ConfigDB.entry("crops", str(player.seed))
	var building: Dictionary = Construction.at(zone, tile)
	if not building.is_empty():
		var facilities: Dictionary = ConfigDB.entry("buildings", building.kind)
		if facilities.get("kind") != "facility":
			return "建筑挡住了耕地"
		if action == "plant" and seed.husbandry and facilities.get("facility") != seed.facility:
			return "该产物需要对应设施"
	elif action == "plant" and seed.husbandry:
		return "请在对应养殖设施上操作"
	var hoe: Dictionary = Inventory.held_tool(player, "hoe") if action in ["till", "plant"] else {}
	if not zone.farms.has(key):
		if action not in ["plant","till"] or not Survival.spend(player, 2.0 * (1.0 + IslandGear.modifier(hoe, "cost"))):
			return "先耕地播种"
		zone.farms[key] = soil()
		if action=="till":
			_hoe_record(zone.farms[key], hoe)
			return "土地已耕好"
	var cell: Dictionary = zone.farms[key]
	match action:
		"plant":
			if not str(cell.seed).is_empty():
				return "此处已有作物"
			if Inventory.consume(player.bag, [{"item_id": seed.seed_item_id, "count": 1}]) < 0.0:
				return "缺少所选种子或种群"
			cell.seed = seed.id
			if not hoe.is_empty():
				_hoe_record(cell, hoe)
			cell.hours = 0.0
			cell.display_stage = 1
			cell.water = 1.0 if seed.husbandry else 0.0
			return "已播种 · " + str(ConfigDB.entry("items", seed.harvest_item_id).name)
		"water":
			var can: Dictionary = Inventory.held_tool(player, "water")
			if not Survival.spend(player, 2.0 * (1.0 + IslandGear.modifier(can, "cost"))):
				return "体力不足"
			cell.water = 1.0
			cell.water_quality = maxf(float(cell.get("water_quality", 0.0)), IslandGear.modifier(can, "quality"))
			cell.water_yield = maxf(float(cell.get("water_yield", 0.0)), IslandGear.modifier(can, "yield"))
			return "土壤已浇透"
		"fertilize":
			if float(cell.fertility) >= 1.0:
				return "肥力已满"
			if Inventory.consume(player.bag, [{"item_id": "soil", "count": 1}]) < 0.0:
				return "需要腐殖肥"
			cell.fertility = minf(1.0, float(cell.fertility) + 0.5)
			return "肥力增加"
		"harvest":
			var crop: Dictionary = ConfigDB.entry("crops", str(cell.seed))
			if crop.is_empty() or float(cell.hours) < float(crop.growth_hours):
				return "作物尚未成熟"
			var quality_bonus: float = maxf(float(cell.get("tool_quality", 0.0)), float(cell.get("water_quality", 0.0))) + IslandGear.attuned(player, "quality")
			var quality: int = QualityTier.gathered(int(cell.tool), float(cell.fertility), Construction.room_bonus(zone,tile) + quality_bonus, rng)
			var yield_count: int = rng.randi_range(int(crop.base_yield_min), int(crop.base_yield_max))
			var yield_bonus: float = maxf(float(cell.get("tool_yield", 0.0)), float(cell.get("water_yield", 0.0))) + IslandGear.attuned(player, "yield")
			if yield_bonus > 0.0:
				var extra: float = float(yield_count) * yield_bonus
				yield_count += floori(extra) + int(rng.randf() < fposmod(extra, 1.0))
			var item: String = str(crop.harvest_item_id)
			if rng.randf() < float(crop.mutant_chance) * (1.0 + float(cell.fertility)):
				item = str(crop.mutant_item_id)
			var received: int = Inventory.give(player.bag, item, yield_count, quality, rng)
			if received == 0:
				return "背包已满"
			Inventory.give(player.bag, str(crop.seed_item_id), 2, quality, rng)
			cell.seed = ""
			cell.hours = 0.0
			cell.display_stage = 0
			cell.fertility = maxf(0.0, float(cell.fertility) - 0.2)
			cell.erase("water_quality")
			cell.erase("water_yield")
			return "收获 %s ×%d · %s" % [ConfigDB.entry("items", item).name, received, QualityTier.NAMES[quality]]
		"till":
			return "土地已经耕好"
	return "未知农事"

static func _hoe_record(cell: Dictionary, tool: Dictionary) -> void:
	cell.tool = int(tool.get("q", 1))
	cell.tool_quality = IslandGear.modifier(tool, "quality")
	cell.tool_yield = IslandGear.modifier(tool, "yield")
