class_name Crafting
extends RefCounted

const Gear = preload("res://src/systems/quality/gear.gd")

static func enqueue(zone: Dictionary, player: Dictionary, station: Dictionary, recipe_id: String, rng: RandomNumberGenerator, unlocks: Dictionary) -> String:
	var spec: Dictionary = ConfigDB.entry("buildings", station.kind)
	var recipe: Dictionary = ConfigDB.entry("recipes", recipe_id)
	if recipe.is_empty() or recipe.station_type != spec.get("station") or station.has("job"):
		return "工坊类型不符或正在加工"
	if recipe.unlock_blueprint_id != null and not unlocks.has(recipe.unlock_blueprint_id):
		return "请先研读行脚商人的图纸" if str(recipe.unlock_blueprint_id).begins_with("plan_") else "先击败前一生态的领主"
	var score: float = Inventory.consume(player.bag, recipe.inputs)
	if score < 0.0:
		return "原料不足"
	var bonus: float = Construction.room_bonus(zone, ZoneManager.tile_at(IslandPlayer.point(station)))
	var mastery: int = Gear.mastery_level(Gear.recipe_mastery(player, recipe_id))
	var tier: int = QualityTier.crafted(score, int(spec.station_tier), bonus + mastery * 0.16, rng)
	station.job = {"id": recipe.output_item_id, "n": recipe.output_count, "q": tier, "owner": player.id,
		"recipe": recipe_id, "seconds": float(recipe.craft_time_sec) / (1.0 + bonus + mastery * 0.1)}
	var item: Dictionary = ConfigDB.entry("items", str(recipe.output_item_id))
	var affix_count: int = Gear.crafted_affix_count(item, tier, mastery, rng)
	if not Gear.slot(item).is_empty():
		station.job.prepared_affixes = Gear.roll_affixes(item, affix_count, rng)
	return "开始加工"

static func estimate(zone: Dictionary, player: Dictionary, station: Dictionary, recipe_id: String) -> Dictionary:
	var recipe: Dictionary = ConfigDB.entry("recipes", recipe_id)
	var spec: Dictionary = ConfigDB.entry("buildings", str(station.get("kind", "")))
	if recipe.is_empty() or recipe.station_type != spec.get("station"):
		return {}
	var material: float = Inventory.consume(player.bag.duplicate(true), recipe.inputs)
	var completed: int = Gear.recipe_mastery(player, recipe_id)
	var mastery: int = Gear.mastery_level(completed)
	var result: Dictionary = {"completed":completed, "mastery":mastery, "ready":material >= 0.0}
	if material >= 0.0:
		var bonus: float = Construction.room_bonus(zone, ZoneManager.tile_at(IslandPlayer.point(station)))
		var score: float = material + float(spec.station_tier) * 0.25 + bonus + mastery * 0.16
		result.minimum = QualityTier.score_to_tier(score - 0.2)
		result.maximum = QualityTier.score_to_tier(score + 0.3)
	return result

static func tick(zone: Dictionary, minutes: float) -> void:
	for station: Dictionary in zone.buildings.values():
		if station.has("job"):
			station.job.seconds = maxf(0.0, float(station.job.seconds) - minutes * 60.0 / 96.0)

static func collect(player: Dictionary, station: Dictionary, rng: RandomNumberGenerator) -> String:
	var job: Dictionary = station.get("job", {})
	if job.is_empty() or job.owner != player.id:
		return "没有你的工坊订单"
	if float(job.seconds) > 0.0:
		return "仍在加工 · %.1f" % job.seconds
	var model: Dictionary = ConfigDB.entry("items", str(job.id))
	var count: int = 0
	if not Gear.slot(model).is_empty():
		if not job.has("prepared_affixes"):
			job.prepared_affixes = Gear.roll_affixes(model, Gear.crafted_affix_count(model, int(job.q), 0, rng), rng)
		count = Gear.give_prepared(player.bag, str(job.id), int(job.q), job.prepared_affixes)
	else:
		count = Inventory.give(player.bag, job.id, int(job.n), int(job.q), rng)
	if count == 0:
		return "背包已满"
	job.n = int(job.n) - count
	if int(job.n) == 0:
		var recipe: String = str(job.get("recipe", ""))
		if not recipe.is_empty():
			if not player.get("craft_mastery") is Dictionary:
				player.craft_mastery = {}
			player.craft_mastery[recipe] = Gear.recipe_mastery(player, recipe) + 1
		station.erase("job")
	return "加工完成 · " + str(ConfigDB.entry("items", job.id).name)
