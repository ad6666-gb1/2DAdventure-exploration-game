extends SceneTree

const PAPER: Color = Color("#e9e0ca")
const INK: Color = Color("#413c31")
const GRID: Color = Color("#948773")
const ACCENT: Color = Color("#627c6c")
const CONTACT: Color = Color("#9f5e46")

class GroundPlan extends Node2D:
	var people: Array[Dictionary] = []
	var catalog: Node
	var textures: Dictionary = {}
	var introduction: bool = false
	var page_number: int = 0

	func _draw() -> void:
		var dimensions: Vector2 = get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO,dimensions),PAPER)
		if introduction:
			_proportions()
			return
		_text(Vector2(36,55),"可放置物接地图 · %d" % page_number,31)
		_text(Vector2(36,86),"每格 1 米 · 四个摆放方向 · 赭点是实机接地点",15)
		for i: int in range(people.size()):
			var row: Dictionary = people[i]
			var corner: Vector2 = Vector2(32+(i%4)*354,111+(i/4)*179)
			draw_rect(Rect2(corner,Vector2(340,167)),Color("#e0d6bf"))
			draw_rect(Rect2(corner,Vector2(340,167)),GRID,false,0.6)
			_text(corner+Vector2(12,24),str(row.name),15)
			for rotation: int in range(4):
				_sample(row,corner+Vector2(9+rotation*82,139),rotation,0.70)
				_text(corner+Vector2(34+rotation*82,159),"%d°" % (rotation*90),11,MUTED)

	const MUTED: Color = Color("#706958")

	func _proportions() -> void:
		_text(Vector2(40,61),"灰帆岛 · 房屋与物件比例",38)
		_text(Vector2(40,92),"同一比例尺 · 32 世界像素 = 1 米 · 以身高约 1.69 米的角色为参照",19)
		var scale: float = 1.78
		var line: float = 521.0
		for level: int in range(7):
			var y: float = line-float(level)*WorldArt.PIXELS_PER_METRE*scale
			draw_dashed_line(Vector2(80,y),Vector2(1380,y),Color(GRID,0.60),1.0,5.0)
			_text(Vector2(40,y+4),"%d 米" % level,12)
		var cottage: Texture2D = _texture(WorldArt.HOME_SHELTER_ART)
		var house_point: Vector2 = Vector2(288,line)
		var cottage_box: Rect2i = _box(cottage)
		var cottage_fit: Vector2 = WorldArt.sprite_scale(cottage.get_size(),Vector2(WorldArt.HOME_SHELTER_WIDTH,WorldArt.HOME_SHELTER_HEIGHT))
		_upright(cottage,house_point,cottage_fit*scale)
		_mark(house_point,25)
		_text(house_point+Vector2(-67,34),"家园小屋 · %.2f 米" % (float(cottage_box.size.y)*cottage_fit.y/WorldArt.PIXELS_PER_METRE),17)
		var hero_point: Vector2 = Vector2(574,line)
		AvatarArt.draw_at(self,AvatarArt.DEFAULT,hero_point,AvatarArt.WORLD_SCALE*scale)
		_mark(hero_point,12)
		_text(hero_point+Vector2(-48,34),"人物 · 1.69 米",17)
		var examples: Array[String] = ["wood_door","workbench","shelf","arrow_tower"]
		for i: int in range(examples.size()):
			var spec: Dictionary = catalog.call("entry","buildings",examples[i])
			var p: Vector2 = Vector2(725+i*185,line)
			var artwork: Texture2D = _texture(WorldArt.building_sprite(spec,0,examples[i]=="wood_door"))
			var box: Rect2i = _box(artwork)
			var fit: Vector2 = WorldArt.building_scale(box,spec,0)
			_upright(artwork,p,fit*scale)
			_mark(p,18)
			_text(p+Vector2(-58,34),"%s · %.2f 米" % [spec.name,float(box.size.y)*fit.y/WorldArt.PIXELS_PER_METRE],16)
		draw_line(Vector2(40,580),Vector2(1402,580),GRID,1.0)
		_text(Vector2(40,623),"门的轴线、铺地与家具比例",24)
		var below: Array[String] = ["wood_door","carpet","lantern","stool","chair","bench","desk","bed"]
		for i: int in range(below.size()):
			var spec: Dictionary = catalog.call("entry","buildings",below[i])
			var p: Vector2 = Vector2(88+i*170,820)
			_sample(spec,p,1,1.5,below[i]=="wood_door")
			_text(p+Vector2(5,54),str(spec.name),16)

	func _sample(spec: Dictionary, corner: Vector2, rotation: int, zoom: float, open: bool=false) -> void:
		var contact: Vector2 = corner+Vector2(16,0)*zoom
		var p: Vector2 = contact-WorldArt.building_contact(spec,Vector2.ZERO,rotation)*zoom
		var footprint: Vector2 = WorldArt.footprint_size(spec,rotation)
		for y: int in range(int(footprint.y)):
			for x: int in range(int(footprint.x)):
				var grid: Rect2 = Rect2(p+Vector2((x-0.5)*32.0,(y-0.5)*32.0)*zoom,Vector2.ONE*32.0*zoom)
				draw_rect(grid,Color(ACCENT,0.16))
				draw_rect(grid,Color(ACCENT,0.46),false,0.7)
		var texture: Texture2D = _texture(WorldArt.building_sprite(spec,rotation,open))
		if WorldArt.lying_flat(spec):
			var size: Vector2 = WorldArt.floor_size(spec,rotation)*zoom
			draw_set_transform(contact,0.0 if spec.kind=="floor" else PI*0.5*rotation)
			draw_texture_rect(texture,Rect2(-size*0.5,size),false)
			draw_set_transform(Vector2.ZERO)
		else:
			var mirror: bool = rotation>=2 and spec.kind in ["shelf","storage","counter","decor","bed"]
			_upright(texture,contact,WorldArt.building_scale(_box(texture),spec,rotation)*zoom,mirror)
		_mark(contact,10.0*zoom)

	func _texture(path: String) -> Texture2D:
		if not textures.has(path):
			textures[path] = load(path) as Texture2D
		return textures[path]

	var boxes: Dictionary = {}

	func _box(texture: Texture2D) -> Rect2i:
		if not boxes.has(texture):
			boxes[texture] = WorldArt.visible_sprite_box(texture)
		return boxes[texture]

	func _upright(texture: Texture2D, p: Vector2, fit: Vector2, mirror: bool=false) -> void:
		var frame: Vector2 = texture.get_size()
		var top: Vector2 = p+(WorldArt.grounded_offset(frame,_box(texture))-frame*0.5)*fit
		if mirror:
			draw_set_transform(top+Vector2(frame.x*fit.x,0),0,Vector2(-1,1))
			draw_texture_rect(texture,Rect2(Vector2.ZERO,frame*fit),false)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_texture_rect(texture,Rect2(top,frame*fit),false)

	func _mark(at: Vector2, width: float) -> void:
		draw_line(at-Vector2(width,0),at+Vector2(width,0),Color(CONTACT,0.78),1.2,true)
		draw_circle(at,2.1,CONTACT,true,-1,true)

	func _text(at: Vector2, value: String, size: int, tint: Color=INK) -> void:
		draw_string(ThemeDB.fallback_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,tint)

