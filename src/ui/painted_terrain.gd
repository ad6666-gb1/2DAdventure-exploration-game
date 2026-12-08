class_name PaintedTerrain
extends Node2D

const MAP_ART: String = "res://assets/sprites/tiles/surfaces/terrain_atlas.png"
const BIOMES: Array[String] = ["home_island","meadow","fungal","ruins","volcanic","winter","void"]
const CELLS: Dictionary = {"grass":0,"path":1,"stone_paving":2,"boards":3,"sand":4,"water":5,
	"garden":6,"hazard":7,"footing_earth":8,"footing_stone":9,"garden_wet":10}
var ground_size: Vector2i = Vector2i.ZERO
var identity: Array = []
var last_footings: Dictionary = {}
var last_terrain: Dictionary = {}
var voyage_raster: String = ""
var voyage_ground: PackedByteArray
var ground_map: ImageTexture

func _ready() -> void:
	z_index = -1
	var paper: ShaderMaterial = ShaderMaterial.new()
	paper.shader = preload("res://assets/shaders/painted_terrain.gdshader")
	paper.set_shader_parameter("materials",load(MAP_ART))
	material = paper
	get_viewport().size_changed.connect(queue_redraw)

func clear() -> void:
	identity.clear()
	last_footings.clear()
	last_terrain = {}
	voyage_raster = ""
	voyage_ground.clear()

func display(zone: Dictionary, footings: Dictionary) -> void:
	var size_in_cells: Vector2i = Vector2i(zone.width,zone.height)
	var ground: Dictionary = zone.terrain
	# Frontier base terrain is fixed on generation. Buildings and farms are separate overlays.
	var zone_identity: Array = [zone.id,zone.biome,zone.get("cycle",0),zone.get("generated_day",0),size_in_cells]
	if not zone.get("frontier",false):
		zone_identity.append(ground.hash())
	if zone_identity==identity and is_same(last_terrain,ground) and footings==last_footings:
		return
	identity = zone_identity
	last_footings = footings
	last_terrain = ground
	var raster: String = zone.get("voyage_surface","")
	var raster_size: int = (size_in_cells.x+1)*(size_in_cells.y+1)*4
	if raster!=voyage_raster:
		voyage_raster = raster
		voyage_ground = PackedByteArray() if raster.is_empty() else Marshalls.base64_to_raw(raster).decompress(raster_size,FileAccess.COMPRESSION_DEFLATE)
	var regions: PackedByteArray = _legacy_surface(size_in_cells,ground,footings) if voyage_ground.size()!=raster_size else voyage_ground
	if voyage_ground.size()==raster_size and not footings.is_empty():
		var row_bytes: int = (size_in_cells.x+1)*4
		var limits: Rect2i = Rect2i(Vector2i.ZERO,size_in_cells)
		for key: String in footings:
			var tile: Vector2i = ZoneManager.unkey(key)
			if not limits.has_point(tile):
				continue
			var index: int = tile.y*row_bytes+tile.x*4
			var tile_code: int = int(CELLS.get(footings[key],0))
			regions[index+3] = tile_code
			regions[index+6] = tile_code
			regions[index+row_bytes+1] = tile_code
			regions[index+row_bytes+4] = tile_code
	var encoded: Image = Image.create_from_data(size_in_cells.x+1,size_in_cells.y+1,false,Image.FORMAT_RGBA8,regions)
	if ground_map==null or size_in_cells!=ground_size:
		ground_map = ImageTexture.create_from_image(encoded)
		ground_size = size_in_cells
	else:
		ground_map.update(encoded)
	var paper: ShaderMaterial = material
	paper.set_shader_parameter("cells",ground_map)
	paper.set_shader_parameter("dimensions",Vector2(ground_size))
	paper.set_shader_parameter("biome",maxi(0,BIOMES.find(str(zone.biome))))
	queue_redraw()

func _legacy_surface(size_in_cells: Vector2i,ground: Dictionary,footings: Dictionary) -> PackedByteArray:
	# Each shader sample supplies the four terrain cells around a blend region.
	var stride: int = size_in_cells.x+2
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(stride*(size_in_cells.y+2))
	tiles.fill(CELLS.water)
	for y: int in range(size_in_cells.y):
		for x: int in range(size_in_cells.x):
			var key: String = ZoneManager.key(Vector2i(x,y))
			tiles[(y+1)*stride+x+1] = int(CELLS.get(footings.get(key,ground.get(key,"grass")),0))
	var regions: PackedByteArray = PackedByteArray()
	regions.resize((size_in_cells.x+1)*(size_in_cells.y+1)*4)
	var index: int = 0
	for y: int in range(size_in_cells.y+1):
		for x: int in range(size_in_cells.x+1):
			var top: int = y*stride+x
			regions[index] = tiles[top]
			regions[index+1] = tiles[top+1]
			regions[index+2] = tiles[top+stride]
			regions[index+3] = tiles[top+stride+1]
			index += 4
	return regions

func _draw() -> void:
	if ground_map!=null:
		var margin: Vector2 = get_viewport_rect().size + Vector2(64,64)
		draw_rect(Rect2(-margin,Vector2(ground_size)*32.0+margin*2.0),Color.WHITE)
