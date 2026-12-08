extends Node

const COLORS: Array[Color] = [Color("#9e9e9e"), Color.WHITE, Color("#4caf50"), Color("#2196f3"), Color("#ffb300")]
const STATIC_BUDGET: int = 64 * 1024 * 1024
var cache: Dictionary = {}
var cache_order: Array[String] = []
var cache_bytes: int = 0
var fallback_hits: Dictionary = {}
var animation_atlases: AnimationAtlasCache = AnimationAtlasCache.new()
var wide_chart: RefCounted = preload("res://src/ui/wide_island_chart.gd").new()
const LETTERS: Dictionary = {
	"A":"010101111101101", "B":"110101110101110", "C":"011100100100011", "D":"110101101101110",
	"E":"111100110100111", "F":"111100110100100", "G":"011100101101011", "H":"101101111101101",
	"I":"111010010010111", "J":"001001001101010", "K":"101101110101101", "L":"100100100100111",
	"M":"101111111101101", "N":"101111111111101", "O":"010101101101010", "P":"110101110100100",
	"Q":"010101101110011", "R":"110101110101101", "S":"011100010001110", "T":"111010010010010",
	"U":"101101101101111", "V":"101101101101010", "W":"101101111111101", "X":"101101010101101",
	"Y":"101101010010010", "Z":"111001010100111", "0":"111101101101111", "1":"010110010010111",
	"2":"110001010100111", "3":"110001010001110", "4":"101101111001001", "5":"111100110001110",
	"6":"011100110101010", "7":"111001010010010", "8":"010101010101010", "9":"010101011001110",
	"_":"000000000000111", "-":"000000111000000",
}

func _process(_delta: float) -> void:
	animation_atlases.step()

func _exit_tree() -> void:
	animation_atlases.shutdown()
	wide_chart.shutdown()
	load("res://src/ui/animated_figure.gd").call("finish_preparation")

func texture(path: String, id: String = "", quality: int = 1) -> Texture2D:
	if cache.has(path):
		cache_order.erase(path)
		cache_order.append(path)
		return cache[path] as Texture2D
	var staged: Texture2D = animation_atlases.take(path)
	if staged!=null:
		_remember(path,staged)
		return staged
	if not path.is_empty() and ResourceLoader.exists(path, "Texture2D"):
		# Canvas draw commands can outlive the function that submitted their texture.
		var artwork: Texture2D = load(path) as Texture2D
		if artwork!=null:
			_remember(path,artwork)
			return artwork
	var missing: String = path if not path.is_empty() else id
	fallback_hits[missing] = int(fallback_hits.get(missing,0))+1
	var key: String = "%s:%d" % [id, quality]
	if not cache.has(key):
		var shade: Color = COLORS[clampi(quality, 0, 4)]
		var safe: String = id.left(7).to_upper()
		var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect x="3" y="3" width="58" height="58" rx="11" fill="#252e34" stroke="#%s" stroke-width="3"/><path d="M23 23l9-9 9 9-9 9z" fill="#%s"/></svg>' % [shade.to_html(false), shade.to_html(false)]
		var picture: Image = Image.new()
		picture.load_svg_from_string(svg)
		var origin: int = 32-safe.length()*4
		for index: int in range(safe.length()):
			var glyph: String = LETTERS.get(safe.substr(index,1),"111001010000010")
			for pixel: int in range(15):
				if glyph[pixel]=="1":
					picture.fill_rect(Rect2i(origin+index*8+2*(pixel%3),40+2*floori(float(pixel)/3.0),2,2),Color.WHITE)
		var replacement: ImageTexture = ImageTexture.create_from_image(picture)
		_remember(key,replacement)
		return replacement
	return cache[key] as Texture2D

func _remember(path: String,texture: Texture2D) -> void:
	var cost: int = texture.get_width()*texture.get_height()*4
	if cost>STATIC_BUDGET:
		return
	if cache.has(path):
		var occupied: Texture2D = cache[path]
		cache_bytes -= occupied.get_width()*occupied.get_height()*4
		cache_order.erase(path)
	cache[path] = texture
	cache_order.append(path)
	cache_bytes += cost
	while cache_bytes>STATIC_BUDGET and cache_order.size()>1:
		var oldest: String = cache_order.pop_front()
		var expired: Texture2D = cache[oldest]
		cache_bytes -= expired.get_width()*expired.get_height()*4
		cache.erase(oldest)

func texture_memory() -> Dictionary:
	var wardrobe: Script = load("res://src/ui/animated_figure.gd")
	return {"static_bytes":cache_bytes,"atlas_bytes":animation_atlases.bytes,
		"wardrobe_bytes":int(wardrobe.call("memory_bytes"))}

func item_icon(id: String, quality: int) -> Texture2D:
	var item: Dictionary = ConfigDB.entry("items",id)
	var direct: String = str(item.get("sprite_path",""))
	if not direct.is_empty() and ResourceLoader.exists(direct,"Texture2D"):
		return texture(direct,id,quality)
	if not direct.is_empty():
		fallback_hits[direct] = int(fallback_hits.get(direct,0))+1
	var group: String = ""
	var tags: Array = item.get("tags",[])
	match str(item.get("category","")):
		"weapon": group = "sword" if tags.back() in ["melee","spear"] else str(tags.back())
		"tool","armor": group = str(tags.back())
		"seed": group = "seed"
		"consumable": group = "tonic" if item.stats.buff_id in ["antidote","endurance"] else "stew"
		"material": group = "bar" if "ore" in tags else "wood"
	var path: String = "res://assets/sprites/items/" + group + ".png" if not group.is_empty() else ""
	return texture(path,id,quality)

func fit(sprite: Sprite2D, source: Texture2D, height: float = 64.0, visual_scale: float = 1.0, sheet_size: Vector2i = Vector2i.ONE) -> void:
	sprite.texture = source
	sprite.hframes = maxi(1,sheet_size.x)
	sprite.vframes = maxi(1,sheet_size.y)
	var frame: Vector2 = source.get_size() / Vector2(sprite.hframes, sprite.vframes)
	sprite.scale = Vector2.ONE * height * visual_scale / maxf(frame.y, 1.0)
	sprite.offset = Vector2(0.0, -frame.y * 0.5)