func _initialize() -> void:
	call_deferred("_render")

func _render() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass an output directory for the placement drawings")
		quit(1)
		return
	var destination: String = args[0]
	DirAccess.make_dir_recursive_absolute(destination)
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1450,936)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var artist: GroundPlan = GroundPlan.new()
	var database: Node = root.get_node("ConfigDB")
	artist.catalog = database
	canvas.add_child(artist)
	artist.introduction = true
	if not await _write(canvas,artist,destination.path_join("00-比例与地面.png")):
		quit(1)
		return
	artist.introduction = false
	canvas.size = Vector2i(1450,1552)
	var objects: Array = database.call("rows","buildings")
	var count: int = 32
	for page: int in range(ceili(float(objects.size())/count)):
		artist.people.assign(objects.slice(page*count,(page+1)*count))
		artist.page_number = page+1
		if not await _write(canvas,artist,destination.path_join("%02d-四向接地.png" % (page+1))):
			quit(1)
			return
	print("PASS ",objects.size()," items rendered in four orientations on their gameplay anchors")
	quit()

func _write(canvas: SubViewport, artist: GroundPlan, path: String) -> bool:
	artist.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var picture: Image = canvas.get_texture().get_image()
	if picture.is_empty() or picture.save_png(path)!=OK:
		printerr("Failed to save the placement drawing ",path)
		return false
	return true

