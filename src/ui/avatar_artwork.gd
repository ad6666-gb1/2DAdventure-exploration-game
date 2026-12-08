class_name AvatarArtwork
extends RefCounted

const MASTER: String = "res://assets/sprites/characters/travel/"
const PARTS: String = "res://assets/sprites/characters/painted/"
const WARDROBE: String = "res://assets/sprites/characters/wardrobe/"
const STANDING_JAW: float = 103.0
const PLAYER_JAW: float = 94.0
const SKIN: Array[Color] = [Color.WHITE,Color("#ebc9ac"),Color("#cda885"),Color("#a67d64"),Color("#f2e6e6")]
const HAIR: Array[Color] = [Color("#795743"),Color("#49424b"),Color("#c4aa75"),Color("#a76751"),Color("#c0b7a8"),Color("#a5767d")]
const DYES: Array[Color] = [Color("#7f916e"),Color("#71899e"),Color("#ac6957"),Color("#86718b"),Color("#af9b71"),Color("#756b66")]
const SIZE: Vector2i = Vector2i(164,224)
const CACHE_LIMIT: int = 56
const ASSET_LIMIT: int = 80

static var assets: Dictionary = {}
static var asset_order: Array[String] = []
static var palettes: Dictionary = {}
static var order: Array[String] = []
static var landmarks: Dictionary = {}
static var fittings: Dictionary = {}
static var head_bounds: Dictionary = {}
static var portraits: Dictionary = {}

static func motion_actor(data: Dictionary, person: String) -> String:
	return person if not person.is_empty() else "%d_%d" % [int(data.outfit),int(data.hair)]

static func figure_name(data: Dictionary, direction: int, person: String) -> String:
	return "%s_%d" % [motion_actor(data,person),direction]

static func soles(name: String) -> Vector2:
	_read_landmarks()
	var values: Array = fittings.get(name,{}).get("soles",landmarks.get(name,[0.42,0.58]))
	return Vector2(float(values[0]),float(values[1]))

static func grip(name: String, view: int) -> Vector2:
	_read_landmarks()
	var samples: Variant = fittings.get(name,{}).get("grip")
	if samples is Array and samples.size()==2:
		return Vector2(float(samples[0]),float(samples[1])).clamp(Vector2(0.19,0.64),Vector2(0.84,0.79))
	if view==2:
		return Vector2(0.44,0.684)
	return Vector2(0.28 if view==1 else 0.74,0.748)

static func figure(data: Dictionary, direction: int, person: String) -> Texture2D:
	var name: String = figure_name(data,direction,person)
	if not person.is_empty():
		return _load(MASTER+name+".png")
	var key: String = name+":"+str(data.values())
	if palettes.has(key):
		order.erase(key)
		order.append(key)
		return palettes[key]
	var original: Texture2D = _load(WARDROBE+name+".png")
	var mask: Texture2D = _load(WARDROBE+name+"_dyes.png")
	if original==null or mask==null:
		return original
	_read_landmarks()
	var whole: Image = _color_figure(motion_image(original),motion_image(mask),data,direction,fittings.get(name,{}))
	_fit_accessory(whole,data,fittings.get(name,{}),direction)
	var texture: ImageTexture = ImageTexture.create_from_image(whole)
	palettes[key] = texture
	order.append(key)
	if order.size()>CACHE_LIMIT:
		palettes.erase(order.pop_front())
	return texture

static func dialogue_portrait(person: String) -> Texture2D:
	if portraits.has(person):
		return portraits[person]
	var style: Dictionary = AvatarArt.npc_style(person)
	var identity: String = person if AvatarArt.ISLANDERS.has(person) else ""
	var master: Texture2D = figure(style,0,identity)
	if master==null:
		return null
	var bust: AtlasTexture = AtlasTexture.new()
	bust.atlas = master
	bust.region = Rect2(0,0,master.get_width(),roundf(float(master.get_height())*.65))
	bust.filter_clip = true
	portraits[person] = bust
	return bust

static func custom_motion_cel(data: Dictionary, image: Image, mask: Image, direction: int, authored: Dictionary) -> Image:
	var fit: Dictionary = motion_fitting(data,direction,authored,image)
	var whole: Image = _color_figure(image,mask,data,direction,fit)
	_fit_accessory(whole,data,fit,direction)
	return whole

