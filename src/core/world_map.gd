class_name WorldMap
extends RefCounted

const HOME_PALETTE: Array[String] = ["#527d50", "#6b9459", "#c5ad76"]
const HOME_SIZE: Vector2i = Vector2i(52, 42)
const VOYAGE_SCALE: int = 7
const STREAM_SIZE: int = 24
const HABITAT_CELL: int = 8
const HABITATS: Array[String] = ["meadow","woodland","shore","wetland","cavern","ridge","waste"]
const SURFACE_CODE: Dictionary = {"grass":0,"path":1,"stone_paving":2,"boards":3,"sand":4,"water":5,
	"garden":6,"hazard":7,"footing_earth":8,"footing_stone":9,"garden_wet":10}
const CHART_MEADOW: Dictionary = {"home_island":"#a4ae81","meadow":"#a4ae81","fungal":"#a797a7",
	"ruins":"#a1af93","volcanic":"#b78d79","winter":"#c7d3d1","void":"#a397b5"}
const CHART_GROWTH: Array[Color] = [Color.TRANSPARENT,Color("#637954"),Color("#dac69f"),
	Color("#699182"),Color("#82758e"),Color("#8e8b7e"),Color("#8d6457")]
# Per-tile chances for trees, rocks, berry bushes and herbs within each habitat.
const HABITAT_GROWTH: Array[Vector4] = [
	Vector4(0.012,0.009,0.020,0.041), Vector4(0.091,0.012,0.019,0.022),
	Vector4(0.004,0.029,0.009,0.011), Vector4(0.016,0.005,0.037,0.054),
	Vector4(0.009,0.034,0.011,0.042), Vector4(0.006,0.081,0.004,0.017),
	Vector4(0.003,0.045,0.002,0.016),
]
const FOOD_PATCH_OFFSETS: Array[Vector2i] = [
	Vector2i(-6,1),Vector2i(-6,3),Vector2i(-6,4),Vector2i(-6,6),
	Vector2i(6,-1),Vector2i(6,2),Vector2i(6,3),Vector2i(6,4)
]
const GAME_TRAIL_OFFSETS: Array[Vector2i] = [
	Vector2i(-8,-3),Vector2i(9,-4),Vector2i(-9,7),Vector2i(8,6),
	Vector2i(11,2),Vector2i(-10,1),Vector2i(8,-6)
]
const TRAILS: Dictionary = {
	"meadow": Vector2(5.5,0.12), "fungal": Vector2(-5.0,1.1),
	"ruins": Vector2(6.1,2.0), "volcanic": Vector2(-6.2,2.9),
	"winter": Vector2(4.5,4.0), "void": Vector2(-5.5,5.1),
}
const FINDS: Dictionary = {
	"meadow": [["bush","berry"],["rock","copper"],["flowers","fiber"]],
	"fungal": [["flowers","seed_nightcap"],["rock","tin"],["tree","wood"]],
	"ruins": [["rock","iron"],["flowers","seed_kelp"],["rock","stone"]],
	"volcanic": [["rock","coal"],["rock","copper"],["flowers","seed_emberroot"]],
	"winter": [["tree","wood"],["flowers","seed_frostbell"],["rock","stone"]],
	"void": [["flowers","seed_starvine"],["rock","silver"],["rock","stone"]],
}

static func generate(id: String, seed: int, cycle: int, day: int, frontier: bool=false, voyage: bool=false, scale: int=1) -> Dictionary:
	var home: bool = id == ZoneManager.HOME
	var data: Dictionary = ConfigDB.entry("biomes", id)
	if not home and data.is_empty():
		return {}
	var size: Vector2i = HOME_SIZE if home else Vector2i(int(data.width), int(data.height))
	if voyage:
		var factor: int = clampi(scale,1,10)
		return _voyage(id,data,size*VOYAGE_SCALE*factor,seed,cycle,day,factor>1)
	if frontier:
		size *= 2
	var mid: int = int(size.x / 2.0)
	var middle: int = int(size.y / 2.0)
	var spawn: Vector2i = Vector2i(mid, middle + 3) if home else Vector2i(mid, size.y-7)
	var rng: RandomNumberGenerator = RngUtil.seeded(seed, id, cycle)
	var clearing: Rect2i = Rect2i(spawn-Vector2i(5,5),Vector2i(11,11)) if home and frontier else Rect2i()
	var zone: Dictionary = {
		"id": ZoneManager.HOME if home else "biome_%s_1" % id, "biome": id,
		"width": size.x, "height": size.y, "spawn": [spawn.x, spawn.y], "cycle": cycle, "generated_day": day,
		"terrain": {}, "props": {}, "buildings": {}, "occupancy": {}, "farms": {}, "portals": {},
		"enemies": {}, "projectiles": {}, "drops": {}, "visitors": {},
		"palette": HOME_PALETTE.duplicate() if home else data.tile_palette,
	}
	if frontier:
		zone.frontier = true
	var ground: Dictionary = zone.terrain
	var occupancy: Dictionary = zone.occupancy
	var feature: String = str(data.get("feature",""))
	var shore_phase: float = float(posmod(seed+cycle*41,197))*0.113
	var radius: Vector2 = Vector2(size)*0.5-Vector2.ONE*1.8
	for y: int in range(size.y):
		var axis: int = mid if home else _trail_x(id,mid,size.y,y,frontier)
		var lane_half: int = (1 if frontier else 2) if home else (2 if y<10 or y>size.y-11 else 1)
		for x: int in range(size.x):
			var tile: Vector2i = Vector2i(x,y)
			var edge: float = (Vector2(x-mid,y-middle)/radius).length_squared()
			var shoreline: float = 0.98
			if frontier and edge>0.88:
				shoreline += sin(x*0.18+y*0.091+shore_phase)*0.027+cos(y*0.21-x*0.074+shore_phase)*0.018
			var lane: bool = absi(x-axis)<=lane_half or (home and absi(y-middle)<=1)
			var route_entrance: bool = frontier and not home and lane and y>=3 and y<size.y-3
			if (edge>shoreline*shoreline and not route_entrance) or x<2 or y<2 or x>=size.x-2 or y>=size.y-2:
				ground[ZoneManager.key(tile)] = "water"
			elif lane and not clearing.has_point(tile):
				ground[ZoneManager.key(tile)] = "path"
			elif not home:
				var stripe: float = sin(x * 0.26 + y * 0.10 + cycle) * cos(y * 0.30 - x * 0.05)
				match feature:
					"canals", "islets":
						if stripe > (0.71 if feature=="canals" else 0.83) and absi(x-axis) > 3 and absi(y-middle) > 2:
							ground[ZoneManager.key(tile)] = "water"
					"lava_pockets", "spore_lanes", "drifts":
						if stripe > 0.63:
							ground[ZoneManager.key(tile)] = "hazard"
	if home:
		if frontier:
			_frontier_home(zone,mid,middle,spawn)
		else:
			_home(zone, mid, middle)
	else:
		var entry: Vector2i = spawn + Vector2i(0, 2)
		zone.portals[ZoneManager.key(entry)] = ZoneManager.HOME
		_expedition(zone,mid,spawn.y)
	var landmark_position: Vector2i = IslandLandmark.tile(zone)
	var biome_index: int = ConfigDB.rows("biomes").find(data) if not home else -1
	for y: int in range(4,size.y-4):
		for x: int in range(4,size.x-4):
			var tile: Vector2i = Vector2i(x,y)
			var key: String = ZoneManager.key(tile)
			if ground.has(key) or zone.props.has(key) or zone.portals.has(key) or occupancy.has(key) or clearing.has_point(tile) or spawn.distance_squared_to(tile)<9:
				continue
			if rng.randf() > (0.109 if home else 0.101):
				continue
			var type: String = ["tree", "rock", "bush", "flowers"][rng.randi_range(0,3)]
			var from_landmark: Vector2i = tile-landmark_position
			if type=="tree" and absi(from_landmark.x)<=3 and from_landmark.y in [1,2,3,4]:
				type = "bush"
			var item: String = {"tree":"wood","rock":"stone","bush":"berry","flowers":"fiber"}[type]
			if not home and type == "rock":
				item = _ore(data.ore_weights, rng)
			if not home and type == "flowers" and rng.randf() < 0.27:
				item = str(["seed_wheat","seed_nightcap","seed_kelp","seed_emberroot","seed_frostbell","seed_starvine"][biome_index])
			zone.props[key] = {"id":item,"kind":type,"hp": 3 if type == "tree" else (2 if type=="rock" else 1), "shake":0.0}
	return zone

