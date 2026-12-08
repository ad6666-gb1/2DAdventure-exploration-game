extends RefCounted

const PATH: String = "res://assets/sprites/characters/cels/"
const FITTINGS: String = "res://config/locomotion_cels.json"
const PACKING: String = "res://config/locomotion_packing.json"
const FRAME_COUNT: int = 12
const VIEWS: int = 3
const BODY_HEIGHT: float = 64.0
const GROUND: Vector2 = Vector2(82,217)
const PASSING: float = 0.25
const FRAME_HOLD: float = 1.0/12.0
const PALETTE_LIMIT: int = 48
const SHEET_BUDGET: int = 108 * 1024 * 1024
const STREAM_LIMIT: int = 3
const IMAGE_LIMIT: int = 1

static var sheets: Dictionary = {}
static var sheet_order: Array[String] = []
static var sheet_bytes: int = 0
static var streaming: Dictionary = {}
static var source_images: Dictionary = {}
static var image_order: Array[String] = []
static var palettes: Dictionary = {}
static var palette_order: Array[String] = []
static var fitting_index: Dictionary = {}
static var fittings_loaded: bool = false
static var packing: Dictionary = {}
static var packing_loaded: bool = false
static var last_stream_poll: int = -1

var clip: String = ""
var phase: float = 0.0
var settle_elapsed: float = 0.0
var settle_duration: float = 0.0
var settle_from: float = 0.0
var settle_target: float = 0.0

static func frame_at(progress: float, count: int) -> int:
	return mini(floori(fposmod(progress,1.0)*count),count-1)

static func source_region(direction: int, progress: float) -> Rect2i:
	var slot: Vector2i = Vector2i(frame_at(progress,FRAME_COUNT),clampi(direction,0,VIEWS-1))
	return Rect2i(slot*AvatarArtwork.SIZE,AvatarArtwork.SIZE)

static func _layout(filename: String) -> Dictionary:
	if not packing_loaded:
		packing_loaded = true
		var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(PACKING))
		if source is Dictionary:
			packing = source
	return packing.get(filename,{})

static func atlas_region(filename: String,direction: int,progress: float) -> Rect2i:
	var logical: Vector2i = source_region(direction,progress).position/AvatarArtwork.SIZE
	var rows: Array = _layout(filename).get("slots",[])
	var column: int = logical.x if rows.size()!=VIEWS else int(rows[logical.y][logical.x])
	return Rect2i(Vector2i(column,logical.y)*AvatarArtwork.SIZE,AvatarArtwork.SIZE)

static func atlas_size(filename: String) -> Vector2i:
	return AvatarArtwork.SIZE*Vector2i(int(_layout(filename).get("columns",FRAME_COUNT)),VIEWS)

static func horizontal_registration(filename: String,direction: int,progress: float) -> float:
	var rows: Array = _layout(filename).get("anchors",[])
	if rows.size()!=VIEWS:
		return 0.0
	var anchors: Array = rows[clampi(direction,0,VIEWS-1)]
	var exposure: float = fposmod(progress,1.0)*FRAME_COUNT
	var frame: int = mini(FRAME_COUNT-1,floori(exposure))
	var previous: float = float(anchors[posmod(frame-1,FRAME_COUNT)])
	var visible: float = float(anchors[frame])
	var next: float = float(anchors[(frame+1)%FRAME_COUNT])
	var later: float = float(anchors[(frame+2)%FRAME_COUNT])
	var registered: float = lerpf((previous+visible*2.0+next)*0.25,(visible+next*2.0+later)*0.25,exposure-float(frame))
	# A rigid sideways adjustment leaves the soles on their authored plane.
	return clampf(registered-visible,-12.0,12.0)

static func cycle_distance(pace: float, islander: bool) -> float:
	return lerpf(54.0,62.0,pace) if islander else lerpf(76.0,90.0,pace)

static func prepare_start(data: Dictionary, _direction: int, pose: String) -> bool:
	var actor: String = AvatarArtwork.motion_actor(data,"")
	var filename: String = actor+"_"+pose
	return not _load_sheet(filename,true).is_empty()

