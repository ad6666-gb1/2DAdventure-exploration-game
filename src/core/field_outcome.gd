class_name FieldOutcome
extends RefCounted

const ART: String = "res://assets/sprites/field/"
const FRAMES: int = 16
const PROP_FOOT: Vector2 = Vector2(82,116)
const BODY_FOOT: Vector2 = Vector2(128,110)
const TOUCH_FOOT: Vector2 = Vector2(22,32)
const PROP_AUTHORED_SIZE: float = 96.0
const SHADOW_DATA: String = "res://config/field_death_projection.json"
static var shadow_curves: Dictionary = {}

# Outcomes contain artwork anchors only. They never block movement or count as living targets.
static func put(zone: Dictionary, id: String, event: Dictionary, delay: float, span: float) -> void:
	if not zone.has("outcomes"):
		zone.outcomes = {}
	event.time = -delay
	event.span = span
	zone.outcomes[id] = event

static func tick(zone: Dictionary, delta: float) -> void:
	var events: Dictionary = zone.get("outcomes",{})
	for id: String in events.keys():
		var event: Dictionary = events[id]
		event.time = float(event.time)+delta
		if float(event.time)>=float(event.span):
			events.erase(id)
	if events.is_empty():
		zone.erase("outcomes")

static func progress(event: Dictionary) -> float:
	return clampf(float(event.time)/maxf(0.01,float(event.span)),0.0,1.0)

static func frame_index(event: Dictionary) -> int:
	return mini(FRAMES-1,floori(progress(event)*FRAMES))

static func artwork_path(event: Dictionary, prop_art: String="") -> String:
	if event.type=="enemy":
		return ART+"down_"+str(event.kind)+".png"
	if not bool(event.collapse):
		var group: String = str(event.kind) if event.kind in ["tree","rock"] else "plant"
		return ART+"touch_"+group+".png"
	return ART+"topple_"+prop_art.get_file().get_basename()+".png"

static func falling_shadow(kind: String,heading: int,progress: float) -> PackedFloat32Array:
	if shadow_curves.is_empty() and FileAccess.file_exists(SHADOW_DATA):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHADOW_DATA))
		if parsed is Dictionary:
			shadow_curves = parsed
	var directions: Array = shadow_curves.get(kind,[])
	if heading<0 or heading>=directions.size():
		return PackedFloat32Array()
	var frames: Array = directions[heading]
	if frames.size()!=FRAMES:
		return PackedFloat32Array()
	var sample: float = clampf(progress,0.0,1.0)*(FRAMES-1)
	var nearest: int = floori(sample)
	var first: Array = frames[nearest]
	var second: Array = frames[mini(nearest+1,FRAMES-1)]
	if first.size()!=6 or second.size()!=6:
		return PackedFloat32Array()
	var amount: float = sample-nearest
	var shadow: PackedFloat32Array = PackedFloat32Array()
	for index: int in range(6):
		var start_value: float = float(first[index])
		var end_value: float = float(second[index])
		if index==4:
			# An ellipse is unchanged by a half turn, so interpolate the shortest axis.
			end_value = start_value+wrapf(end_value-start_value,-PI*0.5,PI*0.5)
		shadow.append(lerpf(start_value,end_value,amount))
	return shadow