static func _voyage(id: String,data: Dictionary,size: Vector2i,seed: int,cycle: int,day: int,wide: bool) -> Dictionary:
	var home: bool = id==ZoneManager.HOME
	var mid: int = size.x/2
	var zone: Dictionary = {
		"id":ZoneManager.HOME if home else "biome_%s_1" % id,"biome":id,"width":size.x,"height":size.y,
		"cycle":cycle,"generated_day":day,"frontier":true,"voyage":true,
		"terrain":{},"props":{},"buildings":{},"occupancy":{},"farms":{},"portals":{},
		"enemies":{},"projectiles":{},"drops":{},"visitors":{},
		"palette":HOME_PALETTE.duplicate() if home else data.tile_palette,
	}
	var coast: FastNoiseLite = FastNoiseLite.new()
	coast.seed = int(posmod(seed+id.hash()*31+997*cycle,2147483647))
	coast.frequency = 0.028
	var rng: RandomNumberGenerator = RngUtil.seeded(seed,id,cycle)
	if wide:
		zone.wide = {"seed":int(posmod(seed+id.hash()*31+997*cycle,2147483647)),"feature":str(data.get("feature",""))}
		zone.prop_changes = {}
	else:
		_voyage_ground(zone,size,coast,data)
	var shore: int = size.y-3
	while shore>size.y*0.6 and surface(zone,Vector2i(mid,shore))=="water":
		shore -= 1
	var quay: Vector2i = Vector2i(mid,mini(shore+3,size.y-3))
	var spawn: Vector2i = Vector2i(mid,shore-(25 if home else 5))
	zone.spawn = [spawn.x,spawn.y]
	zone.harbor = [quay.x,quay.y]
	zone.portals[ZoneManager.key(quay)] = "meadow" if home else ZoneManager.HOME
	var road_end: int = roundi(size.y*0.15)
	if wide:
		zone.wide.road = [road_end,shore]
	else:
		_voyage_road(zone,mid,road_end,shore,home)
	_voyage_quay(zone,quay,shore)
	var clearing: Rect2i = Rect2i()
	if home:
		clearing = Rect2i(spawn-Vector2i(5,5),Vector2i(11,11))
		for y: int in range(clearing.position.y,clearing.end.y):
			for x: int in range(clearing.position.x,clearing.end.x):
				var patch: String = ZoneManager.key(Vector2i(x,y))
				if wide:
					zone.terrain[patch] = "grass"
				else:
					zone.terrain.erase(patch)
		zone.visitor_entry = [spawn.x,spawn.y+7]
		var signal_cell: Vector2i = Vector2i(mid-9,shore-8)
		zone.landmark = [signal_cell.x,signal_cell.y]
		_voyage_landmark(zone,signal_cell,mid)
		_camp_sites(zone,spawn)
	else:
		var lair: Vector2i = Vector2i(mid,road_end+4)
		zone.boss_lair = [lair.x,lair.y]
		_voyage_plaza(zone,Rect2i(lair-Vector2i(7,5),Vector2i(15,12)),"stone_paving" if id=="ruins" else "path")
		_spur(zone,lair.x,_voyage_axis(mid,lair.y,size.y),lair.y)
		var monument: Vector2i = Vector2i(mid+roundi(size.x*0.19),roundi(size.y*0.55))
		zone.landmark = [monument.x,monument.y]
		var approach: Array[Vector2i] = _voyage_landmark(zone,monument,_voyage_axis(mid,monument.y+2,size.y))
		_landmark_finds(zone,monument,approach,1)
		for branch: Vector2 in [Vector2(0.32,-0.21),Vector2(0.69,-0.23),Vector2(0.78,0.16)]:
			var endpoint: Vector2i = Vector2i(mid+roundi(size.x*branch.y),roundi(size.y*branch.x))
			var trail: Array[Vector2i] = _spur(zone,_voyage_axis(mid,endpoint.y,size.y),endpoint.x,endpoint.y)
			_landmark_finds(zone,endpoint+Vector2i(0,-2),trail,signi(roundi(branch.y*100)))
	if wide:
		zone.base_props = zone.props.duplicate(true)
		stream(zone,[ZoneManager.center(spawn)])
	else:
		_voyage_habitats(zone,size,coast)
		_voyage_resources(zone,data,size,rng,spawn,clearing)
		_pack_voyage_surface(zone,size)
	return zone