static func present_player(sprite: Sprite2D,data: Dictionary,direction: int,pose: String,progress: float,tone: Color,legs_only: bool=false) -> bool:
	var actor: String = AvatarArtwork.motion_actor(data,"")
	var playing: String = pose
	var filename: String = actor+"_"+playing
	var sheet: Dictionary = _load_sheet(filename,true)
	var prior: String = str(sprite.get_meta("motion_pose",""))
	var beat: int = frame_at(progress,FRAME_COUNT)%6
	if sheet.is_empty() or (prior in ["walk","run"] and prior!=pose and beat>=2):
		playing = "walk" if pose=="run" else "run"
		var alternate: String = actor+"_"+playing
		if sheets.has(alternate) and not sheets[alternate].is_empty():
			filename = alternate
			sheet = _load_sheet(alternate)
		else:
			playing = pose
	if sheet.is_empty() or sheet.mask_texture==null:
		return false
	var rect: Rect2i = atlas_region(filename,direction,progress)
	var slot: Vector2i = source_region(direction,progress).position/AvatarArtwork.SIZE
	var appearance_key: String = "%s:%s:%d:%s" % [filename,rect.position,direction,str(data.values())]
	if sprite.get_meta("appearance","")!=appearance_key:
		if sprite.material==null:
			var shader: ShaderMaterial = ShaderMaterial.new()
			shader.shader = preload("res://assets/shaders/wardrobe_cel.gdshader")
			sprite.material = shader
			sprite.region_enabled = true
			sprite.region_filter_clip_enabled = true
			sprite.centered = false
			sprite.offset = -GROUND
		var material: ShaderMaterial = sprite.material
		var view: int = mini(direction,2)
		var fit: Dictionary = AvatarArtwork.motion_fitting(data,view,_frame_fitting(actor,playing,slot))
		sprite.texture = sheet.texture
		sprite.region_rect = Rect2(rect)
		var ratio: float = BODY_HEIGHT*AvatarArt.WORLD_SCALE/float(AvatarArtwork.SIZE.y)
		sprite.scale = Vector2(-ratio if direction==2 else ratio,ratio)
		material.set_shader_parameter("cel_origin",Vector2(rect.position))
		material.set_shader_parameter("dye_mask",sheet.mask_texture)
		material.set_shader_parameter("face",AvatarArtwork.face_controls(data,fit,view))
		material.set_shader_parameter("jaw_width",AvatarArtwork.face_width(data))
		material.set_shader_parameter("front_facing",view!=1)
		var skin: Color = AvatarArtwork.SKIN[int(data.skin)]
		var hair: Color = AvatarArtwork.HAIR[int(data.hair_color)]
		var cloth: Color = AvatarArtwork.DYES[int(data.outfit_color)]
		material.set_shader_parameter("skin",Vector3(skin.r,skin.g,skin.b))
		material.set_shader_parameter("hair",Vector3(hair.r,hair.g,hair.b))
		material.set_shader_parameter("cloth",Vector3(cloth.r,cloth.g,cloth.b))
		material.set_shader_parameter("cloth_dyed",int(data.outfit_color)!=0)
		var detail: Dictionary = AvatarArtwork.accessory_fit(data,fit,view)
		var box: Rect2i = detail.get("rect",Rect2i())
		if box.has_area():
			material.set_shader_parameter("accessory",AvatarArtwork.accessory_texture(str(detail.name)))
		material.set_shader_parameter("accessory_box",Vector4(box.position.x,box.position.y,box.size.x,box.size.y))
		material.set_shader_parameter("brooch",Vector2(detail.get("pin",Vector2(-20,-20))))
		sprite.set_meta("appearance",appearance_key)
	sprite.offset = -GROUND+Vector2(horizontal_registration(filename,direction,progress),0.0)
	sprite.set_meta("motion_pose",playing)
	sprite.show_behind_parent = legs_only
	(sprite.material as ShaderMaterial).set_shader_parameter("legs_only",legs_only)
	sprite.modulate = tone
	return true

static func release_player(sprite: Sprite2D) -> void:
	if sprite.texture==null:
		return
	sprite.hide()
	sprite.texture = null
	(sprite.material as ShaderMaterial).set_shader_parameter("dye_mask",null)
	sprite.remove_meta("appearance")
	sprite.remove_meta("motion_pose")

static func memory_bytes() -> int:
	return sheet_bytes

