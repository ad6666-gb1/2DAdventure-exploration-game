class_name CharacterAnimator
extends RefCounted

var phase: float = 0.0
var face_scale: float = 1.0
var idle_for: float = 0.0
var hitstop: float = 0.0
var salt: float = 0.0
var squash: Vector2 = Vector2.ONE
var lift: float = 0.0
var tilt: float = 0.0
var variant: String = ""

func advance(delta: float, pose: String, direction: int, hungry: bool, cold: bool, ambient_time: float) -> void:
	if hitstop > 0.0:
		hitstop = maxf(0.0, hitstop - delta)
		return
	phase += delta * (3.2 if hungry else 2.1)
	face_scale = -1.0 if direction < 0 else 1.0
	var moving: bool = pose in ["walk", "run", "roll"]
	idle_for = 0.0 if moving or pose != "idle" else idle_for + delta
	variant = ""
	var breath: float = sin(phase + salt) * (0.025 if hungry else 0.016)
	var lean: float = 0.0
	var compression: float = 0.0
	lift = 0.0
	match pose:
		"walk", "run":
			lift = absf(sin(phase * (4.6 if pose == "run" else 3.3))) * (1.4 if pose == "run" else 0.75)
			lean = sin(phase * 3.3) * 0.016 + float(direction) * 0.024
		"tool", "attack":
			lean = sin(phase * 3.2) * 0.065 + float(direction) * 0.07
			compression = -0.07
		"roll":
			lean = float(direction) * 0.15
			compression = -0.20
		"eat":
			lift = absf(sin(phase * 3.0)) * 0.9
			compression = absf(sin(phase * 3.0)) * -0.06
		"sleep", "downed":
			compression = -0.53
			lean = 0.20 * float(direction)
		_:
			var interval: float = 4.0 + fposmod(salt, 4.0)
			if idle_for > interval and fposmod(ambient_time + salt, interval + 1.1) < 1.1:
				lean = sin(phase * 1.8) * (0.026 if cold else 0.035)
				variant = "冷" if cold else ("饿" if hungry else ("♪" if int(salt) % 3 == 0 else "…"))
				compression = -0.05
	squash = Vector2((1.0 - breath * 0.65 - compression * 0.6) * (face_scale if absf(face_scale) > 0.02 else 0.02),
		1.0 + breath + compression - (0.04 if hungry else 0.0))
	tilt = lerpf(tilt, lean, minf(delta * 20.0, 1.0))

func hit() -> void:
	hitstop = 0.042