static func motion_fitting(data: Dictionary,direction: int,authored: Dictionary,image: Image=null) -> Dictionary:
	_read_landmarks()
	var name: String = figure_name(data,direction,"")
	var fit: Dictionary = fittings.get(name,{}).duplicate()
	var crown: Array = fit.get("crown",[31,17,132])
	if authored.has("crown"):
		var next_crown: Array = authored.crown
		var shift: int = int(next_crown[1])-int(crown[1])
		fit["vertical_shift"] = shift
		fit["eyes"] = int(fit.get("eyes",62))+shift
	elif image!=null:
		var shape: Rect2i = image.get_used_rect()
		var reference_shape: Rect2i = _standing_head_bounds(name)
		if reference_shape.has_area() and shape.has_area():
			var fresh: Rect2i = _head_bounds(image,shape)
			var shift_x: int = fresh.get_center().x-reference_shape.get_center().x
			var shift_y: int = fresh.position.y-reference_shape.position.y
			fit["crown"] = [int(crown[0])+shift_x,int(crown[1])+shift_y,int(crown[2])+shift_x]
			fit["eyes"] = int(fit.get("eyes",62))+shift_y
			fit["vertical_shift"] = shift_y
	fit.merge(authored,true)
	return fit

static func face_width(data: Dictionary) -> float:
	return [1.039,.956,1.014][int(data.face)]*[1.028,.976,1.0][int(data.gender)]

static func face_controls(data: Dictionary,fit: Dictionary,direction: int) -> Vector4:
	var crown: Array = fit.get("crown",[31,17,132])
	var eye_change: float = [0.0,0.17,-0.08,0.06][int(data.eyes)] if direction!=1 else 0.0
	return Vector4(0.5*(float(crown[0])+float(crown[2])),float(fit.get("eyes",62)),
		float(fit.get("vertical_shift",0)),eye_change)

static func _standing_head_bounds(name: String) -> Rect2i:
	if not head_bounds.has(name):
		var reference: Texture2D = _load(WARDROBE+name+".png")
		if reference!=null:
			var image: Image = motion_image(reference)
			head_bounds[name] = _head_bounds(image,image.get_used_rect())
	return head_bounds.get(name,Rect2i())

static func _head_bounds(image: Image, shape: Rect2i) -> Rect2i:
	var band: Rect2i = Rect2i(0,shape.position.y,SIZE.x,mini(27,SIZE.y-shape.position.y))
	var top: Rect2i = image.get_region(band).get_used_rect()
	return Rect2i(top.position+band.position,top.size)

static func _read_landmarks() -> void:
	if landmarks.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/avatar_motion.json"))
		if parsed is Dictionary:
			landmarks = parsed
	if fittings.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/player_wardrobe.json"))
		if parsed is Dictionary:
			fittings = parsed

static func motion_image(texture: Texture2D) -> Image:
	var picture: Image = texture.get_image()
	if picture.is_compressed():
		picture.decompress()
	picture.convert(Image.FORMAT_RGBA8)
	return picture

static func _color_figure(original: Image, mask: Image, data: Dictionary, direction: int, fit: Dictionary) -> Image:
	var whole: Image = Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	var face: Vector4 = face_controls(data,fit,direction)
	var center: float = face.x
	var eye_line: float = face.y
	var eye_change: float = face.w
	var width_ratio: float = face_width(data)
	var head_shift: float = face.z
	var bounds: Rect2i = original.get_used_rect().grow(10).intersection(Rect2i(Vector2i.ZERO,SIZE))
	if mask==null and is_zero_approx(eye_change) and (direction==1 or is_equal_approx(width_ratio,1.0)):
		return original
	var skin: Color = SKIN[int(data.skin)]
	var hair: Color = HAIR[int(data.hair_color)]
	var cloth: Color = DYES[int(data.outfit_color)]
	var use_cloth: bool = int(data.outfit_color)!=0
	for y: int in range(bounds.position.y,bounds.end.y):
		var eye_weight: float = 1.0-smoothstep(3.0,13.0,absf(y-eye_line))
		var y_from: float = float(y)+(float(y)-eye_line)*eye_change*eye_weight
		var row0: int = clampi(floori(y_from),0,SIZE.y-1)
		var row1: int = mini(row0+1,SIZE.y-1)
		var row_mix: float = clampf(y_from-row0,0.0,1.0)
		var face_y: float = y-head_shift
		var jaw: float = smoothstep(45.0,67.0,face_y)*(1.0-smoothstep(79.0,102.0,face_y)) if direction!=1 else 0.0
		var spread: float = 1.0/lerpf(1.0,width_ratio,jaw)
		for x: int in range(bounds.position.x,bounds.end.x):
			var col: int = x if spread==1.0 else clampi(roundi(center+(x-center)*spread),0,SIZE.x-1)
			var source: Color = original.get_pixel(col,row0)
			if row_mix>0.0:
				source = source.lerp(original.get_pixel(col,row1),row_mix)
			if source.a<0.013:
				continue
			var pigment: Color = mask.get_pixel(col,row0) if mask!=null else Color(0,0,0)
			var result: Color = source
			if pigment.r>0.0:
				result = result.lerp(_pigment(source,hair),pigment.r*0.69)
			if pigment.g>0.0:
				result = result.lerp(source*skin,pigment.g*0.88)
			if use_cloth and pigment.b>0.0:
				result = result.lerp(_pigment(source,cloth),pigment.b*0.64)
			whole.set_pixel(x,y,Color(result,source.a))
	return whole