static func poll_preparation() -> void:
	var frame: int = Engine.get_process_frames()
	if frame==last_stream_poll or streaming.is_empty():
		return
	last_stream_poll = frame
	for filename: String in streaming.keys():
		if _load_sheet(filename).is_empty() and streaming.has(filename):
			continue
		break

static func finish_preparation() -> void:
	for filename: String in streaming.keys():
		_load_sheet(filename,false,true)

static func draw(canvas: CanvasItem, data: Dictionary, person: String, at: Vector2, size: float,
		direction: int, pose: String, progress: float, tone: Color=Color.WHITE, stream: bool=false) -> bool:
	if pose not in ["walk","run"]:
		return false
	var actor: String = AvatarArtwork.motion_actor(data,person)
	var filename: String = actor+"_"+pose
	if stream and not person.is_empty():
		var cache: AnimationAtlasCache = canvas.get_tree().root.get_node("AssetLoader").get("animation_atlases")
		var atlas: Texture2D = cache.request(PATH+filename+".png",5)
		if atlas==null:
			filename = actor+("_walk" if pose=="run" else "_run")
			atlas = cache.request(PATH+filename+".png",0)
			if atlas==null:
				return false
		_draw_region(canvas,atlas,atlas_region(filename,direction,progress),at,size,direction,tone,horizontal_registration(filename,direction,progress))
		return true
	var sheet: Dictionary = _load_sheet(filename,stream)
	if sheet.is_empty():
		if streaming.has(filename) and person.is_empty():
			var standing: Texture2D = AvatarArtwork.figure(data,clampi(direction,0,VIEWS-1),person)
			if standing!=null:
				_draw_region(canvas,standing,Rect2i(Vector2i.ZERO,AvatarArtwork.SIZE),at,size,direction,tone)
				return true
		return false
	var region: Rect2i = atlas_region(filename,direction,progress)
	var base: Texture2D = sheet.texture
	if person.is_empty():
		var slot: Vector2i = source_region(direction,progress).position/AvatarArtwork.SIZE
		base = _custom_cel(sheet,data,filename,actor,pose,region,slot)
		region = Rect2i(Vector2i.ZERO,AvatarArtwork.SIZE)
	_draw_region(canvas,base,region,at,size,direction,tone,horizontal_registration(filename,direction,progress))
	return true

static func _draw_region(canvas: CanvasItem, texture: Texture2D, region: Rect2i,
		at: Vector2, size: float, direction: int, tone: Color, across: float=0.0) -> void:
	var ratio: float = BODY_HEIGHT*size/float(AvatarArtwork.SIZE.y)
	var scale_by: Vector2 = Vector2(-ratio if direction==2 else ratio,ratio)
	canvas.draw_set_transform(at,0.0,scale_by)
	canvas.draw_texture_rect_region(texture,Rect2(-GROUND+Vector2(across,0.0),Vector2(AvatarArtwork.SIZE)),Rect2(region),tone)
	canvas.draw_set_transform(Vector2.ZERO)

static func _load_sheet(filename: String, defer: bool=false, wait_for_stream: bool=false) -> Dictionary:
	if sheets.has(filename):
		if not sheets[filename].is_empty():
			sheet_order.erase(filename)
			sheet_order.append(filename)
		return sheets[filename]
	var path: String = PATH+filename+".png"
	var mask_path: String = PATH+filename+"_mask.png"
	var texture: Texture2D = null
	var mask: Texture2D = null
	if streaming.has(filename):
		var body_status: int = ResourceLoader.load_threaded_get_status(path)
		var mask_status: int = ResourceLoader.load_threaded_get_status(mask_path) if streaming[filename] else ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		if not wait_for_stream and (body_status==ResourceLoader.THREAD_LOAD_IN_PROGRESS or mask_status==ResourceLoader.THREAD_LOAD_IN_PROGRESS):
			return {}
		if body_status!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			texture = ResourceLoader.load_threaded_get(path) as Texture2D
		if mask_status!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			mask = ResourceLoader.load_threaded_get(mask_path) as Texture2D
		streaming.erase(filename)
	elif defer:
		if streaming.size()<STREAM_LIMIT and _request_texture(path):
			streaming[filename] = _request_texture(mask_path)
		return {}
	else:
		texture = _load_texture(path)
		mask = _load_texture(mask_path)
	var expected: Vector2i = atlas_size(filename)
	if texture==null or Vector2i(texture.get_size())!=expected:
		sheets[filename] = {}
		return {}
	var bound_mask: Texture2D = mask if mask!=null and Vector2i(mask.get_size())==expected else null
	var bytes: int = expected.x*expected.y*4*(1 if bound_mask==null else 2)
	sheets[filename] = {
		"texture":texture,
		"mask_texture":bound_mask,
		"bytes":bytes
	}
	sheet_order.append(filename)
	sheet_bytes += bytes
	while sheet_bytes>SHEET_BUDGET and sheet_order.size()>1:
		var oldest: String = sheet_order.pop_front()
		sheet_bytes -= int(sheets[oldest].bytes)
		sheets.erase(oldest)
	return sheets[filename]

