class_name RaidDirector
extends RefCounted

var state: Dictionary = {"day":0,"wave":0,"remaining":0,"warning":0.0}

func tick(home: Dictionary, residents: Array, delta: float, combat: IslandCombat) -> void:
	var rules: WorldRulesConfig = combat.rules
	if not rules.enable_raid:
		return
	if int(state.day)!=TimeManager.day and TimeManager.day % rules.raid_interval_days == 0 and TimeManager.elapsed>=930.0:
		if rules.raid_trigger_mode==WorldRulesConfig.RaidTrigger.ONLY_WHEN_HOME_OCCUPIED and residents.is_empty():
			return
		state = {"day":TimeManager.day,"wave":0,"remaining":2+rules.raid_difficulty,"warning":16.0}
		EventBus.notice.emit("袭营警报 · 16 秒后岛屿外围出现敌军")
	if int(state.remaining)<=0:
		return
	if float(state.warning)>0:
		state.warning = maxf(0.0,float(state.warning)-delta)
		if float(state.warning)>0:
			return
	elif home.enemies.values().any(func(enemy: Dictionary) -> bool: return not enemy.get("wild_game",false)):
		return
	var middle: Vector2i = Vector2i(int(float(home.width)*0.5),int(float(home.height)*0.5))
	var points: Array[Vector2i] = [middle+Vector2i(0,-15),middle+Vector2i(-17,0),middle+Vector2i(16,0),middle+Vector2i(0,13)]
	state.wave = int(state.wave)+1
	state.remaining = int(state.remaining)-1
	for i: int in range(3+rules.raid_difficulty+int(state.wave)):
		var enemy: String = ["siege","looter","raider_runner","raider_hex"][i % 4]
		var at: Vector2 = ZoneManager.center(points[i%points.size()])+Vector2(float(i/points.size())*10.0,0)
		combat.create_enemy(home,enemy,at,[0.7,1.0,1.5][rules.raid_difficulty])
	EventBus.notice.emit("袭营 · 第 %d 波" % state.wave)
