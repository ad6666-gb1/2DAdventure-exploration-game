extends SceneTree

const HEIGHT_METRES: Dictionary = {
	"door":Vector2(2.58,2.68), "wall":Vector2(2.72,2.85), "window":Vector2(2.72,2.85),
	"shelf":Vector2(0.75,1.44), "counter":Vector2(0.86,1.90), "station":Vector2(0.63,2.10),
	"facility":Vector2(0.36,1.16), "bed":Vector2(0.51,1.38), "storage":Vector2(0.38,0.69),
	"sign":Vector2(0.71,1.49), "board":Vector2(0.93,1.72), "trap":Vector2(0.15,0.40),
	"decor":Vector2(0.19,1.83),
}

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var art: Script = load("res://src/ui/world_art.gd")
	if art == null:
		printerr("FAIL grounded presentation rules were not loaded")
		quit(1)
		return
	var spec: Dictionary = {"grid_size":[2,1],"kind":"station","category":"production","free_place":false}
	var bottom: Vector2 = art.call("building_contact",spec,Vector2(48,48),0)
	var rotated: Vector2 = art.call("building_contact",spec,Vector2(48,48),1)
	if bottom != Vector2(64,57) or rotated != Vector2(48,89):
		printerr("FAIL rotated workbench is not aligned with its occupied ground: ",bottom," / ",rotated)
		quit(1)
		return
	var beds: Dictionary = {"kind":"bed","category":"decor","grid_size":[1,1],"free_place":true}
	if float(art.call("building_height",beds)) >= 44:
		printerr("FAIL a single bed is visually as tall as a standing farmer")
		quit(1)
		return
	var fitted: Vector2 = art.call("sprite_scale",Vector2(240,120),Vector2(55,35))
	if not fitted.is_equal_approx(Vector2(55.0/240.0,55.0/240.0)):
		printerr("FAIL fit must preserve aspect and obey footprint width")
		quit(1)
		return
	var footing: String = WorldArt.foundation_surface(spec,"grass",false)
	var pressure: Rect2 = WorldArt.contact_patch(spec,bottom,44.0)
	var keeps_paving: bool = WorldArt.foundation_surface(spec,"grass",true)=="grass"
	var avoids_water: bool = WorldArt.foundation_surface(spec,"water",false)=="water"
	if footing!="footing_stone" or not keeps_paving or not avoids_water or not pressure.has_point(bottom):
		printerr("FAIL foundation and contact patch must share the occupied ground and preserve existing floors")
		quit(1)
		return
	var config: Node = root.get_node("ConfigDB")
	var placements: int = 0
	for table: String in ["items","buildings","enemies","crops","npcs"]:
		for record: Dictionary in config.call("rows",table):
			if table == "npcs" and record.type == "order":
				continue
			var path: String = art.call("catalog_path",table,record)
			var resource: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
			if resource == null or resource.get_height() < 16:
				printerr("FAIL missing catalog artwork ",table,"/",record.id)
				quit(1)
				return
			if table == "npcs" and (resource.get_height() < 220 or resource.get_width() < 145):
				printerr("FAIL dialogue portrait has insufficient detail at display size: ",record.id)
				quit(1)
				return
			if table=="npcs":
				var sprite_path: String = PaintedAvatar.ART+"%s_field.png" % record.id
				if not ResourceLoader.exists(sprite_path,"Texture2D"):
					printerr("FAIL missing painted Q sprite for ",record.id)
					quit(1)
					return
				for direction: int in range(3):
					var view: Texture2D = AvatarArtwork.figure(AvatarArt.npc_style(record.id),direction,record.id)
					if view==null or view.get_height()!=AvatarArtwork.SIZE.y or view.get_width()<AvatarArtwork.SIZE.x:
						printerr("FAIL missing aligned islander view ",record.id," / ",direction)
						quit(1)
						return
			if table == "buildings":
				for rotation: int in range(4):
					if WorldArt.lying_flat(record):
						if not _flat_placement(record,rotation):
							quit(1)
							return
						placements += 1
						continue
					var variants: Array = [false,true] if record.kind=="door" else [false]
					for open: bool in variants:
						if not _placement(record,rotation,open):
							quit(1)
							return
						placements += 1
	for style: String in ["rail","low_wall"]:
		for direction: int in range(4):
			if not _placement(config.call("entry","buildings","wood_wall"),direction,false,style):
				quit(1)
				return
			placements += 1
	if not _grounded_scenery():
		quit(1)
		return
	if not _furniture_scale(config):
		quit(1)
		return
	if not _creature_scale(config):
		quit(1)
		return
	var cottage: Texture2D = load(WorldArt.HOME_SHELTER_ART) as Texture2D
	if cottage==null:
		printerr("FAIL missing full home shelter")
		quit(1)
		return
	var cottage_fit: Vector2 = WorldArt.sprite_scale(cottage.get_size(),Vector2(WorldArt.HOME_SHELTER_WIDTH,WorldArt.HOME_SHELTER_HEIGHT))
	var home_size: Vector2 = Vector2(WorldArt.visible_sprite_box(cottage).size)*cottage_fit/WorldArt.PIXELS_PER_METRE
	if home_size.x<5.70 or home_size.x>6.70 or home_size.y<5.60 or home_size.y>6.10:
		printerr("FAIL the complete house is out of human scale: ",home_size)
		quit(1)
		return
	print("PASS ",placements," placement views including floor layers, opened doors, garden rails and cabin walls")
	print("PASS measured doorway openings, human-scale fixtures, tower, house and creature envelopes")
	quit()

