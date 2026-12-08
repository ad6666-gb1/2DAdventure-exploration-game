class_name WorldArt
extends RefCounted

const CELL: float = 32.0
const PIXELS_PER_METRE: float = 32.0
const HERO_HEIGHT: float = 54.0
const HOME_SHELTER_HEIGHT: float = 192.0
const HOME_SHELTER_WIDTH: float = 208.0
const HOME_SHELTER_ART: String = "res://assets/sprites/tiles/ecology/home_shelter.png"
# Front projected width and height in metres. Overhead bed depth and plinths
# are represented in the art; these extents do not change collision tiles.
const KIND_METRES: Dictionary = {
	"floor":Vector2(1.0,1.0), "wall":Vector2(1.02,2.78), "door":Vector2(1.20,2.64),
	"window":Vector2(1.02,2.78), "station":Vector2(1.92,1.05), "facility":Vector2(1.20,0.90),
	"shelf":Vector2(1.05,1.35), "counter":Vector2(1.55,1.78), "storage":Vector2(0.86,0.63),
	"sign":Vector2(0.91,1.40), "board":Vector2(1.05,1.65), "bed":Vector2(2.10,0.92),
	"decor":Vector2(1.0,1.00), "trap":Vector2(1.05,0.36),
}
const ITEM_METRES: Dictionary = {
	"workbench":Vector2(1.78,0.99), "carpenter":Vector2(2.00,1.19),
	"furnace":Vector2(2.05,1.92), "kiln":Vector2(1.85,1.68), "smelter":Vector2(2.07,2.03),
	"cooking_pot":Vector2(1.25,1.01), "oven":Vector2(1.75,1.58), "smoker":Vector2(1.16,1.55),
	"alchemy_table":Vector2(1.76,1.13), "distillery":Vector2(1.82,1.62),
	"anvil":Vector2(1.14,0.86), "forge":Vector2(1.89,1.52),
	"animal_pen":Vector2(1.76,1.11), "fish_pond":Vector2(1.50,0.88),
	"silkworm_box":Vector2(0.90,0.70), "garden_plot":Vector2(1.02,0.58), "apiary":Vector2(0.90,0.97),
	"shelf_cold":Vector2(1.04,1.20), "shelf_gilded":Vector2(1.09,1.24),
	"counter_grand":Vector2(1.90,1.85),
	"fern":Vector2(0.90,0.69), "daisy":Vector2(0.55,0.47), "bamboo":Vector2(0.77,1.03),
	"lantern":Vector2(0.26,0.45), "vase":Vector2(0.37,0.46), "torch":Vector2(0.50,1.52),
	"wayfarer_lantern":Vector2(0.34,0.58),
	"paper_lamp":Vector2(0.65,1.03), "frost_lamp":Vector2(0.60,0.80),
	"stool":Vector2(0.44,0.49), "bench":Vector2(1.42,0.52), "chair":Vector2(0.51,0.94),
	"desk":Vector2(1.30,0.93), "books":Vector2(0.69,0.84), "teaset":Vector2(0.92,0.77),
	"bath":Vector2(1.29,0.85), "clock":Vector2(0.74,0.74), "fountain":Vector2(1.68,1.22),
	"bell":Vector2(1.22,1.49), "rack":Vector2(1.43,1.39), "wheel":Vector2(1.23,1.28),
	"canvas":Vector2(0.95,1.41), "map":Vector2(0.93,1.40), "framed_leaf":Vector2(0.94,1.25),
	"statue":Vector2(0.99,1.16), "scarecrow":Vector2(1.28,1.68),
	"chime":Vector2(1.03,1.18), "totem":Vector2(1.17,1.54), "banner":Vector2(1.19,1.76),
	"bedroll":Vector2(1.98,0.52), "snare":Vector2(0.76,0.30), "ballista":Vector2(1.53,1.02),
	"arrow_tower":Vector2(1.76,4.63), "longbow_tower":Vector2(1.83,4.82),
	"star_tower":Vector2(1.62,4.50), "arcane_tower":Vector2(1.60,4.27), "frost_tower":Vector2(1.63,4.31),
}
const BIOME_INDEX: Dictionary = {"home_island":0,"meadow":0,"fungal":1,"ruins":2,"volcanic":3,"winter":4,"void":5}
const STOCK_HEIGHTS: Dictionary = {"honey":15.0,"egg":21.0,"milk":32.0,"trout":16.0,"silk":12.0,"wool":27.0}
# The envelope scales the painted figure uniformly. A low body seen along its
# length can occupy less of it than an upright front or a raised pair of wings.
const ENEMY_METRES: Dictionary = {
	"slime":0.96, "boar":1.20, "hare":0.58, "wasp":0.60, "meadow_elite":1.60, "boss_meadow":3.15,
	"spore":0.73, "mush":1.02, "bat":0.83, "crawler":1.10, "fungal_elite":1.25, "boss_fungal":2.80,
	"crab":1.05, "eel":1.25, "shade":1.36, "coral":1.76, "ruins_elite":1.82, "boss_ruins":3.34,
	"sparker":0.79, "golem":2.22, "ram":1.29, "salamander":1.02, "volcanic_elite":2.12, "boss_volcanic":3.24,
	"wolf":1.30, "owl":0.78, "mammoth":3.20, "iceworm":1.53, "winter_elite":0.99, "boss_winter":3.28,
	"seeker":1.13, "mote":0.60, "oracle":1.50, "shell":2.03, "void_elite":1.82, "boss_void":3.16,
	"siege":1.93, "looter":1.69, "raider_runner":1.73, "raider_hex":1.75,
}

