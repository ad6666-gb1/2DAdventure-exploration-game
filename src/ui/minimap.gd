extends Control

var state: Dictionary = {}
var parchment: Texture2D
var compass: Texture2D
var lock: Texture2D
var terrain_image: ImageTexture
var terrain_identity: Array = []
var terrain_source: Dictionary = {}
const MAP_CELL: int = 6
const PALETTES: Array[Color] = [Color("#9fa87a"),Color("#aa98a7"),Color("#a1af93"),
	Color("#b98e79"),Color("#c7d3d1"),Color("#a397b5")]

func _ready() -> void:
	parchment = AssetLoader.texture("res://assets/sprites/ui/parchment.png","paper")
	compass = AssetLoader.texture("res://assets/sprites/ui/compass.png","compass")
	lock = AssetLoader.texture("res://assets/sprites/ui/lock.png","lock")

func _draw() -> void:
	if state.is_empty():
		return
	var zone: Dictionary = state.zone
	var field: Vector2 = Vector2(float(zone.width),float(zone.height))
	var spacing: float = minf((size.x-22.0)/field.x,(size.y-21.0)/field.y)
	var origin: Vector2 = (size-field*spacing)*0.5
	var frame: StyleBoxFlat = IslandTheme.box(Color("#9cb6b0"),Color("#464739"),2,9,4)
	draw_style_box(frame,Rect2(Vector2.ZERO,size))
	draw_texture_rect(parchment,Rect2(Vector2(5,5),size-Vector2(10,10)),false,Color(1,1,1,0.09))
	_update_terrain(zone)
	draw_texture_rect(terrain_image,Rect2(origin,field*spacing),false)
	var landmark: Vector2i = IslandLandmark.tile(zone)
	if landmark.x>=0:
		var p: Vector2 = _tile_point(landmark,origin,spacing)
		_marker(p,Color("#e8dcc3"),true)
	if zone.id!=ZoneManager.HOME:
		_marker(_tile_point(WorldMap.boss_tile(zone),origin,spacing),Color("#b26a57"),false)
	elif zone.has("visitor_entry"):
		var entry: Array = zone.visitor_entry
		_marker(_tile_point(Vector2i(int(entry[0]),int(entry[1])),origin,spacing),Color("#c09972"),false)
	var harbor: Vector2i = WorldMap.harbor_tile(zone)
	if harbor.x>=0:
		_harbor_marker(_tile_point(harbor,origin,spacing))
	for gate: String in zone.portals if harbor.x<0 else []:
		var p: Vector2 = _tile_point(ZoneManager.unkey(gate),origin,spacing)
		var destination: Dictionary = ConfigDB.entry("biomes",str(zone.portals[gate]))
		var key: Variant = destination.get("unlock_key_item")
		if key!=null and not state.unlocks.has(key):
			draw_texture_rect(lock,Rect2(p-Vector2(6,8),Vector2(12,15)),false)
			continue
		draw_circle(p,6.2,Color("#425449"),true,-1,true)
		draw_circle(p,4.2,Color("#9ad1bd"),true,-1,true)
	for actor: Dictionary in state.actors.values():
		var p: Vector2 = origin+IslandPlayer.point(actor)/32*spacing
		draw_circle(p,6.0,Color("#4f4a3d"),true,-1,true)
		draw_circle(p,4.1,Color("#f2c16e") if actor.id==state.self.id else Color("#e0e2d0"),true,-1,true)
	var needle: Vector2 = Vector2(size.x-24,30.0)
	draw_set_transform(needle,-PI*0.25)
	draw_texture_rect(compass,Rect2(Vector2(-11,-8),Vector2(22,22)),false)
	draw_set_transform(Vector2.ZERO)
	draw_string(ThemeDB.fallback_font,needle+Vector2(-5,-9),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#414638"))

func _tile_point(tile: Vector2i,origin: Vector2,spacing: float) -> Vector2:
	return origin+(Vector2(tile)+Vector2.ONE*0.5)*spacing

func _marker(p: Vector2,tint: Color,diamond: bool) -> void:
	var polygon: PackedVector2Array = PackedVector2Array()
	for i: int in range(4):
		polygon.append(p+Vector2.from_angle(float(i)*PI*0.5+(0.0 if diamond else PI*0.25))*7.5)
	draw_colored_polygon(polygon,tint)
	polygon.append(polygon[0])
	draw_polyline(polygon,Color("#4c493a"),1.8,true)

func _harbor_marker(p: Vector2) -> void:
	var ink: Color = Color("#355553")
	var chalk: Color = Color("#f6e8ca")
	draw_circle(p,8.5,ink,true,-1,true)
	draw_circle(p+Vector2(0,-3.5),1.6,chalk,false,1.1,true)
	draw_line(p+Vector2(0,-2.0),p+Vector2(0,5.0),chalk,1.4,true)
	draw_line(p+Vector2(-2.7,0),p+Vector2(2.7,0),chalk,1.2,true)
	draw_arc(p+Vector2(0,1.5),3.6,0,PI,8,chalk,1.2,true)

func _update_terrain(zone: Dictionary) -> void:
	var key: Array = [zone.id,zone.get("cycle",0),zone.width,zone.height]
	if not zone.get("frontier",false):
		key.append(zone.terrain.hash())
	if key==terrain_identity and is_same(terrain_source,zone.terrain):
		return
	terrain_identity = key
	terrain_source = zone.terrain
	var chart: String = zone.get("voyage_chart","")
	if not chart.is_empty():
		var width: int = int(zone.width)
		var height: int = int(zone.height)
		var pixels: PackedByteArray = Marshalls.base64_to_raw(chart).decompress(width*height*4,FileAccess.COMPRESSION_DEFLATE)
		if pixels.size()==width*height*4:
			terrain_image = ImageTexture.create_from_image(Image.create_from_data(width,height,false,Image.FORMAT_RGBA8,pixels))
			return
	var dirt: Color = PALETTES[int(WorldArt.BIOME_INDEX.get(zone.biome,0))]
	if zone.get("frontier",false):
		terrain_image = _frontier_chart(zone,dirt)
		return
	var image: Image = Image.create_empty(int(zone.width)*MAP_CELL,int(zone.height)*MAP_CELL,false,Image.FORMAT_RGBA8)
	for y: int in range(int(zone.height)):
		for x: int in range(int(zone.width)):
			var tile: Vector2i = Vector2i(x,y)
			var terrain: String = zone.terrain.get(ZoneManager.key(tile),"grass")
			var p: Vector2i = tile*MAP_CELL
			if terrain=="water":
				if posmod(x*17+y*53,71)==0:
					image.fill_rect(Rect2i(p+Vector2i(1,2),Vector2i(5,1)),Color("#bdcdc2"))
				continue
			var tint: Color = dirt.lightened(float(posmod(x*19+y*11,17))*0.0019)
			if terrain in ["path","sand","footing_earth"]:
				tint = Color("#d5bc8c")
			elif terrain in ["stone_paving","boards","footing_stone"]:
				tint = Color("#b9ae93")
			elif terrain=="hazard":
				tint = Color("#b47d68")
			elif terrain=="garden":
				tint = Color("#ad8566")
			image.fill_rect(Rect2i(p,Vector2i.ONE*MAP_CELL),tint)
			for side: Vector2i in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				if zone.terrain.get(ZoneManager.key(tile+side))!="water":
					continue
				var edge: Vector2i = p+Vector2i(maxi(0,side.x),maxi(0,side.y))*(MAP_CELL-1)
				var extent: Vector2i = Vector2i(MAP_CELL,1) if side.y!=0 else Vector2i(1,MAP_CELL)
				image.fill_rect(Rect2i(edge,extent),Color("#777661"))
	terrain_image = ImageTexture.create_from_image(image)

func _frontier_chart(zone: Dictionary,dirt: Color) -> ImageTexture:
	var image: Image = Image.create_empty(int(zone.width),int(zone.height),false,Image.FORMAT_RGBA8)
	image.fill(dirt)
	var colors: Dictionary = {"water":Color.TRANSPARENT,"path":Color("#d5bc8c"),"sand":Color("#d5bc8c"),
		"footing_earth":Color("#d5bc8c"),"stone_paving":Color("#b9ae93"),"boards":Color("#b9ae93"),
		"footing_stone":Color("#b9ae93"),"hazard":Color("#b47d68"),"garden":Color("#ad8566")}
	for key: String in zone.terrain:
		var cell: Vector2i = ZoneManager.unkey(key)
		if Rect2i(Vector2i.ZERO,image.get_size()).has_point(cell):
			image.set_pixelv(cell,colors.get(zone.terrain[key],dirt))
	return ImageTexture.create_from_image(image)