static func surface(zone: Dictionary,tile: Vector2i) -> String:
	if tile.x<0 or tile.y<0 or tile.x>=int(zone.width) or tile.y>=int(zone.height):
		return "water"
	var key: String = ZoneManager.key(tile)
	if zone.terrain.has(key):
		return str(zone.terrain[key])
	var wide: Dictionary = zone.get("wide",{})
	if wide.is_empty():
		return "grass"
	var half: Vector2 = Vector2(float(zone.width),float(zone.height))*0.5
	var unit: Vector2 = (Vector2(tile)-half)/half
	var phase: float = float(int(wide.seed)%1024)*0.027
	var coast: float = 0.92+0.037*sin(tile.x*0.035+tile.y*0.018+phase)+0.026*cos(tile.y*0.047-phase*1.4)
	var edge: float = unit.length_squared()
	var floor: String = "grass"
	if edge>coast:
		floor = "water"
	elif edge>coast-0.038:
		floor = "sand"
	else:
		var pattern: float = sin(tile.x*0.051+phase)*cos(tile.y*0.063-phase)+0.23*sin(tile.x*0.109+tile.y*0.091)
		var feature: String = str(wide.feature)
		if feature in ["canals","islets"] and absf(unit.y)<0.78 and absf(unit.x-0.51-0.13*sin(tile.y*0.018+phase))<0.012:
			floor = "water"
		elif feature in ["lava_pockets","spore_lanes","drifts"] and pattern>0.8:
			floor = "hazard"
	var road: Array = wide.get("road",[])
	if road.size()==2 and tile.y>=int(road[0]) and tile.y<=int(road[1]):
		var axis: int = voyage_road_x(zone,tile.y)
		var prior: int = voyage_road_x(zone,tile.y-1)
		if tile.x>=mini(axis,prior)-1 and tile.x<=maxi(axis,prior)+1:
			return "boards" if floor=="water" else ("stone_paving" if zone.biome=="ruins" else "path")
	return floor

static func voyage_road_x(zone: Dictionary,y: int) -> int:
	var mid: int = int(zone.width)/2
	return mid if zone.id==ZoneManager.HOME else _voyage_axis(mid,y,int(zone.height))

static func refresh_chart(zone: Dictionary) -> void:
	zone.terrain_revision = int(zone.get("terrain_revision",0))+1
	if zone.get("voyage",false) and not zone.has("wide"):
		_pack_voyage_surface(zone,Vector2i(int(zone.width),int(zone.height)))

static func array_point(raw: Array) -> Vector2:
	if raw.size()!=2 or not (raw[0] is int or raw[0] is float) or not (raw[1] is int or raw[1] is float):
		return Vector2.INF
	return Vector2(float(raw[0]),float(raw[1]))

static func stream(zone: Dictionary,points: Array[Vector2]) -> void:
	if not zone.has("wide"):
		return
	var wanted: Dictionary = {}
	for position: Vector2 in points:
		var tile: Vector2i = ZoneManager.tile_at(position)
		var cell: Vector2i = Vector2i(floori(float(tile.x)/STREAM_SIZE),floori(float(tile.y)/STREAM_SIZE))
		for y: int in range(-1,2):
			for x: int in range(-1,2):
				var chunk: Vector2i = cell+Vector2i(x,y)
				if chunk.x>=0 and chunk.y>=0 and chunk.x*STREAM_SIZE<int(zone.width) and chunk.y*STREAM_SIZE<int(zone.height):
					wanted[ZoneManager.key(chunk)] = chunk
	var loaded: Dictionary = zone.get("stream_chunks",{})
	if loaded.size()==wanted.size() and wanted.keys().all(func(key: String)->bool: return loaded.has(key)):
		return
	for key: String in loaded.keys():
		if wanted.has(key):
			continue
		for tile: String in loaded[key]:
			zone.props.erase(tile)
		loaded.erase(key)
	var biome: Dictionary = ConfigDB.entry("biomes",zone.biome)
	for key: String in wanted:
		if not loaded.has(key):
			loaded[key] = _stream_chunk(zone,wanted[key],biome)
	zone.stream_chunks = loaded

static func remember_prop(zone: Dictionary,key: String,row: Dictionary) -> void:
	if zone.has("wide"):
		zone.prop_changes[key] = row.duplicate(true)

static func _stream_chunk(zone: Dictionary,chunk: Vector2i,biome: Dictionary) -> Array[String]:
	var rng: RandomNumberGenerator = RngUtil.seeded(int(zone.wide.seed),"landscape:"+ZoneManager.key(chunk))
	var at: Vector2i = chunk*STREAM_SIZE
	var keys: Array[String] = []
	var base: Dictionary = zone.base_props
	var changed: Dictionary = zone.prop_changes
	var town: Dictionary = zone.get("town_reserved",{})
	var spawn: Vector2i = Vector2i(int(zone.spawn[0]),int(zone.spawn[1]))
	for y: int in range(at.y,mini(at.y+STREAM_SIZE,int(zone.height))):
		for x: int in range(at.x,mini(at.x+STREAM_SIZE,int(zone.width))):
			var tile: Vector2i = Vector2i(x,y)
			var key: String = ZoneManager.key(tile)
			var pick: float = rng.randf()
			var row: Dictionary = changed.get(key,base.get(key,{}))
			if not changed.has(key) and row.is_empty() and (zone.id!=ZoneManager.HOME or maxi(absi(x-spawn.x),absi(y-spawn.y))>5) and not town.has(key):
				var floor: String = surface(zone,tile)
				if floor in ["grass","sand"]:
					row = _stream_resource(zone,tile,floor,biome,pick)
			if not row.is_empty() and not zone.occupancy.has(key) and not zone.farms.has(key) and not town.has(key):
				zone.props[key] = row.duplicate(true)
				keys.append(key)
	return keys

