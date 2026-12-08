class_name IslandSound
extends Node

const SPEED: int = 22050
var source: AudioStreamPlayer
var ambient: AudioStreamPlayer
var cues: Dictionary = {}
var current: String = ""
var requested_biome: String = ""
var requested_night: bool = false
var producing: String = ""
var ambience_worker: Thread

func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	source = AudioStreamPlayer.new()
	source.volume_db = -18
	add_child(source)
	ambient = AudioStreamPlayer.new()
	ambient.volume_db = -27
	add_child(ambient)
	cues.click = _make(0.08,480,0.32,0.05)
	cues.travel = _make(0.55,535,0.7,0.08)
	cues.melee = _make(0.16,137,0.26,0.66)
	cues.ranged = _make(0.16,275,0.16,0.54)
	cues.magic = _make(0.34,495,0.21,0.15)
	cues.axe = _make(0.15,118,0.36,0.51)
	cues.pick = _make(0.19,647,0.23,0.41)
	cues.hand = _make(0.095,220,0.13,0.16)
	cues.tool = _make(0.105,207,0.12,0.45)
	cues.roll = _make(0.13,86,0.24,0.32)

func play_cue(name: String) -> void:
	if cues.has(name):
		source.stream = cues[name]
		source.play()

func volume(group: String,gain: float) -> void:
	var player: AudioStreamPlayer = source if group=="effects" else ambient
	if player!=null:
		player.volume_db = linear_to_db(maxf(0.0001,gain))+(-16.0 if group=="effects" else -24.0)

func update_atmosphere(zone: String,elapsed: float) -> void:
	if ambient==null:
		return
	var marker: String = zone + (":night" if elapsed>=930.0 else ":day")
	if marker!=current:
		current = marker
		requested_biome = zone
		requested_night = elapsed>=930.0
	if ambience_worker!=null and not ambience_worker.is_alive():
		var stream: AudioStreamWAV = ambience_worker.wait_to_finish()
		ambience_worker = null
		if producing==current:
			ambient.stream = stream
			ambient.play()
	if ambience_worker==null and producing!=current:
		producing = current
		ambience_worker = Thread.new()
		if ambience_worker.start(_ambience.bind(requested_biome,requested_night),Thread.PRIORITY_LOW)!=OK:
			ambience_worker = null

func _exit_tree() -> void:
	if ambience_worker!=null:
		ambience_worker.wait_to_finish()

func _make(seconds: float,frequency: float,gain: float,grain: float) -> AudioStreamWAV:
	var samples: PackedByteArray = []
	var steps: int = int(float(SPEED)*seconds)
	samples.resize(steps*2)
	for i: int in range(steps):
		var t: float = float(i)/SPEED
		var v: float = sin(t*TAU*frequency*(1.0-t*0.52))*gain + sin(t*TAU*frequency*7.3)*grain*0.22
		var envelope: float = minf(t*200.0,1.0)*pow(1.0-t/seconds,2.0)
		samples.encode_s16(i*2,roundi(clampf(v*envelope,-1,1)*26000.0))
	return _stream(samples,steps,false)

func _ambience(zone: String,night: bool) -> AudioStreamWAV:
	var steps: int = SPEED*5
	var samples: PackedByteArray = []
	samples.resize(steps*2)
	var root_hz: float = 110.0 if zone in ["home_island","meadow"] else 82.0 + posmod(zone.hash(),31)
	if night: root_hz *= 0.75
	for i: int in range(steps):
		var t: float = float(i)/SPEED
		var envelope: float = pow(sin(PI*t/5.0),2.0)
		var notes: float = sin(TAU*root_hz*t)*0.12+sin(TAU*root_hz*1.5*t)*0.075
		var pulse: float = sin(TAU*root_hz*2.0*t)*maxf(0.0,sin(t*TAU*0.4))*0.045
		samples.encode_s16(i*2,roundi((notes+pulse)*envelope*29000.0))
	return _stream(samples,steps,true)

func _stream(samples: PackedByteArray,length: int,loop: bool) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SPEED
	wav.data = samples
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = length
	return wav


func silence() -> void:
	if source!=null:
		source.stop()
		source.stream = null
	if ambient!=null:
		ambient.stop()
		ambient.stream = null
	current = ""
	producing = ""
