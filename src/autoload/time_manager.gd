extends Node

var rules: WorldRulesConfig = WorldRulesConfig.new()
var day: int = 1
# Minutes elapsed since 06:00. Midnight and forced sleep are within the same playable day.
var elapsed: float = 0.0
var countdown: float = -1.0
var ready_leases: Dictionary = {}

func reset(config: WorldRulesConfig) -> void:
	rules = config
	day = 1
	elapsed = 0.0
	countdown = -1.0
	ready_leases.clear()

func minute_of_day() -> int:
	return posmod(360 + int(elapsed), 1440)

func clock() -> String:
	var minutes: int = minute_of_day()
	return "%02d:%02d" % [int(minutes / 60.0), minutes % 60]

func midnight_cost() -> float:
	return 2.0 if elapsed >= 1080.0 else 1.0

func advance(seconds: float, online: Array) -> float:
	if rules.natural_nights:
		var minutes: float = seconds*1440.0/float(rules.day_duration_sec)
		elapsed += minutes
		while elapsed>=1440.0:
			var remainder: float = elapsed-1440.0
			next_day(false)
			elapsed = remainder
		return minutes/60.0
	if not online.is_empty() and online.all(func(id: Variant) -> bool: return ready_leases.has(id)):
		next_day(false)
		return 0.0
	if countdown >= 0.0:
		countdown -= seconds
		if countdown <= 0.0:
			next_day(true)
		return 0.0
	var before: float = elapsed
	elapsed = minf(1200.0, elapsed + seconds * 1440.0 / float(rules.day_duration_sec))
	if before < 960.0 and elapsed >= 960.0:
		EventBus.clock_warning.emit("22:00 · 夜深了，记得回家休息")
	if elapsed >= 1200.0:
		countdown = 10.0
		EventBus.clock_warning.emit("02:00 · 10 秒后全员昏睡")
	return (elapsed - before) / 60.0

func next_day(forced: bool) -> void:
	day += 1
	elapsed = 0.0
	countdown = -1.0
	ready_leases.clear()
	EventBus.day_started.emit(day, forced)

func serialize() -> Dictionary:
	return {"day": day, "elapsed": elapsed, "countdown": countdown}

func restore(data: Dictionary) -> void:
	day = maxi(1, int(data.get("day", 1)))
	elapsed = clampf(float(data.get("elapsed", 0)), 0.0, 1439.99 if rules.natural_nights else 1200.0)
	countdown = -1.0 if rules.natural_nights else clampf(float(data.get("countdown", -1)), -1.0, 10.0)
	ready_leases.clear()