func _flat_placement(spec: Dictionary, rotation: int) -> bool:
	var tile_center: Vector2 = Vector2(144,176)
	var area: Vector2 = WorldArt.floor_size(spec,rotation)
	var valid: bool = WorldArt.building_contact(spec,tile_center,rotation)==tile_center
	valid = valid and WorldArt.foundation_surface(spec,"grass",false)=="grass"
	valid = valid and area.x>0.0 and area.y>0.0
	if spec.kind=="floor":
		valid = valid and area==WorldArt.footprint_size(spec,rotation)*WorldArt.CELL
	elif rotation==0:
		var rug: Texture2D = load(WorldArt.building_sprite(spec,rotation)) as Texture2D
		var image: Image = rug.get_image()
		if image.is_compressed():
			image.decompress()
		var silhouette: Rect2i = image.get_used_rect()
		for row: int in range(silhouette.position.y,silhouette.end.y):
			if not image.get_region(Rect2i(silhouette.position.x,row,silhouette.size.x,1)).get_used_rect().has_area():
				printerr("FAIL ungrounded neighboring pixels in rug ",spec.id)
				return false
	if not valid:
		printerr("FAIL floor or rug is offset from ground ",spec.id," / ",rotation)
	return valid

func _placement(spec: Dictionary, rotation: int, open: bool, style: String="") -> bool:
	var texture: Texture2D = load(WorldArt.building_sprite(spec,rotation,open,style)) as Texture2D
	if texture==null:
		printerr("FAIL missing orientation ",spec.id," ",rotation," ",open)
		return false
	var frame: Vector2 = texture.get_size()
	var box: Rect2i = WorldArt.visible_sprite_box(texture)
	var scale: Vector2 = WorldArt.building_scale(box,spec,rotation,style)
	var tile: Vector2i = Vector2i(4,5)
	var manager: Node = root.get_node("ZoneManager")
	var anchor: Vector2 = WorldArt.building_contact(spec,manager.call("center",tile),rotation)
	var actual: Vector2 = anchor + (WorldArt.grounded_offset(frame,box)-frame*0.5+Vector2(box.get_center().x,box.end.y))*scale
	if not actual.is_equal_approx(anchor):
		printerr("FAIL airborne sprite anchor ",spec.id," ",rotation)
		return false
	var placement: Script = load("res://src/systems/building/construction.gd")
	if not placement.call("footprint",spec,tile,rotation).has(manager.call("tile_at",anchor)):
		printerr("FAIL anchor outside occupied footprint ",spec.id," ",rotation)
		return false
	if not WorldArt.contact_patch(spec,anchor,float(box.size.x)*scale.x,style).has_point(actual):
		printerr("FAIL rendered base falls outside its contact shadow ",spec.id," ",rotation)
		return false
	var metres: float = float(box.size.y)*scale.y/WorldArt.PIXELS_PER_METRE
	if not style.is_empty():
		if metres<0.6 or metres>1.10:
			printerr("FAIL cutaway or garden rail does not retain its reduced visible height ",style)
			return false
	else:
		var target: Vector2 = HEIGHT_METRES.get(spec.kind,Vector2(0.25,1.16))
		if str(spec.id).ends_with("_tower"):
			target = Vector2(4.20,4.95)
		if metres<target.x or metres>target.y:
			printerr("FAIL object scale in metres ",spec.id," / ",rotation," / ",open," / ",metres)
			return false
		if open and spec.kind=="door" and posmod(rotation,2)==0 and not _check_opening(texture,box,scale,str(spec.id)):
			return false
	return true

func _check_opening(texture: Texture2D,box: Rect2i,scale: Vector2,id: String) -> bool:
	# Measure the painted void rather than the outside of the lintel.
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	var x: int = box.get_center().x
	var y: int = box.position.y+roundi(box.size.y*0.62)
	var left: int = x
	var right: int = x
	while left>box.position.x and image.get_pixel(left-1,y).a<0.36:
		left -= 1
	while right<box.end.x and image.get_pixel(right,y).a<0.36:
		right += 1
	while y>box.position.y and image.get_pixel(x,y-1).a<0.36:
		y -= 1
	var aperture: Vector2 = Vector2((right-left)*scale.x,(box.end.y-y)*scale.y)/WorldArt.PIXELS_PER_METRE
	if aperture.x<0.80 or aperture.x>1.0 or aperture.y<1.94 or aperture.y>2.22:
		printerr("FAIL painted aperture does not leave adult passage ",id," / ",aperture)
		return false
	return true

