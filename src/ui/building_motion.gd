class_name BuildingMotion
extends Sprite2D

const PATH: String = "res://assets/sprites/building_motion/"
const FRAMES: int = 8
const ANCHORS: Dictionary = {
	"hinge":Vector3(0.57,0.13,27), "sleep":Vector3(0.57,0.54,41), "flame":Vector3(0.51,0.61,26),
	"shutter":Vector3(0.51,0.58,34), "fabric":Vector3(0.61,0.66,39), "seat":Vector3(0.51,0.48,32),
	"rinse":Vector3(0.53,0.48,39), "water":Vector3(0.51,0.44,45), "chime":Vector3(0.62,0.57,32),
	"wheel":Vector3(0.45,0.34,33), "leaf":Vector3(0.51,0.56,33), "study":Vector3(0.57,0.60,38),
	"work":Vector3(0.53,0.66,45), "storage":Vector3(0.53,0.64,34), "commerce":Vector3(0.50,0.51,34),
	"garden":Vector3(0.53,0.31,38), "defense":Vector3(0.52,0.69,42), "surface":Vector3(0.50,0.03,42),
	"masonry":Vector3(0.56,0.26,31), "embers":Vector3(0.56,0.65,36),
	"dial":Vector3(0.53,0.64,28), "pottery":Vector3(0.53,0.53,25), "tea":Vector3(0.53,0.56,30),
}
const SPECIFIC_ATTACHMENTS: Dictionary = {
	"paper_lamp":Vector3(0.69,0.50,17), "lantern":Vector3(0.52,0.44,15), "frost_lamp":Vector3(0.50,0.72,21),
	"wayfarer_lantern":Vector3(0.52,0.44,16),
	"torch":Vector3(0.51,0.89,24), "chime":Vector3(0.65,0.60,36), "bell":Vector3(0.53,0.56,38),
	"bedroll":Vector3(0.52,0.49,38), "fish_pond":Vector3(0.53,0.41,40), "fountain":Vector3(0.50,0.58,47),
}
var serial: int = -1
var elapsed: float = 0.0
var effect_name: String = ""

static func effect_path(effect: String) -> String:
	return PATH+effect+".png"

static func needed(row: Dictionary, spec: Dictionary) -> bool:
	return row.has("use_kind") or not ambient(row,spec).is_empty() or spec.kind=="window"

static func ambient(row: Dictionary, spec: Dictionary) -> String:
	if spec.id in ["lantern","wayfarer_lantern","paper_lamp","frost_lamp","torch","brazier"] and BuildingUse.is_lit(row):
		return "flame"
	if spec.id=="fountain" and BuildingUse.has_flow(row):
		return "water"
	if spec.id in ["banner","banner_sign"]:
		return "fabric"
	if not row.get("job",{}).is_empty():
		return "embers" if spec.id in ["furnace","kiln","smelter","forge","cooking_pot","oven"] else "work"
	return ""

func present(row: Dictionary, spec: Dictionary, contact: Vector2, silhouette: Vector2, now: float, delta: float, staffed: bool=false) -> void:
	position = contact+Vector2(0,0.35)
	var event: int = int(row.get("use_serial",0))
	if event!=serial:
		serial = event
		elapsed = 0.0
	else:
		elapsed += delta
	var duration: float = maxf(0.15,float(row.get("use_span",1.0)))
	var pulse: String = str(row.get("use_kind","")) if elapsed<duration else ""
	var loop: String = ambient(row,spec)
	if loop.is_empty() and staffed:
		loop = str(BuildingUse.profile(spec).get("effect",""))
	var effect: String = pulse if not pulse.is_empty() else loop
	if effect.is_empty() and spec.kind=="window":
		effect = "shutter"
	if not ANCHORS.has(effect):
		hide()
		return
	show()
	if effect!=effect_name:
		texture = get_node("/root/AssetLoader").call("texture",effect_path(effect),effect)
		hframes = FRAMES
		effect_name = effect
	var progress: float = elapsed/duration if not pulse.is_empty() else fposmod(now*0.83+float(posmod(str(row.id).hash(),17))*0.12,1.0)
	var opening: bool = effect=="shutter" and bool(row.get("shutters_open",false))
	if effect=="shutter":
		progress = (1.0-progress if opening else progress) if not pulse.is_empty() else (0.0 if opening else 1.0)
	frame = clampi(floori(progress*FRAMES),0,FRAMES-1)
	if effect=="wheel":
		var original: Texture2D = get_node("/root/AssetLoader").call("texture",WorldArt.catalog_path("buildings",spec),str(spec.id))
		var base_rect: Rect2i = WorldArt.visible_sprite_box(original)
		var fit: float = silhouette.x/float(base_rect.size.x)
		scale = Vector2.ONE*fit
		offset = WorldArt.grounded_offset(original.get_size(),base_rect)-Vector2(0,0.35/fit)
		flip_h = int(row.rot)>=2
		modulate = Color.WHITE
		return
	var place: Vector3 = SPECIFIC_ATTACHMENTS.get(spec.id,ANCHORS[effect])
	var width: float = place.z
	var x: float = (place.x-0.5)*silhouette.x
	if int(row.rot)>=2:
		x = -x
	flip_h = int(row.rot)>=2
	var anchor: Vector2 = Vector2(x,-silhouette.y*place.y)
	var pixel_scale: float = width/(texture.get_width()/float(FRAMES))
	scale = Vector2.ONE*pixel_scale
	offset = anchor/pixel_scale-Vector2(0,7)
	var alpha: float = 0.92
	if effect=="flame" and not BuildingUse.is_lit(row):
		alpha = 0.67*(1.0-progress)
	elif pulse.is_empty() and effect in ["fabric","water"]:
		alpha = 0.66
	if effect=="flame" and spec.id=="frost_lamp":
		modulate = Color(0.64,0.91,1.0,alpha)
	else:
		modulate = Color(1,1,1,alpha)
