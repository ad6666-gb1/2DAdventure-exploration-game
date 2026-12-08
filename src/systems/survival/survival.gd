class_name Survival
extends RefCounted

static func hunger_band(player: Dictionary) -> String:
	var hunger: float = float(player.get("hunger",100.0))
	if hunger<=0.0:
		return "starving"
	return "hungry" if hunger<=20.0 else "fed"

static func attack_interval(player: Dictionary) -> float:
	match hunger_band(player):
		"starving": return 1.55
		"hungry": return 1.22
	return 1.0

static func stamina_recovery(player: Dictionary) -> float:
	match hunger_band(player):
		"starving": return 0.0
		"hungry": return 0.55
	return 1.0

static func tick(player: Dictionary, seconds: float, hours: float, exertion: bool) -> void:
	if float(player.get("downed", 0.0)) > 0.0 or player.get("sleeping", false):
		return
	player.hunger = maxf(0.0, float(player.hunger) - hours * 3.2 * (1.5 if exertion else 1.0))
	if player.hunger <= 0.0:
		player.hp = maxf(1.0, float(player.hp) - hours * float(player.max_hp) * 0.05)
	if player.buffs.has("venom"):
		player.hp = maxf(1.0,float(player.hp)-seconds*1.15)
	player.regen_delay = maxf(0.0, float(player.regen_delay) - seconds)
	if player.regen_delay == 0.0 and not exertion:
		var rate: float = 8.0 if player.buffs.has("endurance") else 5.0
		rate *= 1.0 + IslandGear.attuned(player, "stamina")
		player.stamina = minf(float(player.stamina_cap),float(player.stamina)+seconds*rate*stamina_recovery(player))
	var buffs: Dictionary = player.buffs
	for id: String in buffs.keys():
		buffs[id] = float(buffs[id]) - seconds
		if float(buffs[id]) <= 0.0:
			buffs.erase(id)

static func spend(player: Dictionary, cost: float) -> bool:
	var actual: float = cost * TimeManager.midnight_cost() * (1.0 + IslandGear.attuned(player, "cost"))
	if float(player.stamina) < actual:
		return false
	player.stamina = maxf(0.0, float(player.stamina) - actual)
	player.regen_delay = 1.1
	return true

static func eat(player: Dictionary, stats: Dictionary, tier: int) -> void:
	var multiplier: float = QualityTier.power(tier)
	player.hunger = minf(100.0, float(player.hunger) + float(stats.hunger_restore) * multiplier)
	player.hp = minf(float(player.max_hp), float(player.hp) + float(stats.hp_restore) * multiplier)
	var id: String = str(stats.buff_id)
	if not id.is_empty():
		player.buffs[id] = float(stats.buff_duration) * multiplier
	if tier >= QualityTier.MASTERWORK and not id.is_empty():
		player.stamina_cap = 100.0
	player.action = "eat"
	player.action_left = 0.65