static func catalog_path(table: String, record: Dictionary) -> String:
	match table:
		"crops":
			return "res://assets/sprites/crops/%s.png" % record.id
		"npcs":
			return "res://assets/sprites/characters/npcs/%s.png" % record.id
		_:
			return str(record.sprite_path)

static func field_sprite(crop: Dictionary, ratio: float) -> String:
	if crop.get("husbandry",false):
		return "res://assets/sprites/livestock/%s_motion.png" % crop.id
	var stage: String = "sprout" if ratio<=0.34 else ("growing" if ratio<0.99 else "mature")
	return "res://assets/sprites/crops/%s_%s.png" % [crop.id,stage]

static func footprint_size(spec: Dictionary, rotation: int) -> Vector2:
	var raw: Array = spec.get("grid_size",[1,1])
	var cells: Vector2 = Vector2(float(raw[0]),float(raw[1]))
	return Vector2(cells.y,cells.x) if posmod(rotation,2)==1 else cells

static func building_contact(spec: Dictionary, center: Vector2, rotation: int) -> Vector2:
	if spec.get("free_place",false) or lying_flat(spec):
		return center
	var cells: Vector2 = footprint_size(spec,rotation)
	return center + Vector2((cells.x-1.0)*16.0,(cells.y-1.0)*32.0+9.0)

static func building_height(spec: Dictionary) -> float:
	return _building_metres(spec,0,"").y*PIXELS_PER_METRE

static func building_width(spec: Dictionary, rotation: int) -> float:
	return _building_metres(spec,rotation,"").x*PIXELS_PER_METRE

static func _building_metres(spec: Dictionary, rotation: int, style: String) -> Vector2:
	var kind: String = str(spec.get("kind",""))
	var id: String = str(spec.get("id",""))
	var side: bool = posmod(rotation,2)==1
	if style=="rail":
		return Vector2(0.58,1.06) if side else Vector2(1.02,0.78)
	if style=="low_wall":
		return Vector2(0.55,1.05) if side else Vector2(1.02,0.65)
	var dimensions: Vector2 = ITEM_METRES.get(id,KIND_METRES.get(kind,Vector2(1.0,1.0)))
	if not side:
		return dimensions
	match kind:
		"wall","window","door": return Vector2(dimensions.x*0.73,dimensions.y)
		"station": return Vector2(dimensions.x*0.76,dimensions.y)
		"bed":
			return Vector2(1.05,1.35 if id!="bedroll" else 1.05)
		_: return dimensions