static func _stream_resource(zone: Dictionary,tile: Vector2i,floor: String,biome: Dictionary,pick: float) -> Dictionary:
	var type: int = _wide_habitat(zone,tile,floor)
	var growth: Vector4 = HABITAT_GROWTH[type]
	if pick>=growth.x+growth.y+growth.z+growth.w:
		return {}
	var role: int = 0 if pick<growth.x else (1 if pick<growth.x+growth.y else (2 if pick<growth.x+growth.y+growth.z else 3))
	var kinds: Array[String] = ["tree","rock","bush","flowers"]
	var items: Array[String] = ["wood","stone","berry","fiber"]
	var item: String = items[role]
	if role==1 and not biome.is_empty():
		var fold: Vector2i = (tile+Vector2i(roundi(sin(tile.y*0.13)*5.0),0))/18
		item = _ore(biome.ore_weights,RngUtil.seeded(int(zone.wide.seed),"vein:"+ZoneManager.key(fold)))
	elif role==3 and not biome.is_empty() and posmod(tile.x*71+tile.y*37+int(zone.wide.seed),19)<5:
		item = str({"meadow":"seed_wheat","fungal":"seed_nightcap","ruins":"seed_kelp","volcanic":"seed_emberroot","winter":"seed_frostbell","void":"seed_starvine"}.get(zone.biome,"fiber"))
	return {"kind":kinds[role],"id":item,"hp":[3,2,1,1][role],"shake":0.0}

static func _wide_habitat(zone: Dictionary,tile: Vector2i,floor: String) -> int:
	if floor in ["sand","water"]:
		return 2
	if floor=="hazard":
		return 6
	var phase: float = float(int(zone.wide.seed)%1024)*0.027
	var x: float = tile.x
	var y: float = tile.y
	var ridge: float = x*.024+y*.011+1.8*sin(x*.006-y*.013+phase)
	var basin: float = y*.022-x*.013+2.0*cos(x*.009+y*.004-phase)
	var grade: float = .54*sin(ridge+phase)+.32*cos(basin-phase)+.22*sin(x*.005+y*.009+phase*.6)
	if grade>0.53:
		return 5
	if grade< -0.45:
		return 4 if zone.biome in ["fungal","void"] else 3
	return 1 if grade>0.05 else 0

static func _voyage_ground(zone: Dictionary,size: Vector2i,noise: FastNoiseLite,data: Dictionary) -> void:
	var ground: Dictionary = zone.terrain
	var midpoint: Vector2 = Vector2(size)*0.5
	var biome: String = zone.biome
	var feature: String = str(data.get("feature",""))
	for y: int in range(size.y):
		var latitude: float = (float(y)-midpoint.y)/midpoint.y
		var channel: float = midpoint.x*0.65+sin(y*0.023)*midpoint.x*0.23
		for x: int in range(size.x):
			var longitude: float = (float(x)-midpoint.x)/midpoint.x
			var edge: float = longitude*longitude+latitude*latitude
			var shore: float = noise.get_noise_2d(x,y)*0.14 if edge>0.68 else 0.0
			var tile: Vector2i = Vector2i(x,y)
			var surface: String = ""
			if x<2 or y<2 or x>=size.x-2 or y>=size.y-2 or edge>0.92+shore:
				surface = "water"
			elif edge>0.855+shore and biome in [ZoneManager.HOME,"meadow","ruins","void"]:
				surface = "sand"
			elif feature in ["canals","islets"] and absf(float(x)-channel)<(3.5 if feature=="canals" else 5.0) and absf(latitude)<0.84:
				surface = "water"
			elif feature in ["lava_pockets","spore_lanes","drifts"] and absf(latitude)<0.81 and noise.get_noise_2d(x*0.50+420,y*0.62-117)>0.27:
				surface = "hazard"
			elif biome==ZoneManager.HOME and Vector2((longitude+0.43)/0.125,(latitude-0.10)/0.22).length_squared()<0.8:
				surface = "water"
			if not surface.is_empty():
				ground[ZoneManager.key(tile)] = surface

static func _voyage_axis(mid: int,y: int,height: int) -> int:
	var progress: float = float(y)/float(height)
	var latitude: float = 1.0-smoothstep(0.70,0.82,progress)
	var curves: float = sin(progress*TAU*1.6)*sin(progress*PI)*0.17*latitude
	return mid+roundi(float(mid)*curves)

static func _voyage_road(zone: Dictionary,mid: int,start: int,finish: int,home: bool) -> void:
	var last: int = mid
	var surface: String = "stone_paving" if zone.biome=="ruins" else "path"
	for y: int in range(start,finish+1):
		var x: int = mid if home else _voyage_axis(mid,y,int(zone.height))
		_voyage_plaza(zone,Rect2i(mini(x,last)-1,y,absi(x-last)+3,1),surface)
		last = x
	if home:
		for row: float in [0.34,0.59,0.76]:
			var y: int = roundi(float(zone.height)*row)
			_spur(zone,mid-roundi(float(zone.width)*0.26),mid+roundi(float(zone.width)*0.26),y)

static func _voyage_quay(zone: Dictionary,quay: Vector2i,shore: int) -> void:
	var dock: Dictionary = {}
	for span: Rect2i in [Rect2i(Vector2i(quay.x-1,shore-2),Vector2i(3,quay.y-shore+3)),Rect2i(quay-Vector2i(3,0),Vector2i(7,1))]:
		for y: int in range(span.position.y,span.end.y):
			for x: int in range(span.position.x,span.end.x):
				dock[ZoneManager.key(Vector2i(x,y))] = true
	for key: String in dock:
		zone.terrain[key] = "boards"
	zone.dock_tiles = dock
	var anchor: Vector2i = _skiff_berth(zone,quay)
	zone.anchorage = [anchor.x,anchor.y]

static func _skiff_berth(zone: Dictionary,quay: Vector2i) -> Vector2i:
	for depth: int in range(quay.y+1,int(zone.height)):
		for direction: int in [1,-1]:
			var x: int = quay.x+4*direction
			var open_water: bool = true
			for hull: int in range(x-2,x+3):
				if surface(zone,Vector2i(hull,depth))!="water":
					open_water = false
					break
			if open_water:
				return Vector2i(x,depth)
	return Vector2i(quay.x+4,int(zone.height)-1)

static func _voyage_plaza(zone: Dictionary,area: Rect2i,finish: String) -> void:
	for y: int in range(area.position.y,area.end.y):
		for x: int in range(area.position.x,area.end.x):
			var key: String = ZoneManager.key(Vector2i(x,y))
			zone.terrain[key] = "boards" if surface(zone,Vector2i(x,y))=="water" else finish

static func _voyage_landmark(zone: Dictionary,at: Vector2i,junction: int) -> Array[Vector2i]:
	var approach: Array[Vector2i] = _spur(zone,junction,at.x,at.y+2)
	_voyage_plaza(zone,Rect2i(at-Vector2i(1,0),Vector2i(3,1)),"footing_stone")
	_voyage_plaza(zone,Rect2i(at+Vector2i.DOWN,Vector2i.ONE),"path")
	return approach

