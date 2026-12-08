extends RefCounted

var pending: Thread
var target: Array = []
var painted: Array = []
var texture: ImageTexture

func request(zone: Dictionary) -> ImageTexture:
	var revision: Array = [zone.id,zone.cycle,zone.wide.seed,zone.width,zone.height,zone.get("terrain_revision",0)]
	if pending!=null and not pending.is_alive():
		var image: Image = pending.wait_to_finish()
		pending = null
		texture = ImageTexture.create_from_image(image)
		painted = target
	if painted==revision:
		return texture
	if pending==null:
		target = revision
		var snapshot: Dictionary = {"id":zone.id,"biome":zone.biome,"width":zone.width,"height":zone.height,
			"cycle":zone.cycle,"wide":zone.wide.duplicate(true),"terrain":zone.terrain.duplicate()}
		pending = Thread.new()
		if pending.start(_draw_chart.bind(snapshot))!=OK:
			pending = null
			return null
	return null

func shutdown() -> void:
	if pending!=null:
		pending.wait_to_finish()
		pending = null

static func _draw_chart(zone: Dictionary) -> Image:
	const WIDTH: int = 200
	var height: int = roundi(float(zone.height)*WIDTH/int(zone.width))
	var image: Image = Image.create_empty(WIDTH,height,false,Image.FORMAT_RGBA8)
	var pigment: Color = Color(WorldMap.CHART_MEADOW[zone.biome])
	var growth: Array[Color] = []
	for tint: Color in WorldMap.CHART_GROWTH:
		growth.append(pigment.lerp(tint,0.14))
	var colors: Dictionary = {"water":Color.TRANSPARENT,"sand":Color("#d4c09d"),"hazard":Color("#af7767"),
		"path":Color("#d5bc8c"),"boards":Color("#ab8f77"),"stone_paving":Color("#b9ae93")}
	for y: int in range(height):
		for x: int in range(WIDTH):
			var tile: Vector2i = Vector2i(floori((x+0.5)*int(zone.width)/WIDTH),floori((y+0.5)*int(zone.height)/height))
			var surface: String = WorldMap.surface(zone,tile)
			var ink: Color = colors[surface] if colors.has(surface) else growth[WorldMap.HABITATS.find(WorldMap.habitat(zone,tile))]
			image.set_pixel(x,y,ink)
	return image