static func building_sprite(spec: Dictionary, rotation: int, open: bool=false, style: String="") -> String:
	var path: String = catalog_path("buildings",spec)
	if style=="rail":
		path = "res://assets/sprites/tiles/ecology/fence.png"
	elif style=="low_wall":
		path = "res://assets/sprites/tiles/ecology/inside_wall.png"
	if spec.kind=="door" and open:
		path = path.get_basename()+"_open.png"
	var side: String = path.get_basename()+"_side.png"
	if posmod(rotation,2)==1 and ResourceLoader.exists(side,"Texture2D"):
		return side
	return path

static func height_for_style(spec: Dictionary, rotation: int, style: String="") -> float:
	return _building_metres(spec,rotation,style).y*PIXELS_PER_METRE

static func building_scale(box: Rect2i, spec: Dictionary, rotation: int, style: String="") -> Vector2:
	var limits: Vector2 = _building_metres(spec,rotation,style)*PIXELS_PER_METRE
	var silhouette: Vector2 = Vector2(box.size).max(Vector2.ONE)
	var kind: String = str(spec.get("kind",""))
	if kind in ["wall","window","door","bed"] or str(spec.get("id","")).ends_with("_tower"):
		return limits/silhouette
	return sprite_scale(silhouette,limits)

static func lying_flat(spec: Dictionary) -> bool:
	return spec.get("kind","")=="floor" or spec.get("id","") in ["carpet","runner"]

static func foundation_surface(spec: Dictionary, ground: String, furnished: bool, style: String="") -> String:
	if furnished or lying_flat(spec) or spec.get("free_place",false) or ground in ["water","garden","boards","stone_paving"]:
		return ground
	if style=="rail" or spec.get("kind","")=="trap" or spec.get("id","") in ["garden_plot","animal_pen"]:
		return "footing_earth"
	if spec.get("kind","") in ["station","wall","door","window","facility","storage","shelf","counter","board"] or spec.get("category","")=="defense":
		return "footing_stone"
	return "footing_earth"

static func contact_patch(spec: Dictionary, contact: Vector2, painted_width: float, style: String="") -> Rect2:
	var width: float = maxf(3.0,painted_width*0.83)
	var depth: float = clampf(width*0.175,2.4,6.8)
	if style=="rail" or spec.get("kind","")=="wall":
		depth = minf(depth,3.2)
	return Rect2(contact-Vector2(width*0.5,depth*0.80),Vector2(width,depth))

static func floor_size(spec: Dictionary, rotation: int) -> Vector2:
	if spec.get("kind","")=="floor":
		return footprint_size(spec,rotation)*CELL
	var dimensions: Vector2 = Vector2(1.65,0.51) if spec.get("id","")=="runner" else Vector2(1.32,0.87)
	return dimensions*PIXELS_PER_METRE

static var contacts: Dictionary = {}
static var contacts_loaded: bool = false

static func visible_sprite_box(texture: Texture2D) -> Rect2i:
	if not contacts_loaded:
		contacts_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/ground_anchors.json"))
		if parsed is Dictionary:
			contacts = parsed
	var authored: Array = contacts.get(texture.resource_path,[])
	if authored.size()==6 and Vector2(authored[0],authored[1])==texture.get_size():
		return Rect2i(int(authored[2]),int(authored[3]),int(authored[4]),int(authored[5]))
	var picture: Image = texture.get_image()
	if picture==null:
		return Rect2i(Vector2i.ZERO,Vector2i(texture.get_size()))
	if picture.is_compressed():
		picture.decompress()
	var box: Rect2i = picture.get_used_rect()
	if not box.has_area():
		return Rect2i(Vector2i.ZERO,Vector2i(texture.get_size()))
	# Ground the solid base. A soft edge or a few translucent pixels may extend below it.
	for y: int in range(box.end.y-1,box.position.y-1,-1):
		var solid: int = 0
		for x: int in range(box.position.x,box.end.x):
			if picture.get_pixel(x,y).a>=0.57:
				solid += 1
				if solid>=mini(3,box.size.x):
					box.size.y = y-box.position.y+1
					return box
	return box