func _furniture_scale(catalog: Node) -> bool:
	var dimensions: Dictionary = {}
	for id: String in ["stool","bench","chair","lantern","vase","counter","counter_grand","carpenter","smelter","bed","bedroll","workbench"]:
		var row: Dictionary = catalog.call("entry","buildings",id)
		var front: Vector2 = _painted_dimensions(row,0)
		dimensions[id] = front
		if id in ["carpenter","smelter"] and _painted_dimensions(row,1).y<front.y*0.86:
			printerr("FAIL rotated workshop fixture became too short ",id)
			return false
	if dimensions.bench.x<dimensions.stool.x*1.45 or dimensions.chair.y<dimensions.stool.y*1.50:
		printerr("FAIL bench and chair proportions are too close to the stool")
		return false
	if dimensions.lantern.y>WorldArt.PIXELS_PER_METRE*0.47 or dimensions.vase.y>WorldArt.PIXELS_PER_METRE*0.48:
		printerr("FAIL a small decorative object is too large")
		return false
	if dimensions.counter_grand.x<dimensions.counter.x*1.13 or dimensions.counter_grand.y<dimensions.counter.y:
		printerr("FAIL the larger market stall reads as smaller than the basic one")
		return false
	if dimensions.bed.x<WorldArt.PIXELS_PER_METRE*2.0 or dimensions.bedroll.x<WorldArt.PIXELS_PER_METRE*1.90:
		printerr("FAIL the sleeping surface is shorter than an adult")
		return false
	if dimensions.workbench.y<WorldArt.PIXELS_PER_METRE*0.79 or dimensions.workbench.y>WorldArt.PIXELS_PER_METRE*1.04:
		printerr("FAIL the workbench does not meet a usable standing work height")
		return false
	return true

func _painted_dimensions(row: Dictionary, direction: int) -> Vector2:
	var texture: Texture2D = load(WorldArt.building_sprite(row,direction)) as Texture2D
	var box: Rect2i = WorldArt.visible_sprite_box(texture)
	return Vector2(box.size)*WorldArt.building_scale(box,row,direction)

func _creature_scale(catalog: Node) -> bool:
	var rows: Array = catalog.call("rows","enemies")
	if rows.size()!=WorldArt.ENEMY_METRES.size():
		printerr("FAIL species without an authored display size")
		return false
	for row: Dictionary in rows:
		if not WorldArt.ENEMY_METRES.has(row.id):
			printerr("FAIL species without an authored display size ",row.id)
			return false
		var height: float = WorldArt.enemy_height(row)/WorldArt.PIXELS_PER_METRE
		if height<0.45 or height>3.55 or (row.is_boss and height<2.5):
			printerr("FAIL creature envelope out of frame ",row.id," / ",height)
			return false
	for role: String in ["looter","raider_runner","raider_hex","ruins_elite","void_elite"]:
		var row: Dictionary = catalog.call("entry","enemies",role)
		var ratio: float = WorldArt.enemy_height(row)/WorldArt.HERO_HEIGHT
		if ratio<0.92 or ratio>1.12:
			printerr("FAIL upright creature does not share adult human proportions ",role)
			return false
	var mammoth: Dictionary = catalog.call("entry","enemies","mammoth")
	var hare: Dictionary = catalog.call("entry","enemies","hare")
	if WorldArt.enemy_height(mammoth)<WorldArt.HERO_HEIGHT*1.78 or WorldArt.enemy_height(hare)>WorldArt.HERO_HEIGHT*0.40:
		printerr("FAIL wild animal proportions relative to an adult")
		return false
	return true

func _grounded_scenery() -> bool:
	var paths: Dictionary = {"res://assets/sprites/tiles/portal.png":Vector2(80,108)}
	for biome: String in WorldArt.BIOME_INDEX:
		for kind: String in ["tree","rock","bush","flowers"]:
			for sample: int in range(16):
				var key: String = "%d,12" % sample
				paths[WorldArt.prop_path(kind,biome,key)] = WorldArt.prop_limits(kind,key)
	var catalog: Node = root.get_node("ConfigDB")
	for item: Dictionary in catalog.call("rows","items"):
		paths[WorldArt.catalog_path("items",item)] = Vector2(16,16)
	var anchor: Vector2 = Vector2(144,181)
	for path: String in paths:
		var texture: Texture2D = load(path) as Texture2D
		if texture==null:
			printerr("FAIL missing grounded art ",path)
			return false
		var box: Rect2i = WorldArt.visible_sprite_box(texture)
		var rect: Rect2 = WorldArt.grounded_rect(anchor,texture.get_size(),box,paths[path])
		var actual: Vector2 = rect.position+Vector2(box.get_center().x,box.end.y)*rect.size/texture.get_size()
		if not actual.is_equal_approx(anchor):
			printerr("FAIL scenery or pickup base misses its ground anchor ",path)
			return false
	return true

