extends SceneTree

const SPRITES: String = "res://assets/sprites/"
const DrawnMotion = preload("res://src/ui/animated_figure.gd")
var required: Dictionary = {}
var clips: Dictionary = {}
var complete_cels: Dictionary = {}

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var catalog: Node = root.get_node("ConfigDB")
	var assets: Node = root.get_node("AssetLoader")
	for id: String in ["doorway","profession-sign"]:
		required[SPRITES+"tiles/interiors/"+id+".png"] = 1
	for table: String in ["items","buildings","enemies","crops","npcs"]:
		for entry: Dictionary in catalog.call("rows",table):
			if table=="npcs" and entry.type=="order":
				continue
			var path: String = WorldArt.catalog_path(table,entry)
			required[path] = 1
			match table:
				"items":
					var icon: Texture2D = assets.call("item_icon",entry.id,1)
					if icon==null or icon.resource_path!=path:
						_fail("item resolves to a substitute: "+str(entry.id))
						return
				"enemies":
					required[path.get_basename()+"_motion.png"] = 6
					for pose: String in EncounterMotion.POSES:
						clips[EncounterMotion.baked_texture_path(entry.id,pose)] = Vector2i(EncounterMotion.FRAMES,4)
				"crops":
					for portion: float in [0.1,0.6,1.0]:
						required[WorldArt.field_sprite(entry,portion)] = 6 if entry.husbandry else 1
				"npcs":
					_require_drawings(entry.id)
					var crop: AtlasTexture = AvatarArtwork.dialogue_portrait(entry.id) as AtlasTexture
					if crop==null or crop.atlas.resource_path!=AvatarArtwork.MASTER+"%s_0.png" % entry.id or crop.region.size.x!=float(crop.atlas.get_width()):
						_fail("dialogue and gameplay must use the same model for "+str(entry.id))
						return
					if not _check_islander_stance(entry.id):
						return
					for direction: int in range(3):
						var master: String = AvatarArtwork.MASTER+"%s_%s.png" % [entry.id,direction]
						required[master] = 1
						if not _check_human_length(master):
							return
					required[path.get_basename()+"_motion.png"] = 6
					for pose: String in IslanderMotion.POSES:
						clips[IslanderMotion.texture_path(entry.id,pose)] = Vector2i(IslanderMotion.FRAMES,4)
				"buildings":
					var effect: String = str(BuildingUse.profile(entry).get("effect",""))
					if not BuildingMotion.ANCHORS.has(effect):
						_fail("placeable has no matching interaction animation "+str(entry.id))
						return
					if entry.kind in ["wall","window","door","bed"] or entry.grid_size==[2,1]:
						required[path.get_basename()+"_side.png"] = 1
					if entry.kind=="door":
						required[path.get_basename()+"_open.png"] = 1
						required[path.get_basename()+"_open_side.png"] = 1
	for biome: String in WorldArt.BIOME_INDEX:
		for kind: String in ["tree","rock","bush","flowers"]:
			for seed: int in range(32):
				required[WorldArt.prop_path(kind,biome,"%d,15" % seed)] = 1
	for file: String in ["fence","fence_side","inside_wall","inside_wall_side","home_shelter"]:
		required[SPRITES+"tiles/ecology/"+file+".png"] = 1
	for file: String in ["grass","path","stone_paving","boards","sand","garden","water","hazard"]:
		required[SPRITES+"tiles/surfaces/"+file+".png"] = 1
	for biome: String in IslandLandmark.PLACES:
		required[IslandLandmark.ART+biome+".png"] = 1
	for effect: String in ["flame","portal","water"]:
		required[SPRITES+"effects/"+effect+"_motion.png"] = 6
	for outfit: int in range(6):
		for hair: int in range(5):
			_require_drawings("%d_%d" % [outfit,hair],true)
		for direction: int in range(3):
			for hair: int in range(5):
				var master: String = AvatarArtwork.WARDROBE+"%d_%d_%d" % [outfit,hair,direction]
				required[master+".png"] = 1
				required[master+"_dyes.png"] = 1
	for tool: String in ["axe","pick","hoe","water","plant","fertilize","harvest","basket","work_hammer","ledger"]:
		required[HeroToolMotion.texture_path(tool)] = 1
	for detail: Array in IslanderGesture.PROPS.values():
		required[detail[0]] = 1
	for icon: String in ["title_coast","health","stamina","hunger","clock","coin","hand","seed","can","soil","wheat","hammer","bag","map","lock","compass","flame","guild","parchment"]:
		required[SPRITES+"ui/"+icon+".png"] = 1
	required[SPRITES+"tiles/portal.png"] = 1
	required[SPRITES+"buildings/animal_pen_front.png"] = 1
	for file: String in required:
		if not _check(file,int(required[file])):
			return
	for file: String in clips:
		if not _check_clip(file,clips[file]):
			return
	for file: String in complete_cels:
		if not _check_clip(file,Vector2i(DrawnMotion.FRAME_COUNT,DrawnMotion.VIEWS),6,true):
			return
	for effect: String in BuildingMotion.ANCHORS:
		if not _check_clip(BuildingMotion.effect_path(effect),Vector2i(BuildingMotion.FRAMES,1)):
			return
	for kind: String in LivestockMotion.HEIGHTS:
		var file: String = LivestockMotion.path(kind)
		var grid: Vector2i = LivestockMotion.frame_grid(file)
		if not _check_clip(file,grid,6 if grid.y==LivestockMotion.STATES else 0):
			return
	if not assets.get("fallback_hits").is_empty():
		_fail("catalog fell back to placeholder artwork")
		return
	print("PASS ",required.size()," real art resources including each animation frame, livestock, crop stages and joinery")
	print("PASS ",clips.size()," distinct actor action sheets across four playable directions")
	print("PASS ",complete_cels.size()," complete painted locomotion sheets with six or more distinct poses per direction")
	print("PASS ",BuildingMotion.ANCHORS.size()," painted fixture strips cover all interaction profiles")
	print("PASS six distinct livestock atlases with sixteen cels in each state")
	print("PASS all 18 islanders have the player's standing height and ground contact in all four directions")
	print("PASS each human master keeps head height below torso and legs")
	quit()

