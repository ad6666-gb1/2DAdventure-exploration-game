class_name Crafting
extends RefCounted

static func enqueue(zone: Dictionary, player: Dictionary, station: Dictionary, recipe_id: String, rng: RandomNumberGenerator, unlocks: Dictionary) -> String:
	var spec: Dictionary = ConfigDB.entry("buildings", station.kind)
	var recipe: Dictionary = ConfigDB.entry("recipes", recipe_id)
	if recipe.is_empty() or recipe.station_type != spec.get("station") or station.has("job"):
		return "工坊类型不符或正在加工"
	if recipe.unlock_blueprint_id != null and not unlocks.has(recipe.unlock_blueprint_id):
		return "先击败前一生态的领主"
	var score: float = Inventory.consume(player.bag, recipe.inputs)
	if score < 0.0:
		return "原料不足"
	var bonus: float = Construction.room_bonus(zone, ZoneManager.tile_at(IslandPlayer.point(station)))
	var tier: int = QualityTier.crafted(score, int(spec.station_tier), bonus, rng)
	station.job = {"id": recipe.output_item_id, "n": recipe.output_count, "q": tier, "owner": player.id,
		"seconds": float(recipe.craft_time_sec) / (1.0 + bonus)}
	return "开始加工"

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
	var count: int = Inventory.give(player.bag, job.id, int(job.n), int(job.q), rng)
	if count == 0:
		return "背包已满"
	job.n = int(job.n) - count
	if int(job.n) == 0:
		station.erase("job")
	return "加工完成 · " + str(ConfigDB.entry("items", job.id).name)