static func _voyage_habitats(zone: Dictionary,size: Vector2i,noise: FastNoiseLite) -> void:
	var cells: Vector2i = Vector2i(ceili(float(size.x)/HABITAT_CELL),ceili(float(size.y)/HABITAT_CELL))
	var grades: PackedByteArray = PackedByteArray()
	grades.resize(cells.x*cells.y)
	for y: int in range(cells.y):
		for x: int in range(cells.x):
			var at: Vector2i = Vector2i(x,y)*HABITAT_CELL+Vector2i(4,4)
			var shore: bool = zone.terrain.get(ZoneManager.key(at),"grass") in ["water","sand"]
			var moisture: float = noise.get_noise_2d(at.x+949,at.y+289)
			var height: float = noise.get_noise_2d(at.x*0.52-289,at.y*0.52+337)
			var type: int = 0
			if shore:
				type = 2
			elif height>0.18:
				type = 5
			elif zone.biome in ["volcanic","void"] and moisture<0.09:
				type = 6
			elif zone.biome in ["fungal","volcanic","void"] and height<0.04:
				type = 4
			elif moisture>0.22 and zone.biome!="winter":
				type = 3
			elif height<0.01 or moisture>0.04:
				type = 1
			grades[y*cells.x+x] = 48+type
	zone.habitat_grid = grades.get_string_from_ascii()
	zone.habitat_stride = cells.x

static func _voyage_resources(zone: Dictionary,data: Dictionary,size: Vector2i,rng: RandomNumberGenerator,spawn: Vector2i,clearing: Rect2i) -> void:
	var strata: Dictionary = {}
	var kind_names: Array[String] = ["tree","rock","bush","flowers"]
	var resources: Array[String] = ["wood","stone","berry","fiber"]
	var grid: String = zone.habitat_grid
	var stride: int = zone.habitat_stride
	var landmark: Vector2i = IslandLandmark.tile(zone)
	var ocean: bool = zone.biome!=ZoneManager.HOME
	var seed_by_biome: Dictionary = {"meadow":"seed_wheat","fungal":"seed_nightcap","ruins":"seed_kelp",
		"volcanic":"seed_emberroot","winter":"seed_frostbell","void":"seed_starvine"}
	for y: int in range(3,size.y-3):
		for x: int in range(3,size.x-3):
			var at: Vector2i = Vector2i(x,y)
			if clearing.has_point(at) or spawn.distance_squared_to(at)<16:
				continue
			var index: int = (y/HABITAT_CELL)*stride+x/HABITAT_CELL
			var growth: Vector4 = HABITAT_GROWTH[grid.unicode_at(index)-48]
			var roll: float = rng.randf()
			if roll>=growth.x+growth.y+growth.z+growth.w:
				continue
			var key: String = ZoneManager.key(at)
			if zone.terrain.get(key,"grass") not in ["grass","sand"] or zone.props.has(key):
				continue
			var role: int = 0 if roll<growth.x else (1 if roll<growth.x+growth.y else (2 if roll<growth.x+growth.y+growth.z else 3))
			if role==0 and absi(x-landmark.x)<=3 and y>=landmark.y and y<=landmark.y+5:
				role = 2
			var resource: String = resources[role]
			if role==1 and ocean:
				var stratum: Vector2i = Vector2i(floori((float(x)+sin(float(y)*0.14)*5.0)/18.0),floori((float(y)+cos(float(x)*0.12)*5.0)/18.0))
				if not strata.has(stratum):
					strata[stratum] = _ore(data.ore_weights,rng)
				resource = str(strata[stratum])
			elif role==3 and ocean and rng.randf()<0.26:
				resource = seed_by_biome[zone.biome]
			zone.props[key] = {"kind":kind_names[role],"id":resource,"hp":[3,2,1,1][role],"shake":0.0}

static func _pack_voyage_surface(zone: Dictionary,size: Vector2i) -> void:
	var stride: int = size.x+2
	var flat: PackedByteArray = PackedByteArray()
	flat.resize(stride*(size.y+2))
	flat.fill(SURFACE_CODE.water)
	for y: int in range(1,size.y+1):
		for x: int in range(1,size.x+1):
			flat[y*stride+x] = SURFACE_CODE.grass
	for key: String in zone.terrain:
		var tile: Vector2i = ZoneManager.unkey(key)
		flat[(tile.y+1)*stride+tile.x+1] = SURFACE_CODE.get(zone.terrain[key],0)
	var regions: PackedByteArray = PackedByteArray()
	regions.resize((size.x+1)*(size.y+1)*4)
	var chart_palette: Array[int] = _voyage_chart_palette(str(zone.biome))
	var chart: PackedByteArray = _voyage_chart_pigments(zone,size,chart_palette)
	for y: int in range(size.y+1):
		for x: int in range(size.x+1):
			var top: int = y*stride+x
			var index: int = (y*(size.x+1)+x)*4
			regions[index] = flat[top]
			regions[index+1] = flat[top+1]
			regions[index+2] = flat[top+stride]
			regions[index+3] = flat[top+stride+1]
			if x>=size.x or y>=size.y:
				continue
			var chart_index: int = (y*size.x+x)*4
			var cell: int = flat[top+stride+1]
			if cell!=0:
				var pigment: int = chart_palette[cell]
				chart[chart_index] = (pigment>>24)&255
				chart[chart_index+1] = (pigment>>16)&255
				chart[chart_index+2] = (pigment>>8)&255
				chart[chart_index+3] = pigment&255
	zone.voyage_surface = Marshalls.raw_to_base64(regions.compress(FileAccess.COMPRESSION_DEFLATE))
	zone.voyage_chart = Marshalls.raw_to_base64(chart.compress(FileAccess.COMPRESSION_DEFLATE))

static func _voyage_chart_palette(biome: String) -> Array[int]:
	var meadow: Color = Color(str(CHART_MEADOW[biome]))
	var colors: Array[int] = [meadow.to_rgba32(),0xd5bc8cff,0xb9ae93ff,0x9a7a5fff,0xd5c19bff,0x00000000,0xad8566ff]
	# Ground pigments occupy 0–10. Sparse grass uses the habitat colors above 10.
	colors.append_array([0xb47d68ff,0xd5bc8cff,0xb9ae93ff,0xad8566ff])
	for growth: Color in CHART_GROWTH:
		colors.append(meadow.lerp(growth,0.29 if growth.a>0.0 else 0.0).to_rgba32())
	return colors

