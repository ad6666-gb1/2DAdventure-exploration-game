class_name QualityTier
extends RefCounted

enum { ROUGH, COMMON, FINE, MASTERWORK, MYTHIC }
const COLOR: Array[Color] = [Color("#9e9e9e"), Color.WHITE, Color("#4caf50"), Color("#2196f3"), Color("#ffb300")]
const NAMES: Array[String] = ["粗糙", "普通", "精良", "卓越", "传说"]
const POWER: Array[float] = [0.85, 1.0, 1.2, 1.45, 1.8]
const PRICE: Array[float] = [0.75, 1.0, 1.45, 2.1, 3.5]

static func power(tier: int) -> float:
	return POWER[clampi(tier, 0, 4)]

static func score_to_tier(score: float) -> int:
	if score < 0.85:
		return ROUGH
	if score < 1.55:
		return COMMON
	if score < 2.25:
		return FINE
	if score < 2.95:
		return MASTERWORK
	return MYTHIC

static func gathered(tool_tier: int, fertility: float, room: float, rng: RandomNumberGenerator) -> int:
	return score_to_tier(1.0 + tool_tier * 0.35 + fertility * 0.6 + room + rng.randf_range(-0.35, 0.45))

static func crafted(weighted: float, station: int, room: float, rng: RandomNumberGenerator) -> int:
	return score_to_tier(weighted + station * 0.25 + room + rng.randf_range(-0.2, 0.3))

static func stack_key(id: String, tier: int) -> String:
	return "%s_%d" % [id, tier]