static func grounded_offset(frame: Vector2, box: Rect2i) -> Vector2:
	return frame*0.5-Vector2(box.get_center().x,box.end.y)

static func grounded_rect(contact: Vector2, frame: Vector2, box: Rect2i, limits: Vector2) -> Rect2:
	var fitted: Vector2 = sprite_scale(frame,limits)
	return Rect2(contact+(grounded_offset(frame,box)-frame*0.5)*fitted,frame*fitted)

static func home_shelter(zone: Dictionary) -> Rect2:
	var left: int = int(int(zone.width)*0.5)-6
	var top: int = int(int(zone.height)*0.5)+2
	for x: int in range(left,left+5):
		var wall: Dictionary = zone.buildings.get("%d,%d" % [x,top],{})
		if wall.get("art_style","")!="low_wall":
			return Rect2()
	for y: int in range(top+1,top+5):
		for x: int in [left,left+4]:
			var wall: Dictionary = zone.buildings.get("%d,%d" % [x,y],{})
			if wall.get("art_style","")!="low_wall":
				return Rect2()
	return Rect2(Vector2(left,top)*CELL,Vector2(5,5)*CELL)

static func sprite_scale(frame: Vector2, limits: Vector2) -> Vector2:
	return Vector2.ONE*minf(limits.x/maxf(1.0,frame.x),limits.y/maxf(1.0,frame.y))

const ORE_ART: Array[String] = ["tin","iron","silver","coal","starstone"]

static func prop_path(kind: String, biome: String, key: String, resource_id: String="") -> String:
	var index: int = int(BIOME_INDEX.get(biome,0))
	var id: String = kind
	match kind:
		"tree":
			id = str(["pine","rift_tree","oak","pine","snow_fir","rift_tree"][index])
			if index==0 and posmod(key.hash(),4)==1:
				id = "oak"
			if index in [0,1,2] and posmod(key.hash(),7)==0:
				id = "birch"
		"rock":
			if resource_id in ORE_ART:
				return "res://assets/sprites/items/%s.png" % resource_id
			match resource_id:
				"copper": id = "copper_rock"
				"obsidian": id = "obsidian"
				"stone": id = "snow_rock" if biome=="winter" else "shore_rock"
				_: id = str(["shore_rock","violet_quartz","copper_rock","obsidian","snow_rock","violet_quartz"][index])
		"bush":
			id = str(["berry_bush","mushrooms","tide_rush","cinder_aloe","frost_heather","mushrooms"][index])
			if biome=="ruins" and posmod(key.hash(),4)==0:
				id = "marsh"
		"flowers":
			id = str(["wildflowers","mushrooms","coral_tuft","fern","wildflowers","mushrooms"][index])
	return "res://assets/sprites/tiles/ecology/%s.png" % id

static func prop_tint(kind: String,biome: String) -> Color:
	if kind=="flowers":
		match biome:
			"winter": return Color("#aebec9")
			"volcanic": return Color("#c5a88b")
	return Color.WHITE

static func prop_limits(kind: String, key: String) -> Vector2:
	var variation: float = 0.87+float(posmod(key.hash(),19))*0.012
	match kind:
		"tree": return Vector2(102,129)*variation
		"rock": return Vector2(35,29)*variation
		"bush": return Vector2(35,29)*variation
		_: return Vector2(24,18)*variation

static func enemy_height(record: Dictionary) -> float:
	return float(ENEMY_METRES.get(str(record.get("id","")),1.20))*PIXELS_PER_METRE