static func _voyage_chart_pigments(zone: Dictionary,size: Vector2i,palette: Array[int]) -> PackedByteArray:
	var habitats: String = zone.habitat_grid
	var width: int = zone.habitat_stride
	var height: int = ceili(float(size.y)/HABITAT_CELL)
	var pigments: PackedByteArray = PackedByteArray()
	pigments.resize(width*height*4)
	for index: int in range(habitats.length()):
		var type: int = habitats.unicode_at(index)-48
		var pigment: int = palette[SURFACE_CODE.size()+type]
		pigments[index*4] = (pigment>>24)&255
		pigments[index*4+1] = (pigment>>16)&255
		pigments[index*4+2] = (pigment>>8)&255
		pigments[index*4+3] = pigment&255
	var wash: Image = Image.create_from_data(width,height,false,Image.FORMAT_RGBA8,pigments)
	wash.resize(size.x,size.y,Image.INTERPOLATE_BILINEAR)
	return wash.get_data()

static func harbor_tile(zone: Dictionary) -> Vector2i:
	var at: Array = zone.get("harbor",[])
	return Vector2i(int(at[0]),int(at[1])) if at.size()==2 else Vector2i(-1,-1)

static func register_legacy_harbor(zone: Dictionary) -> void:
	if harbor_tile(zone).x>=0 and zone.has("anchorage"):
		return
	var occupied: Dictionary = {}
	for building: Dictionary in zone.buildings.values():
		occupied[ZoneManager.key(ZoneManager.tile_at(IslandPlayer.point(building)))] = true
	var spawn: Vector2i = ZoneManager.tile_at(spawn_point(zone))
	var landmark: Vector2i = IslandLandmark.tile(zone)
	var prefer: int = landmark.x if zone.id==ZoneManager.HOME and landmark.x>=0 else spawn.x
	var shore_start: int = int(zone.height)-5
	for shift: int in range(int(zone.width)):
		var x: int = prefer+((shift+1)/2)*(1 if shift%2==0 else -1)
		if x<5 or x>=int(zone.width)-5:
			continue
		var y: int = int(zone.height)-3
		while y>int(zone.height)/2 and zone.terrain.get(ZoneManager.key(Vector2i(x,y)),"grass")=="water":
			y -= 1
		if y>shore_start:
			continue
		var coast: Vector2i = Vector2i(x,y)
		var dock: Dictionary = _legacy_dock_space(zone,coast,occupied)
		if dock.is_empty():
			continue
		for key: String in dock:
			zone.terrain[key] = "boards"
		var quay: Vector2i = coast+Vector2i(0,2)
		var berth: Vector2i = _skiff_berth(zone,quay)
		zone.harbor = [quay.x,quay.y]
		zone.anchorage = [berth.x,berth.y]
		zone.dock_tiles = dock
		zone.portals = {ZoneManager.key(quay): "meadow" if zone.id==ZoneManager.HOME else ZoneManager.HOME}
		return

static func _legacy_dock_space(zone: Dictionary,coast: Vector2i,occupied: Dictionary) -> Dictionary:
	if not walkable(zone,ZoneManager.center(coast-Vector2i(0,2))):
		return {}
	var boards: Dictionary = {}
	for y: int in range(coast.y-1,coast.y+3):
		for x: int in range(coast.x-1,coast.x+2):
			var tile: Vector2i = Vector2i(x,y)
			var key: String = ZoneManager.key(tile)
			if zone.props.has(key) or zone.farms.has(key) or occupied.has(key) or zone.occupancy.has(key) or IslandLandmark.reserves(zone,tile):
				return {}
			boards[key] = true
	return boards

static func boss_tile(zone: Dictionary) -> Vector2i:
	var at: Array = zone.get("boss_lair",[])
	return Vector2i(int(at[0]),int(at[1])) if at.size()==2 else Vector2i(int(zone.width)/2,5)

static func habitat(zone: Dictionary,tile: Vector2i) -> String:
	var ground: String = surface(zone,tile)
	if zone.has("wide"):
		return HABITATS[_wide_habitat(zone,tile,ground)]
	if ground in ["water","sand"]:
		return "shore"
	if ground=="hazard":
		return "waste"
	var data: String = zone.get("habitat_grid","")
	if not data.is_empty() and tile.x>=0 and tile.y>=0 and tile.x<int(zone.width) and tile.y<int(zone.height):
		var index: int = (tile.y/HABITAT_CELL)*int(zone.habitat_stride)+tile.x/HABITAT_CELL
		return HABITATS[clampi(data.unicode_at(index)-48,0,HABITATS.size()-1)]
	match str(zone.biome):
		"fungal": return "cavern"
		"ruins": return "wetland"
		"volcanic","void": return "waste"
	return "meadow"

static func _trail_x(id: String,mid: int,height: int,y: int,frontier: bool=false) -> int:
	var profile: Vector2 = TRAILS[id]
	var progress: float = clampf(float(y-7)/float(height-15),0.0,1.0)
	var sweep: float = profile.x*(1.8 if frontier else 1.0)
	return mid+roundi(sweep*sin(progress*PI)*sin(progress*TAU+profile.y))

static func _expedition(zone: Dictionary,mid: int,spawn_y: int) -> void:
	var biome: String = zone.biome
	var frontier: bool = zone.get("frontier",false)
	var level: int = roundi(float(zone.height)*0.54)
	var axis: int = _trail_x(biome,mid,int(zone.height),level+2,frontier)
	var side: int = 1 if axis<=mid else -1
	var point := Vector2i(mid+side*(19 if frontier else 11),level)
	zone.landmark = [point.x,point.y]
	# The center road remains connected to the return gate even when its shore is narrow.
	for y: int in range(spawn_y,spawn_y+3):
		zone.terrain[ZoneManager.key(Vector2i(mid,y))] = "path"
	# Give the northern approach an open arena with a wider middle and a narrowed entrance.
	for y: int in range(3,11):
		var half: int = 4 if y in [3,4,9,10] else 6
		for x: int in range(mid-half,mid+half+1):
			var key: String = ZoneManager.key(Vector2i(x,y))
			if zone.terrain.get(key,"grass")!="water":
				zone.terrain[key] = "stone_paving" if biome=="ruins" else "path"
	var approach: Array[Vector2i] = _spur(zone,axis,point.x,level+2)
	for offset: Vector2i in [Vector2i(-1,0),Vector2i.ZERO,Vector2i(1,0),Vector2i(0,1)]:
		zone.terrain[ZoneManager.key(point+offset)] = "footing_stone" if offset.y==0 else "path"
	_landmark_finds(zone,point,approach,side)
	if frontier:
		for branch: Vector2 in [Vector2(0.32,-side),Vector2(0.73,side)]:
			var y: int = roundi(float(zone.height)*branch.x)
			var junction: int = _trail_x(biome,mid,int(zone.height),y,true)
			var end: int = mid+int(branch.y)*roundi(float(zone.width)*0.24)
			_landmark_finds(zone,Vector2i(end,y-2),_spur(zone,junction,end,y),int(branch.y))

