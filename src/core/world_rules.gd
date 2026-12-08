class_name WorldRulesConfig
extends Resource

enum RaidTrigger { ALWAYS_ALERT_ALL, ONLY_WHEN_HOME_OCCUPIED }
enum RaidDifficulty { CASUAL, NORMAL, HARDCORE }
enum Economy { SHARED_TREASURY, COMPETITIVE_SHOPS }
enum Death { NONE, DROP_GOLD_10, DROP_UNBOUND_ITEMS, DOWNED_RESCUE }
enum Loot { SHARED_FIRST_COME, PERSONAL_INSTANCED }

@export_range(300, 7200) var day_duration_sec: int = 900
@export var enable_raid: bool = true
@export_range(3, 10) var raid_interval_days: int = 5
@export var raid_trigger_mode: RaidTrigger = RaidTrigger.ALWAYS_ALERT_ALL
@export var raid_difficulty: RaidDifficulty = RaidDifficulty.NORMAL
@export var economy_mode: Economy = Economy.SHARED_TREASURY
@export var max_shops_per_player: int = 1
@export var death_penalty: Death = Death.DOWNED_RESCUE
@export var dungeon_reset_days: int = 3
@export var loot_ownership: Loot = Loot.PERSONAL_INSTANCED
@export_range(1,10) var map_scale: int = 1
@export var natural_nights: bool = false

func apply(data: Dictionary) -> void:
	day_duration_sec = clampi(int(data.get("day_duration_sec", day_duration_sec)), 300, 7200)
	enable_raid = bool(data.get("enable_raid", enable_raid))
	raid_interval_days = clampi(int(data.get("raid_interval_days", raid_interval_days)), 3, 10)
	raid_trigger_mode = clampi(int(data.get("raid_trigger_mode", raid_trigger_mode)), 0, 1) as RaidTrigger
	raid_difficulty = clampi(int(data.get("raid_difficulty", raid_difficulty)), 0, 2) as RaidDifficulty
	economy_mode = clampi(int(data.get("economy_mode", economy_mode)), 0, 1) as Economy
	var plots: int = int(data.get("max_shops_per_player", max_shops_per_player))
	max_shops_per_player = plots if plots in [0, 1, 3] else 1
	death_penalty = clampi(int(data.get("death_penalty", death_penalty)), 0, 3) as Death
	var reset: int = int(data.get("dungeon_reset_days", dungeon_reset_days))
	dungeon_reset_days = reset if reset in [0, 1, 3, 7] else 3
	loot_ownership = clampi(int(data.get("loot_ownership", loot_ownership)), 0, 1) as Loot
	map_scale = clampi(int(data.get("map_scale",map_scale)),1,10)
	natural_nights = bool(data.get("natural_nights",natural_nights))

func to_dict() -> Dictionary:
	return {
		"day_duration_sec": day_duration_sec, "enable_raid": enable_raid,
		"raid_interval_days": raid_interval_days, "raid_trigger_mode": raid_trigger_mode,
		"raid_difficulty": raid_difficulty, "economy_mode": economy_mode,
		"max_shops_per_player": max_shops_per_player, "death_penalty": death_penalty,
		"dungeon_reset_days": dungeon_reset_days, "loot_ownership": loot_ownership,
		"map_scale":map_scale,"natural_nights":natural_nights,
	}