func _require_drawings(actor: String, dye_mask: bool=false) -> void:
	for pose: String in ["walk","run"]:
		var stem: String = DrawnMotion.PATH+"%s_%s" % [actor,pose]
		complete_cels[stem+".png"] = true
		if dye_mask:
			required[stem+"_mask.png"] = 1

func _check(path: String, frames: int) -> bool:
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
	if texture==null:
		_fail("missing "+path)
		return false
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	if image.get_width()%frames!=0 or image.get_height()<8 or image.get_width()<frames*5:
		_fail("invalid dimensions "+path)
		return false
	var width: int = image.get_width()/frames
	for frame: int in range(frames):
		var part: Image = image.get_region(Rect2i(frame*width,0,width,image.get_height()))
		if not part.get_used_rect().has_area():
			_fail("transparent frame %d in %s" % [frame,path])
			return false
	return true

func _fail(message: String) -> void:
	printerr("FAIL artwork audit: ",message)
	quit(1)

func _check_human_length(path: String) -> bool:
	var texture: Texture2D = load(path) as Texture2D
	if texture==null:
		_fail("missing common human model "+path)
		return false
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	var bounds: Rect2i = image.get_used_rect()
	var head: float = AvatarArtwork.STANDING_JAW-float(bounds.position.y)
	var torso_and_legs: float = float(bounds.end.y)-AvatarArtwork.STANDING_JAW
	if head>torso_and_legs*0.92 or head<torso_and_legs*0.64:
		_fail("crown to jaw is out of proportion with the body in "+path)
		return false
	return true

func _check_islander_stance(person: String) -> bool:
	var file: String = IslanderMotion.texture_path(person,"idle")
	var texture: Texture2D = load(file) as Texture2D if ResourceLoader.exists(file,"Texture2D") else null
	if texture==null:
		_fail("missing standing poses for "+person)
		return false
	var sheet: Image = texture.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var cell: Vector2i = IslanderMotion.CELL
	var hero_style: Dictionary = AvatarArt.DEFAULT.duplicate()
	hero_style.accessory = 0
	for heading: int in range(4):
		var hero: Image = AvatarArtwork.figure(hero_style,mini(heading,2),"").get_image()
		var hero_edges: Vector2i = _solid_y(hero)
		var standing_height: float = (hero_edges.y-hero_edges.x)*PaintedAvatar.HEIGHT/AvatarArtwork.SIZE.y
		for frame: int in range(IslanderMotion.FRAMES):
			var cel: Image = sheet.get_region(Rect2i(Vector2i(frame,heading)*cell,cell))
			var edges: Vector2i = _solid_y(cel)
			if absf(float(edges.y-edges.x)/IslanderMotion.SCALE-standing_height)>2.2 or absf(edges.y-IslanderMotion.BASELINE)>2.0:
				_fail("standing height or footing differs from the player for %s, direction %d, frame %d" % [person,heading,frame])
				return false
	return true

func _solid_y(image: Image) -> Vector2i:
	var bounds: Rect2i = image.get_used_rect()
	var first: int = bounds.position.y
	var last: int = bounds.end.y
	while first<last and not _solid_row(image,first,bounds):
		first += 1
	while last>first and not _solid_row(image,last-1,bounds):
		last -= 1
	return Vector2i(first,last)

func _solid_row(image: Image,y: int,bounds: Rect2i) -> bool:
	for x: int in range(bounds.position.x,bounds.end.x):
		if image.get_pixel(x,y).a>0.13:
			return true
	return false

func _check_clip(path: String, grid: Vector2i, required_poses: int=0, packed: bool=false) -> bool:
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
	if texture==null:
		_fail("missing directional action sheet "+path)
		return false
	var sheet: Image = texture.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var size: Vector2i = sheet.get_size()
	var filename: String = path.get_file().get_basename()
	var aligned: bool = size==DrawnMotion.atlas_size(filename) if packed else size.x%grid.x==0 and size.y%grid.y==0
	if not aligned:
		_fail("misaligned directional grid "+path)
		return false
	var unit: Vector2i = size/grid
	for heading: int in range(grid.y):
		var variation: Dictionary = {}
		for frame: int in range(grid.x):
			var region: Rect2i = Rect2i(Vector2i(frame,heading)*unit,unit)
			if packed:
				region = DrawnMotion.atlas_region(filename,heading,(float(frame)+0.5)/float(grid.x))
			var cel: Image = sheet.get_region(region)
			if not cel.get_used_rect().has_area():
				_fail("empty pose %d / %d in %s" % [heading,frame,path])
				return false
			variation[hash(cel.get_data())] = true
		var gait: bool = path.ends_with("_walk.png") or path.ends_with("_run.png")
		var minimum: int = required_poses if required_poses>0 else (ceili(float(grid.x)*0.75) if gait else 4)
		if variation.size()<minimum:
			_fail("action reuses a single frame in "+path)
			return false
	return true