static func _spur(zone: Dictionary,start: int,end: int,y: int) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var finish: String = "stone_paving" if zone.biome=="ruins" else "path"
	for x: int in range(mini(start,end),maxi(start,end)+1):
		var tile: Vector2i = Vector2i(x,y)
		var key: String = ZoneManager.key(tile)
		zone.terrain[key] = "boards" if surface(zone,tile)=="water" else finish
		route.append(tile)
	return route

static func _landmark_finds(zone: Dictionary,point: Vector2i,approach: Array[Vector2i],side: int) -> void:
	var biome: String = zone.biome
	var resources: Array = FINDS[biome]
	var preferred: Array[Vector2i] = [point+Vector2i(-3,3),point+Vector2i(3,1),point+Vector2i(-side*6,3)]
	var candidates: Array[Vector2i] = []
	for route: Vector2i in approach:
		for direction: Vector2i in [Vector2i.UP,Vector2i.DOWN]:
			var cell: Vector2i = route+direction
			var key: String = ZoneManager.key(cell)
			if surface(zone,cell)=="grass" and not zone.props.has(key):
				candidates.append(cell)
	# Dry pockets beside the main trail can supply nodes if a water crossing uses most of the spur.
	for offset: int in range(-6,7):
		var y: int = point.y+offset
		var axis: int = _trail_x(biome,int(zone.width/2.0),int(zone.height),y,zone.get("frontier",false))
		for direction: int in [-1,1]:
			var cell := Vector2i(axis+direction*2,y)
			var key: String = ZoneManager.key(cell)
			if surface(zone,cell)=="grass" and not zone.props.has(key) and not candidates.has(cell):
				candidates.append(cell)
	for index: int in range(resources.size()):
		var kind: String = resources[index][0]
		var desired: Vector2i = preferred[index]
		candidates.sort_custom(func(a: Vector2i,b: Vector2i) -> bool: return a.distance_squared_to(desired)<b.distance_squared_to(desired))
		if candidates.is_empty():
			continue
		var selected: Vector2i = candidates.pop_front()
		var key: String = ZoneManager.key(selected)
		zone.props[key] = {"kind":kind,"id":resources[index][1],"hp":{"tree":3,"rock":2,"flowers":1,"bush":1}[kind],"shake":0.0}

static func _frontier_home(zone: Dictionary,mid: int,middle: int,spawn: Vector2i) -> void:
	var gate_row: int = middle-roundi(float(middle)*0.55)
	var biomes: Array = ConfigDB.rows("biomes")
	for index: int in range(biomes.size()):
		var gate: Vector2i = Vector2i(mid-15+index*6,gate_row)
		zone.portals[ZoneManager.key(gate)] = biomes[index].id
		_pave(zone,Rect2i(gate,Vector2i(1,6)),"path")
	_spur(zone,mid-15,mid+15,gate_row+5)
	var beacon: Vector2i = Vector2i(mid-10,int(zone.height)-13)
	zone.landmark = [beacon.x,beacon.y]
	_pave(zone,Rect2i(beacon+Vector2i(-1,0),Vector2i(3,1)),"footing_stone")
	_pave(zone,Rect2i(beacon+Vector2i(0,1),Vector2i(1,2)),"path")
	_spur(zone,beacon.x,mid,beacon.y+2)
	zone.visitor_entry = [mid,middle+10]
	_camp_sites(zone,spawn)

static func _camp_sites(zone: Dictionary,spawn: Vector2i) -> void:
	for patch: Array in [
		["tree","wood",3,[Vector2i(-7,-4),Vector2i(-8,-1),Vector2i(7,3),Vector2i(8,5)]],
		["rock","stone",2,[Vector2i(7,-4),Vector2i(8,-2),Vector2i(-7,3),Vector2i(-8,5)]],
		["flowers","fiber",1,[Vector2i(6,-5),Vector2i(6,5),Vector2i(-6,-4),Vector2i(-6,5)]],
	]:
		for offset: Vector2i in patch[3]:
			var tile: Vector2i = spawn+offset
			if zone.has("wide"):
				zone.terrain[ZoneManager.key(tile)] = "grass"
			else:
				zone.terrain.erase(ZoneManager.key(tile))
			zone.props[ZoneManager.key(tile)] = {"kind":patch[0],"id":patch[1],"hp":patch[2],"shake":0.0}
	_refresh_food_patches(zone,spawn)

static func _refresh_food_patches(zone: Dictionary,spawn: Vector2i) -> void:
	var sites: Array[String] = []
	for offset: Vector2i in FOOD_PATCH_OFFSETS:
		var tile: Vector2i = spawn+offset
		var key: String = ZoneManager.key(tile)
		var soil: String = surface(zone,tile)
		if soil not in ["grass","garden"] or zone.portals.has(key) or IslandLandmark.reserves(zone,tile):
			continue
		var existing: Dictionary = zone.props.get(key,{})
		if not existing.is_empty() and existing.get("id","")!="berry":
			continue
		sites.append(key)
		if zone.farms.has(key) or not Construction.at(zone,tile,true).is_empty():
			continue
		zone.props[key] = {"kind":"bush","id":"berry","hp":1,"shake":0.0,"food_patch":true}
		if zone.has("base_props"):
			remember_prop(zone,key,zone.props[key])
	zone.berry_sites = sites

static func renew_home_food(home: Dictionary,day: int) -> Array[Vector2]:
	var trails: Array[Vector2] = []
	if not bool(home.get("frontier",false) or home.get("purposeful_life",false)) or int(home.get("wild_food_day",0))>=day:
		return trails
	home.wild_food_day = day
	var spawn: Vector2i = ZoneManager.tile_at(spawn_point(home))
	_refresh_food_patches(home,spawn)
	var hunters: int = 0
	var occupants: Array[Vector2] = []
	for animal: Dictionary in home.enemies.values():
		if animal.get("wild_game",false):
			hunters += 1
			occupants.append(IslandPlayer.point(animal))
	for offset: Vector2i in GAME_TRAIL_OFFSETS:
		if hunters>=3:
			break
		var point: Vector2 = ZoneManager.center(spawn+offset)
		if not walkable(home,point) or occupants.any(func(other: Vector2) -> bool: return other.distance_squared_to(point)<80.0*80.0):
			continue
		occupants.append(point)
		trails.append(point)
		hunters += 1
	return trails

