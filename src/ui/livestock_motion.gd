class_name LivestockMotion
extends RefCounted

const ART: String = "res://assets/sprites/livestock/motion/"
const AUTHORED: String = "res://assets/sprites/livestock/authored/"
const FRAMES: int = 16
const STATES: int = 3
const CELL: Vector2i = Vector2i(128,112)
const BASELINE: float = 93.0
const ART_HEIGHT: float = 76.0
const HEIGHTS: Dictionary = {"honey":15.0,"egg":16.0,"milk":37.5,"trout":16.0,"silk":12.0,"wool":26.0}
const WALK_SECONDS: Dictionary = {"egg":1.50,"milk":1.78,"wool":1.68}
const VIGNETTE_SECONDS: Dictionary = {
	"honey":Vector3(1.20,1.75,1.90),
	"trout":Vector3(2.60,2.45,2.15),
	"silk":Vector3(2.65,3.05,2.40),
}
static var paths: Dictionary = {}

static func path(kind: String) -> String:
	if not paths.has(kind):
		var whole: String = AUTHORED+kind+".png"
		paths[kind] = whole if ResourceLoader.exists(whole,"Texture2D") else ART+kind+".png"
	return paths[kind]

static func frame_grid(file: String) -> Vector2i:
	return Vector2i(FRAMES,STATES if file.begins_with(AUTHORED) else 2)

static func place(node: Sprite2D, p: Vector2, kind: String, stage: float, key: String, clock: float) -> void:
	var seeded: float = float(posmod(key.hash(),97))/11.0
	var local_clock: float = clock+seeded
	var size: float = float(HEIGHTS[kind])*lerpf(.80,1.0,stage)/ART_HEIGHT
	var row: int = 0
	var frame: float
	var offset: float = 0.0
	var turn: bool = false
	var ground_animal: bool = WALK_SECONDS.has(kind)
	var authored: bool = node.texture!=null and node.texture.get_height()==CELL.y*STATES
	if ground_animal:
		var duration: float = WALK_SECONDS[kind]
		var rest: float = 2.6 if kind=="milk" else 2.25
		var time: float = fposmod(local_clock,(duration+rest)*2.0)
		var block: float = duration+rest
		turn = time>=block
		var local: float = fposmod(time,block)
		var left: float = -4.6 if kind=="milk" else -5.2
		var right: float = -left
		var travelled: float = smoothstep(0.0,duration,local)
		offset = lerpf(left,right,travelled) * (-1.0 if turn else 1.0)
		if local<duration:
			row = 1
			frame = travelled
		else:
			frame = clampf((local-duration)/rest,0.0,.999)
			if authored:
				var foraging: bool = frame>=0.42
				row = 2 if foraging else 0
				frame = inverse_lerp(0.42,1.0,frame) if foraging else frame/0.42
	elif authored:
		var elapsed: Vector3 = VIGNETTE_SECONDS[kind]
		var moment: float = fposmod(local_clock,elapsed.x+elapsed.y+elapsed.z)
		if moment<elapsed.x:
			frame = moment/elapsed.x
		elif moment<elapsed.x+elapsed.y:
			row = 1
			frame = (moment-elapsed.x)/elapsed.y
		else:
			row = 2
			frame = (moment-elapsed.x-elapsed.y)/elapsed.z
	else:
		var tempo: float = .70 if kind=="honey" else (.48 if kind=="trout" else .38)
		var cycle: float = local_clock*tempo
		row = 1 if posmod(floori(cycle),3)==1 else 0
		frame = fposmod(cycle,1.0)
	node.hframes = FRAMES
	node.vframes = STATES if authored else 2
	node.frame_coords = Vector2i(mini(FRAMES-1,floori(frame*FRAMES)),row)
	node.offset = Vector2(0,float(CELL.y)*.5-BASELINE)
	node.scale = Vector2.ONE*size
	node.flip_h = turn
	node.position = p+Vector2(offset,4.0 if ground_animal else 1.5)
	node.material = null
