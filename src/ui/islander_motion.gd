class_name IslanderMotion
extends RefCounted

const PATH: String = "res://assets/sprites/characters/npcs/motion/"
const POSES: Array[String] = ["idle","walk","run","talk","work","look","listen","greet"]
const FRAMES: int = 16
const CELL: Vector2i = Vector2i(144,142)
const BASELINE: float = 109.0
const SCALE: float = 1.50
const NPC_WALK: float = 39.0
const NPC_RUN: float = 48.0

static func tempo(pose: String) -> float:
	match pose:
		"idle": return 0.36
		"look": return 0.48
		"listen": return 0.54
		"talk": return 0.76
		"greet": return 0.77
		_: return 0.92

static func texture_path(person: String, pose: String) -> String:
	return PATH+"%s_%s.png" % [person,pose]

static func render(canvas: CanvasItem, person: String, pose: String, direction: int,
		cycle: float, clock: float, size: float, gait_amplitude: float=1.0) -> bool:
	if pose not in POSES:
		return false
	var traveling: bool = pose in ["walk","run"]
	if traveling and gait_amplitude<0.82:
		var stride: float = (NPC_RUN if pose=="run" else NPC_WALK)/size
		return IslanderStride.draw(canvas,person,Vector2.ZERO,size,direction,cycle,pose=="run",
			smoothstep(0.06,0.82,gait_amplitude),stride)
	var file: String = texture_path(person,pose)
	var cache: AnimationAtlasCache = canvas.get_tree().root.get_node("AssetLoader").get("animation_atlases")
	var sheet: Texture2D = cache.request(file,3)
	if sheet==null:
		var artwork: Texture2D = AvatarArtwork.figure({},mini(direction,2),person)
		if artwork==null:
			return false
		var bounds: Vector2 = artwork.get_size()
		var ratio: float = 64.0*size/bounds.y
		canvas.draw_set_transform(Vector2.ZERO,0.0,Vector2(-ratio if direction==2 else ratio,ratio))
		canvas.draw_texture_rect(artwork,Rect2(-Vector2(bounds.x*0.5,217.0),bounds),false)
		canvas.draw_set_transform(Vector2.ZERO)
		return true
	var progress: float = cycle
	if not traveling:
		progress = clock*tempo(pose)
	var frame: int = mini(FRAMES-1,floori(fposmod(progress,1.0)*FRAMES))
	var box: Rect2 = Rect2(Vector2(CELL.x*frame,CELL.y*direction),Vector2(CELL))
	var factor: float = size/SCALE
	var place: Rect2 = Rect2(Vector2(-float(CELL.x)*0.5,-BASELINE)*factor,Vector2(CELL)*factor)
	canvas.draw_texture_rect_region(sheet,place,box)
	return true