static func _home(zone: Dictionary, mid: int, middle: int) -> void:
	_pave(zone,Rect2i(mid-3,middle-6,7,12),"stone_paving")
	_pave(zone,Rect2i(mid+4,middle-4,8,6),"stone_paving")
	_pave(zone,Rect2i(mid-10,middle-3,7,6),"boards")
	_pave(zone,Rect2i(mid-6,middle+3,5,4),"boards")
	_pave(zone,Rect2i(mid+11,middle,5,5),"path")
	_pave(zone,Rect2i(mid+1,middle+4,8,5),"path")
	_pave(zone,Rect2i(mid-2,middle+9,5,4),"sand")
	_pave(zone,Rect2i(mid-7,middle+11,3,1),"footing_stone")
	_pave(zone,Rect2i(mid-6,middle+12,5,1),"path")
	zone.landmark = [mid-6,middle+11]
	var ids: Array = ConfigDB.rows("biomes")
	for i: int in range(ids.size()):
		var gate: Vector2i = Vector2i(mid-10+i*4,middle-9)
		zone.portals[ZoneManager.key(gate)] = ids[i].id
		for y: int in range(gate.y, middle-4):
			zone.terrain[ZoneManager.key(Vector2i(gate.x,y))] = "path"
	for entry: Array in [
		["noticeboard",Vector2i(mid,middle-2)], ["workbench",Vector2i(mid-6,middle-2)],
		["anvil",Vector2i(mid-9,middle-2)], ["furnace",Vector2i(mid-9,middle+1)],
		["cooking_pot",Vector2i(mid-6,middle+1)], ["shelf",Vector2i(mid+5,middle-2)],
		["shelf_stone",Vector2i(mid+7,middle-2)], ["counter",Vector2i(mid+9,middle-2)],
		["stock_chest",Vector2i(mid+7,middle)], ["bed",Vector2i(mid-3,middle+3)],
		["lantern",Vector2i(mid-3,middle+2)], ["daisy",Vector2i(mid+3,middle+3)],
		["market_sign",Vector2i(mid+5,middle-3)], ["fish_pond",Vector2i(mid+14,middle+3)],
		["animal_pen",Vector2i(mid+14,middle+1)], ["apiary",Vector2i(mid+12,middle+1)],
		["silkworm_box",Vector2i(mid+12,middle+3)], ["arrow_tower",Vector2i(mid-11,middle+3)],
	]:
		var point: Vector2 = ZoneManager.center(entry[1])
		Construction.install(zone, entry[0], point, "", 0)
		var key: String = ZoneManager.key(entry[1])
		if zone.terrain.get(key,"") not in ["stone_paving","boards"]:
			zone.terrain[key] = "path"
	for y: int in range(middle+5,middle+8):
		for x: int in range(mid+2,mid+8):
			var key: String = ZoneManager.key(Vector2i(x,y))
			zone.terrain[key] = "garden"
			zone.farms[key] = IslandFarm.soil()
	for x: int in range(mid-6,mid-1):
		_add_house_edge(zone,Vector2i(x,middle+2),0)
	for y: int in range(middle+3,middle+7):
		_add_house_edge(zone,Vector2i(mid-6,y),1)
		_add_house_edge(zone,Vector2i(mid-2,y),1)
	for x: int in range(mid+1,mid+9):
		if x not in [mid+4,mid+5]:
			_add_house_edge(zone,Vector2i(x,middle+8),0,true)
	for y: int in range(middle+5,middle+8):
		_add_house_edge(zone,Vector2i(mid+1,y),1,true)
		_add_house_edge(zone,Vector2i(mid+8,y),1,true)
	for offset: int in range(3):
		var cell: Dictionary = zone.farms[ZoneManager.key(Vector2i(mid+2+offset,middle+5))]
		cell.seed = ["wheat","carrot","wheat"][offset]
		cell.water = 1.0
		cell.hours = ConfigDB.entry("crops",cell.seed).growth_hours
		cell.display_stage = ConfigDB.entry("crops",cell.seed).stages

static func _add_house_edge(zone: Dictionary,tile: Vector2i,rotation: int,rail: bool=false) -> void:
	var key: String = ZoneManager.key(tile)
	if zone.buildings.has(key) or zone.terrain.get(key)=="water":
		return
	var edge: Dictionary = Construction.install(zone,"wood_wall",ZoneManager.center(tile),"",rotation)
	edge.art_style = "rail" if rail else "low_wall"
	zone.terrain[key] = "path" if rail else "boards"

static func _pave(zone: Dictionary, area: Rect2i, surface: String) -> void:
	for y: int in range(area.position.y,area.end.y):
		for x: int in range(area.position.x,area.end.x):
			var key: String = ZoneManager.key(Vector2i(x,y))
			if zone.terrain.get(key)!="water":
				zone.terrain[key] = surface

static func _ore(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total: int = 0
	for weight: Variant in weights.values():
		total += int(weight)
	var roll: int = rng.randi_range(1,total)
	for id: String in weights:
		roll -= int(weights[id])
		if roll <= 0:
			return id
	return "stone"

static func spawn_point(zone: Dictionary) -> Vector2:
	return ZoneManager.center(Vector2i(int(zone.spawn[0]), int(zone.spawn[1])))

static func walkable(zone: Dictionary, point: Vector2) -> bool:
	var tile: Vector2i = ZoneManager.tile_at(point)
	if not Construction.bounds(zone,tile) or surface(zone,tile)=="water" or IslandLandmark.blocks(zone,point) or zone.get("town_solids",{}).has(ZoneManager.key(tile)):
		return false
	var building: Dictionary = Construction.at(zone,tile)
	if building.is_empty():
		var prop: Dictionary = zone.props.get(ZoneManager.key(tile),{})
		return prop.get("kind","") not in ["tree","rock"] or point.distance_to(ZoneManager.center(tile)) > 13.0
	var spec: Dictionary = ConfigDB.entry("buildings", str(building.kind))
	return (spec.is_door and building.open) or (not spec.is_door and not spec.is_wall and point.distance_to(ZoneManager.center(tile)) > 10.0)