static func _load_texture(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null

static func _request_texture(path: String) -> bool:
	return ResourceLoader.exists(path,"Texture2D") and ResourceLoader.load_threaded_request(path,"Texture2D")==OK

static func _custom_cel(sheet: Dictionary, data: Dictionary, filename: String, actor: String,
		pose: String, region: Rect2i, logical: Vector2i) -> Texture2D:
	var key: String = "%s:%s:%s" % [filename,region.position,str(data.values())]
	if palettes.has(key):
		return palettes[key]
	if not source_images.has(filename):
		var mask_texture: Texture2D = sheet.mask_texture
		source_images[filename] = {
			"image":AvatarArtwork.motion_image(sheet.texture),
			"mask":AvatarArtwork.motion_image(mask_texture) if mask_texture!=null else null
		}
		image_order.append(filename)
		if image_order.size()>IMAGE_LIMIT:
			source_images.erase(image_order.pop_front())
	var source: Dictionary = source_images[filename]
	var image: Image = source.image.get_region(region)
	var mask: Image = source.mask.get_region(region) if source.mask!=null else null
	var fit: Dictionary = _frame_fitting(actor,pose,logical)
	# Appearance is composited on this complete drawing once, before it is displayed.
	var texture: Texture2D = ImageTexture.create_from_image(AvatarArtwork.custom_motion_cel(data,image,mask,logical.y,fit))
	palettes[key] = texture
	palette_order.append(key)
	if palette_order.size()>PALETTE_LIMIT:
		palettes.erase(palette_order.pop_front())
	return texture

static func _frame_fitting(actor: String, pose: String, slot: Vector2i) -> Dictionary:
	if not fittings_loaded:
		var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(FITTINGS)) if FileAccess.file_exists(FITTINGS) else null
		if index is Dictionary:
			fitting_index = index
		fittings_loaded = true
	var sequence: Variant = fitting_index.get(actor,{}).get(pose,{})
	if sequence is Dictionary:
		var authored: Variant = sequence.get("%d:%d" % [slot.y,slot.x])
		if authored is Dictionary:
			return authored
	return {}

func advance(pose: String, distance: float, cycle_length: float, delta: float, reset: bool) -> void:
	if reset or pose not in ["walk","run","idle"]:
		clip = ""
		phase = 0.0
		settle_duration = 0.0
		return
	if pose in ["walk","run"]:
		if clip.is_empty():
			clip = "walk"
			phase = PASSING
		var previous: float = phase
		phase += distance/cycle_length
		if floori(previous*2.0)!=floori(phase*2.0):
			clip = pose
		settle_duration = 0.0
		return
	if clip.is_empty():
		return
	if settle_duration==0.0:
		settle_elapsed = 0.0
		settle_from = phase
		# Both heel strike and passing are painted support poses, one per quarter cycle.
		var contact: float = floorf(phase*4.0)*0.25
		settle_target = phase if phase-contact<FRAME_HOLD else contact+0.25
		settle_duration = lerpf(0.062,0.118,clampf((settle_target-phase)*6.0,0.0,1.0))
	settle_elapsed += delta
	var weight: float = smoothstep(0.0,settle_duration,settle_elapsed)
	phase = lerpf(settle_from,settle_target,weight)
	if settle_elapsed>=settle_duration:
		clip = ""
		settle_duration = 0.0