static func _pigment(source: Color, target: Color) -> Color:
	var bright: float = source.get_luminance()
	return target.darkened(1.0-bright*2.0) if bright<0.5 else target.lightened((bright-0.5)*1.18)

static func _fit_accessory(canvas: Image, data: Dictionary, fit: Dictionary, direction: int) -> void:
	var detail: Dictionary = accessory_fit(data,fit,direction)
	if detail.has("rect"):
		var box: Rect2i = detail.rect
		_accessory(canvas,str(detail.name),box.size,box.position)
	elif detail.has("pin"):
		var brooch: Vector2i = detail.pin
		for y: int in range(-3,4):
			for x: int in range(-3,4):
				var p: Vector2i = brooch+Vector2i(x,y)
				var distance: float = Vector2(x,y).length()
				if distance<=3.4 and Rect2i(Vector2i.ZERO,SIZE).has_point(p) and canvas.get_pixelv(p).a>0.7:
					canvas.set_pixelv(p,Color("#c7a673") if distance<2.3 else Color("#644b37"))

static func accessory_fit(data: Dictionary,fit: Dictionary,direction: int) -> Dictionary:
	var extra: int = int(data.accessory)
	if extra==0:
		return {}
	var crown: Array = fit.get("crown",[31,17,132])
	var width: float = float(crown[2])-float(crown[0])
	var midpoint: float = (float(crown[0])+float(crown[2]))*0.5
	var shift_y: int = int(fit.get("vertical_shift",0))
	if extra==1 or extra==2:
		var span: int = clampi(roundi(width*(0.87 if extra==1 else 0.91)),55,92)
		var dim: Vector2i = Vector2i(span,roundi(span*(0.44 if extra==1 else 0.41)))
		var x: int = roundi(midpoint-span*0.5)-(3 if direction==2 else 0)
		var y: int = maxi(5,int(crown[1])-1)
		return {"name":"cap" if extra==1 else "bandana","rect":Rect2i(Vector2i(x,y),dim)}
	elif extra==3:
		var at: Vector2i = Vector2i(roundi(midpoint)-17+(5 if direction==2 else 0),93+shift_y)
		return {"name":"scarf","rect":Rect2i(at,Vector2i(38,19))}
	return {"pin":Vector2i(roundi(midpoint)+9,118+shift_y)}

static func accessory_texture(name: String) -> Texture2D:
	return _load(PARTS+name+".png")

static func _accessory(canvas: Image, name: String, extent: Vector2i, at: Vector2i) -> void:
	var art: Texture2D = _load(PARTS+name+".png")
	if art==null:
		return
	var detail: Image = motion_image(art)
	detail.resize(extent.x,extent.y,Image.INTERPOLATE_LANCZOS)
	canvas.blend_rect(detail,Rect2i(Vector2i.ZERO,extent),at)

static func _load(path: String) -> Texture2D:
	if assets.has(path):
		asset_order.erase(path)
	else:
		assets[path] = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
	asset_order.append(path)
	if asset_order.size()>ASSET_LIMIT:
		assets.erase(asset_order.pop_front())
	return assets[path]
