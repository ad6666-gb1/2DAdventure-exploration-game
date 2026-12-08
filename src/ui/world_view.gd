class_name IslandView
extends Node2D

signal contact_cue(kind: String)

const INK: Color = Color("#202c27")
const PARCHMENT: Color = Color("#fff0ce")
const GOLD: Color = Color("#f2c678")
const WARM: Color = Color("#e48255")
const PROP_CHUNK: float = 256.0
const DOCK_SKIFF: String = "res://assets/sprites/ui/arrival_sail.png"
const BattleCues = preload("res://src/ui/battle_cues.gd")
var view: Dictionary = {}
var camera: Camera2D
var painted_terrain: PaintedTerrain
var sprites: Node2D
var grass_material: ShaderMaterial
var selection: Vector2 = Vector2.ZERO
var combat_aim: Vector2 = Vector2.INF
var aim_solution: Dictionary = {}
var aim_sample: Vector2 = Vector2.INF
var aim_sample_origin: Vector2 = Vector2.INF
var aim_sample_at: float = -1.0
var last_contact_seq: int = -1
var selecting: bool = false
var selection_spec: Dictionary = {}
var selection_rot: int = 0
var selection_kind: String = ""
var selection_instance: String = ""
var selection_start: Vector2 = Vector2.INF
var selection_error: String = ""
var patrol_preview: PackedVector2Array = PackedVector2Array()
var claim_area: Rect2
var construction_marks: Array[Dictionary] = []
var construction_rotation: int = 0
var visible_art: Dictionary = {}
var avatars: Dictionary = {}
var brightness: float = 0.77
var reduced_motion: bool = false
var ground_contacts: Dictionary = {}
var prop_art: Dictionary = {}
var prop_grid: Dictionary = {}
var prop_source: Dictionary = {}
var prop_positions: Dictionary = {}
var prop_total: int = -1
var terrain_footings: Dictionary = {}
var footing_refresh: float = 0.0
var contact_shadow: ImageTexture
var clock: float = 0.0
var motion: WorldMotion
var motion_blend: float = 1.0
var entries: Dictionary = {}
var animators: Dictionary = {}
var live: Dictionary = {}
var zone_id: String = ""
var cabin_opacity: float = 1.0
var camera_pos: Vector2
var aim_known: bool = false
var previous_hit: bool = false
var jolt: float = 0.0
var local_id: String = ""
var footprints: Array[Dictionary] = []
var last_step: Dictionary = {}
var vignette: ColorRect
var hud_font: Font = ThemeDB.fallback_font
var biome_tints: Dictionary = {"home_island":Color.WHITE,"meadow":Color.WHITE,"fungal":Color("#c8a9ff"),
	"ruins":Color("#8bdcc4"),"volcanic":Color("#fa9b6a"),"winter":Color("#c9f3fb"),"void":Color("#bf9ceb")}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	contact_shadow = _shadow_texture()
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	camera.zoom = Vector2(1.20,1.20)
	add_child(camera)
	painted_terrain = PaintedTerrain.new()
	add_child(painted_terrain)
	sprites = Node2D.new()
	sprites.y_sort_enabled = true
	add_child(sprites)
	grass_material = ShaderMaterial.new()
	grass_material.shader = preload("res://assets/shaders/wind_sway.gdshader")
	var post: CanvasLayer = CanvasLayer.new()
	post.layer = 2
	add_child(post)
	vignette = ColorRect.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tint: ShaderMaterial = ShaderMaterial.new()
	tint.shader = preload("res://assets/shaders/day_night_lut.gdshader")
	vignette.material = tint
	post.add_child(vignette)
	vignette.hide()

func update_view(state: Dictionary, delta: float, samples: WorldMotion=null, blend: float=1.0) -> void:
	view = state
	motion = samples
	motion_blend = blend
	if state.is_empty():
		last_contact_seq = -1
		hide()
		vignette.hide()
		zone_id = ""
		_clear_zone_drawings()
		terrain_footings = {}
		painted_terrain.clear()
		AssetLoader.animation_atlases.clear_lookahead()
		return
	show()
	vignette.show()
	clock += delta
	var zone: Dictionary = state.zone
	var player: Dictionary = state.self
	var local: Dictionary = state.actors.get(str(player.id),{})
	var contact_seq: int = int(local.get("contact_seq",-1))
	if contact_seq>=0 and contact_seq!=last_contact_seq:
		last_contact_seq = contact_seq
		contact_cue.emit(str(local.contact_kind))
	var point: Vector2 = _render_contact(player)
	var map_bounds: Rect2 = Rect2(Vector2.ZERO,Vector2(zone.width,zone.height)*32.0)
	var shifted: bool = zone_id!=zone.id
	footing_refresh -= delta
	if shifted or footing_refresh<=0.0 or not zone.get("frontier",false):
		terrain_footings = _founded_terrain(zone,_camera_bounds().grow(320.0) if zone.has("wide") and not shifted else map_bounds)
		footing_refresh = 0.12
	painted_terrain.display(zone,terrain_footings,point)
	if shifted:
		AssetLoader.animation_atlases.clear_lookahead()
		if zone.has("wide"):
			AssetLoader.wide_chart.request(zone)
		set_meta("last_asset_forecast","")
		zone_id = zone.id
		camera_pos = point
		cabin_opacity = 1.0
		_clear_zone_drawings()
		ZoneManager.set_active(zone_id)
	else:
		camera_pos = camera_pos.lerp(point,1.0-exp(-delta*8.8))
	var hit: bool = float(player.get("impact",0.0))>0
	if hit and not previous_hit and animators.has(str(player.id)):
		animators[player.id].hit()
		jolt = 0.13
	previous_hit = hit
	jolt = maxf(0.0,jolt-delta)
	camera.offset = Vector2.ZERO if reduced_motion else Vector2(sin(clock*139.0),cos(clock*161.0))*jolt*31.0
	camera.position = camera_pos
	grass_material.set_shader_parameter("actor_pos",point)
	var t: float = float(state.clock.elapsed)
	var night: float = smoothstep(705.0,950.0,t)*(1.0-smoothstep(1290.0,1438.0,t))
	var material: ShaderMaterial = vignette.material
	material.set_shader_parameter("dusk",maxf(night,0.1 if zone.biome in ["fungal","void"] else 0.0))
	material.set_shader_parameter("brightness",brightness)
	material.set_shader_parameter("weather",biome_tints.get(zone.biome,Color.WHITE).lerp(Color("#668ac2"),0.74))
	_night_lights(state,material,night)
	var visible_bounds: Rect2 = _camera_bounds()
	live.clear()
	visible_art.clear()
	var outcomes: Dictionary = zone.get("outcomes",{})
	var landmark: Vector2i = IslandLandmark.tile(zone)
	if landmark.x>=0:
		var position: Vector2 = ZoneManager.center(landmark)+Vector2(0,6)
		if visible_bounds.grow(112.0).has_point(position):
			var place: Dictionary = IslandLandmark.PLACES[zone.biome]
			var limits: Vector2 = place.size
			_sprite("landmark",IslandLandmark.ART+str(zone.biome)+".png",position,limits.y,Color.WHITE,limits.x)
			visible_art["landmark"] = {"patch":Rect2(position-Vector2(limits.x*.37,6),Vector2(limits.x*.74,12))}
	var voyage: bool = zone.get("voyage",false)
	if voyage and prop_art.size()>1024:
		prop_art.clear()
	for key: String in _visible_props(zone.props,visible_bounds,voyage):
		var p: Vector2 = prop_positions[key]
		if visible_bounds.has_point(p) and zone.props.has(key):
			var prop: Dictionary = zone.props[key]
			var character: String = str(prop.kind)
			var art: Dictionary = _prop_art(key,prop,str(zone.biome))
			var tint: Color = art.tint
			var limits: Vector2 = art.limits
			var contact: Vector2 = p+Vector2(0,5)
			var impact: Dictionary = outcomes.get("prop:"+key,{})
			var reaction: float = FieldOutcome.progress(impact) if not impact.is_empty() and float(impact.time)>0.0 else -1.0
			var species: String = art.species
			var painted: String = art.painted
			if character=="tree":
				var previous: Sprite2D = entries.get("prop:"+key)
				var opacity: float = previous.modulate.a if previous!=null else 1.0
				var overlap: Vector2 = contact-point
				var behind: float = smoothstep(2.0,18.0,overlap.y)*(1.0-smoothstep(limits.y*.62,limits.y*.95,overlap.y))
				var canopy: float = 1.0-smoothstep(limits.x*.24,limits.x*.44,absf(overlap.x))
				tint.a = lerpf(opacity,1.0-.68*behind*canopy,1.0-exp(-delta*14.0))
			if painted.is_empty():
				var node: Sprite2D = _sprite("prop:"+key,art.path,contact,limits.y,tint,limits.x)
				node.material = grass_material if character!="rock" else null
				node.rotation = float(impact.get("side",0))*sin(reaction*TAU)*(1.0-reaction)*0.15 if reaction>=0.0 else 0.0
			else:
				var node: Sprite2D = _sprite("prop:"+key,painted,contact,limits.y,tint,limits.x,
					Vector2i(PlantMotion.FRAMES,1))
				PlantMotion.place(node,"wild",species,0,PlantMotion.wind(clock,key,character=="tree",reaction),limits)
			visible_art["prop:"+key] = {"p":contact,"width":minf(22.0,limits.x*0.29),"depth":0.36}
	for key: String in zone.farms:
		var p: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
		var cell: Dictionary = zone.farms[key]
		if int(cell.display_stage)>0 and visible_bounds.has_point(p):
			var plant: Dictionary = ConfigDB.entry("crops",str(cell.seed))
			if plant.is_empty():
				continue
			var stage: float = clampf(float(cell.display_stage)/maxf(1.0,float(plant.stages)),0.0,1.0)
			var stock: bool = bool(plant.husbandry)
			if stock:
				var size: float = float(LivestockMotion.HEIGHTS[plant.id])
				var file: String = LivestockMotion.path(str(plant.id))
				var animal: Sprite2D = _sprite("farm:"+key,file,p,size,Color.WHITE,32.0,LivestockMotion.frame_grid(file))
				LivestockMotion.place(animal,p,str(plant.id),stage,key,clock)
				if plant.id in ["egg","milk","wool"]:
					visible_art["farm:"+key] = {"p":animal.position,"width":minf(11.0,size*0.35),"depth":0.28}
			else:
				var size: float = 9.0+stage*19.0
				var contact: Vector2 = p+Vector2(0,9)
				_present_crop("farm:"+key,str(plant.id),stage,contact,size)
				visible_art["farm:"+key] = {"p":contact,"width":minf(11.0,size*0.35),"depth":0.28}
	var docked: bool = WorldMap.harbor_tile(zone).x>=0
	if docked:
		_moored_skiff(zone,visible_bounds)
	for key: String in zone.portals if not docked else []:
		var p: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
		if visible_bounds.has_point(p):
			var biome: Dictionary = ConfigDB.entry("biomes",str(zone.portals[key]))
			var needed: Variant = biome.get("unlock_key_item")
			var active: bool = needed==null or state.unlocks.has(needed)
			var glow: Color = Color.WHITE if active else Color("#7f8b83")
			var gate_position: Vector2 = p+Vector2(0,10)
			_sprite("portal:"+key,"res://assets/sprites/tiles/portal.png",gate_position,108.0,glow,80.0)
			visible_art["portal:"+key] = {"patch":Rect2(gate_position-Vector2(26,4.5),Vector2(52,6.2))}
			if active:
				_effect("gate-haze:"+key,"portal",gate_position+Vector2(0,-8),55.0,36.0,5.0,0.37)
	var busy_fixtures: Dictionary = {}
	if zone.id==ZoneManager.HOME:
		for actor: Dictionary in zone.visitors.values()+state.market.clerks.values():
			if actor.get("action","")=="work" and actor.has("work_target"):
				busy_fixtures[actor.work_target] = true
	for b: Dictionary in zone.buildings.values():
		var p: Vector2 = IslandPlayer.point(b)
		if not visible_bounds.has_point(p):
			continue
		var spec: Dictionary = ConfigDB.entry("buildings",b.kind)
		if WorldArt.lying_flat(spec):
			_present_fixture_motion(b,spec,p,WorldArt.floor_size(spec,int(b.rot)),delta)
			continue
		var facing: int = int(b.rot)
		var style: String = str(b.get("art_style",""))
		var path: String = WorldArt.building_sprite(spec,facing,bool(b.get("open",false)),style)
		var contact: Vector2 = WorldArt.building_contact(spec,p,facing)
		var asset_height: float = WorldArt.height_for_style(spec,facing,style)
		var node: Sprite2D = _building_sprite("building:"+str(b.id),path,contact,spec,facing,style,Color.WHITE)
		if b.kind=="animal_pen" and int(zone.farms.get(ZoneManager.key(ZoneManager.tile_at(p)),{}).get("display_stage",0))>0:
			var front_path: String = "res://assets/sprites/buildings/animal_pen_front.png"
			var fence: Sprite2D = _sprite("pen-front:"+str(b.id),front_path,contact+Vector2(0,2),asset_height,Color.WHITE,WorldArt.building_width(spec,facing))
			fence.scale = node.scale
			fence.set_meta("origin_scale",node.scale.x)
			fence.flip_h = node.flip_h
			fence.offset = node.offset-Vector2(0,2.0/node.scale.y)
		var silhouette: Rect2i = ground_contacts[path]
		_present_fixture_motion(b,spec,contact,Vector2(silhouette.size)*node.scale,delta,busy_fixtures.has(b.id))
		var patch: Rect2 = WorldArt.contact_patch(spec,contact,float(silhouette.size.x)*node.scale.x,style)
		var key: String = ZoneManager.key(ZoneManager.tile_at(p))
		var bare_ground: bool = WorldMap.surface(zone,ZoneManager.unkey(key)) in ["grass","path","sand"] and not zone.buildings.has("floor:"+key)
		visible_art["building:"+str(b.id)] = {"patch":patch,"pad":bool(spec.free_place) and bare_ground}
	if zone.id==ZoneManager.HOME:
		_present_cabin(zone,point,visible_bounds,delta)
		for house: Dictionary in zone.get("town_houses",{}).values():
			var contact: Vector2 = IslandPlayer.point(house)
			if visible_bounds.grow(160.0).has_point(contact):
				var style: Color = Color(str(house.tint))
				_sprite("town-house:"+str(house.id),str(house.art),contact,float(house.height),style,float(house.width))
				visible_art["town-house:"+str(house.id)] = {"patch":Rect2(contact-Vector2(float(house.width)*0.39,4),Vector2(float(house.width)*0.78,8))}
	for actor: Dictionary in state.actors.values():
		var p: Vector2 = _present_person(actor,delta,false)
		var damp: bool = WorldMap.surface(zone,ZoneManager.tile_at(p)) in ["garden","hazard"]
		if actor.action in ["walk","run"] and (zone.biome in ["winter","ruins"] or damp):
			var had: Vector2 = last_step.get(actor.id,p-Vector2(32,0))
			if p.distance_to(had)>14.0:
				last_step[actor.id] = p
				footprints.append({"pos":p,"time":clock,"side":1.0 if footprints.size()%2==0 else -1.0})
	while not footprints.is_empty() and clock-float(footprints[0].time)>3.0:
		footprints.pop_front()
	for enemy: Dictionary in zone.enemies.values():
		if not visible_bounds.has_point(IslandPlayer.point(enemy)):
			continue
		var spec: Dictionary = ConfigDB.entry("enemies",enemy.kind)
		_actor(enemy,spec,WorldArt.enemy_height(spec),delta)
	var outcome_bounds: Rect2 = visible_bounds.grow(96.0)
	for id: String in outcomes:
		var event: Dictionary = outcomes[id]
		if outcome_bounds.has_point(IslandPlayer.point(event)):
			_present_outcome(id,event,zone,delta)
	for actor: Dictionary in zone.visitors.values()+zone.get("settlers",{}).values()+zone.get("field_visitors",{}).values():
		if visible_bounds.has_point(IslandPlayer.point(actor)):
			_present_person(actor,delta,true)
	if zone.id==ZoneManager.HOME:
		for actor: Dictionary in state.market.clerks.values():
			if visible_bounds.has_point(IslandPlayer.point(actor)):
				_present_person(actor,delta,true)
	for actor_id: String in avatars.keys():
		if not visible_art.has(actor_id):
			avatars[actor_id].queue_free()
			avatars.erase(actor_id)
	_prepare_construction(state)
	for key: String in entries.keys():
		if not live.has(key):
			entries[key].queue_free()
			entries.erase(key)
			animators.erase(key)
	queue_redraw()

func _prepare_construction(state: Dictionary) -> void:
	construction_marks.clear()
	selection_error = ""
	claim_area = Rect2()
	if selecting and selection_kind=="claim_plot":
		var plot: Dictionary = IslandMarket.plot_preview(state.zone,state.self,selection,state.market.plots)
		selection_error = str(plot.error)
		claim_area = plot.rect
		return
	if not selecting or selection_kind not in ["place","move_building"] or selection_spec.is_empty():
		return
	var row: Dictionary = state.zone.buildings.get(selection_instance,{})
	construction_rotation = selection_rot
	var anchors: Array[Vector2] = [Construction.placement_anchor(selection_spec,selection)]
	if selection_kind=="place" and selection_start.is_finite() and Construction.brushable(selection_spec):
		var line: Dictionary = Construction.brush(selection_spec,ZoneManager.tile_at(selection_start),ZoneManager.tile_at(selection),selection_rot)
		anchors.clear()
		for cell: Vector2i in line.cells:
			anchors.append(ZoneManager.center(cell))
		construction_rotation = int(line.rotation)
	var successful: int = 0
	var style: String = str(row.get("art_style",""))
	var lifted_open: bool = bool(row.get("open",false))
	var is_flat: bool = WorldArt.lying_flat(selection_spec)
	var preview_path: String = "" if is_flat else WorldArt.building_sprite(selection_spec,construction_rotation,lifted_open,style)
	var actors: Array = state.actors.values()
	for anchor: Vector2 in anchors:
		var reason: String = Construction.placement_error(state.zone,state.self,selection_spec,anchor,construction_rotation,
			actors,state.market,selection_instance,successful+1)
		var valid: bool = reason.is_empty()
		if valid:
			successful += 1
		elif selection_error.is_empty():
			selection_error = reason
		construction_marks.append({"anchor":anchor,"valid":valid})
		if not is_flat:
			var id: String = "preview" if construction_marks.size()==1 else "preview:"+str(construction_marks.size())
			var contact: Vector2 = WorldArt.building_contact(selection_spec,anchor,construction_rotation)
			_building_sprite(id,preview_path,contact,selection_spec,construction_rotation,style,_construction_tint(valid))
	if anchors.size()>1:
		var message: String = "%d / %d 格可建造" % [successful,anchors.size()]
		selection_error = message if selection_error.is_empty() else "%s · %s" % [message,selection_error]

func _construction_tint(valid: bool) -> Color:
	return Color(0.88,1.0,0.91,0.57) if valid else Color(1.0,0.67,0.59,0.49)

func _clear_zone_drawings() -> void:
	for node: Node2D in entries.values():
		node.queue_free()
	for avatar: AvatarSprite in avatars.values():
		avatar.queue_free()
	entries.clear()
	avatars.clear()
	animators.clear()
	live.clear()
	visible_art.clear()
	prop_art.clear()
	prop_grid.clear()
	prop_positions.clear()
	prop_source = {}
	prop_total = -1
	footprints.clear()
	last_step.clear()

func _prop_art(key: String, prop: Dictionary, biome: String) -> Dictionary:
	var art: Dictionary = prop_art.get(key,{})
	if art.get("kind","")==prop.kind and art.get("resource","")==prop.id:
		return art
	var path: String = WorldArt.prop_path(str(prop.kind),biome,key,str(prop.id))
	var species: String = path.get_file().get_basename()
	art = {"kind":prop.kind,"resource":prop.id,"path":path,"species":species,"painted":PlantMotion.atlas("wild",species),
		"tint":WorldArt.prop_tint(str(prop.kind),biome),"limits":WorldArt.prop_limits(str(prop.kind),key)}
	prop_art[key] = art
	return art

func _visible_props(props: Dictionary,bounds: Rect2,voyage: bool=false) -> Array[String]:
	var start: Vector2i = Vector2i((bounds.position/PROP_CHUNK).floor())
	var finish: Vector2i = Vector2i((bounds.end/PROP_CHUNK).floor())
	var chunks: Vector2i = finish-start+Vector2i.ONE
	var cache_limit: int = maxi(128,chunks.x*chunks.y*2)
	if not is_same(props,prop_source) or props.size()!=prop_total or (voyage and prop_grid.size()>cache_limit):
		prop_source = props
		prop_total = props.size()
		prop_grid.clear()
		prop_positions.clear()
		if not voyage:
			for key: String in props:
				var at: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
				prop_positions[key] = at
				var chunk: Vector2i = Vector2i((at/PROP_CHUNK).floor())
				if not prop_grid.has(chunk):
					prop_grid[chunk] = []
				prop_grid[chunk].append(key)
	var result: Array[String] = []
	for y: int in range(start.y,finish.y+1):
		for x: int in range(start.x,finish.x+1):
			var chunk: Vector2i = Vector2i(x,y)
			if voyage and not prop_grid.has(chunk):
				_index_voyage_props(props,chunk)
			result.append_array(prop_grid.get(chunk,[]))
	return result

func _index_voyage_props(props: Dictionary,chunk: Vector2i) -> void:
	var span: int = int(PROP_CHUNK/32.0)
	var base: Vector2i = chunk*span
	var local: Array[String] = []
	for y: int in range(base.y,base.y+span):
		for x: int in range(base.x,base.x+span):
			var tile: Vector2i = Vector2i(x,y)
			var key: String = ZoneManager.key(tile)
			if props.has(key):
				local.append(key)
				prop_positions[key] = ZoneManager.center(tile)
	prop_grid[chunk] = local

func _moored_skiff(zone: Dictionary,bounds: Rect2) -> void:
	var at: Array = zone.get("anchorage",[])
	if at.size()!=2:
		return
	var berth: Vector2 = ZoneManager.center(Vector2i(int(at[0]),int(at[1])))
	if not bounds.has_point(berth):
		return
	var waterline: Vector2 = berth+Vector2(0,8.0)
	var swell: float = sin(clock*1.65) if not reduced_motion else 0.0
	var skiff: Sprite2D = _sprite("voyage-skiff",DOCK_SKIFF,waterline+Vector2(0,swell*1.0),78.0,Color.WHITE,111.0)
	skiff.rotation = swell*0.011

func _camera_bounds() -> Rect2:
	var screen: Vector2 = get_viewport_rect().size/camera.zoom
	var overhang: Vector2 = Vector2(140,175)
	return Rect2(camera_pos-screen*0.5-overhang,screen+overhang*2.0)

func _building_sprite(id: String,path: String,contact: Vector2,spec: Dictionary,rotation: int,style: String,tint: Color) -> Sprite2D:
	var node: Sprite2D = _sprite(id,path,contact,WorldArt.height_for_style(spec,rotation,style),tint,WorldArt.building_width(spec,rotation))
	node.scale = WorldArt.building_scale(ground_contacts[path],spec,rotation,style)
	node.set_meta("origin_scale",node.scale.x)
	node.flip_h = rotation>=2 and spec.kind in ["shelf","storage","counter","decor","bed"]
	return node

func _present_outcome(id: String,event: Dictionary,zone: Dictionary,delta: float) -> void:
	if event.type=="crop":
		_present_crop_harvest(id,event)
		return
	if event.type=="prop" and bool(event.collapse) and _present_plant_fall(id,event,zone):
		return
	var creature: bool = event.type=="enemy"
	var collapse: bool = creature or bool(event.collapse)
	if not collapse and float(event.time)<0.0:
		return
	var contact: Vector2 = IslandPlayer.point(event)
	var anchor: Vector2 = FieldOutcome.BODY_FOOT if creature else (FieldOutcome.PROP_FOOT if collapse else FieldOutcome.TOUCH_FOOT)
	var source_path: String = "" if creature else WorldArt.prop_path(str(event.kind),str(zone.biome),str(event.key),str(event.get("resource","")))
	var path: String = EncounterMotion.defeat_path(str(event.kind)) if creature else FieldOutcome.artwork_path(event,source_path)
	var prepared: Texture2D = AssetLoader.animation_atlases.request(path,7) if creature else null
	if creature and prepared==null and not entries.has("outcome:"+id):
		if entries.has(id):
			live[id] = true
			visible_art[id] = {"p":entries[id].position,"width":12.0,"depth":0.32}
		return
	var side: float = -1.0 if int(event.get("side",1))<0 else 1.0
	var heading: int = int(event.get("heading",0))
	var fit: float = 0.85
	if creature:
		var spec: Dictionary = ConfigDB.entry("enemies",str(event.kind))
		fit = WorldArt.enemy_height(spec)/EncounterMotion.DRAW_HEIGHT
	else:
		contact += Vector2(0,5)
		if collapse:
			var original: Texture2D = AssetLoader.texture(source_path,str(event.kind))
			var natural: Vector2 = original.get_size()
			var limits: Vector2 = WorldArt.prop_limits(str(event.kind),str(event.key))
			fit = maxf(natural.x,natural.y)*WorldArt.sprite_scale(natural,limits).x/FieldOutcome.PROP_AUTHORED_SIZE
		elif event.kind=="tree":
			contact.y -= 10.0
	var key: String = "outcome:"+id
	var node: Sprite2D = entries.get(key)
	var initial: bool = node==null
	if initial:
		node = Sprite2D.new()
		entries[key] = node
		sprites.add_child(node)
		if creature and entries.has(id):
			node.set_meta("initial_contact",entries[id].position)
			if animators.has(id):
				node.set_meta("heading",animators[id].heading)
	live[key] = true
	if node.get_meta("art_path","")!=path:
		# The sprite holds this large atlas until the outcome expires; don't pin it in the global cache.
		var atlas: Texture2D = prepared if creature else (load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null)
		node.texture = atlas if atlas!=null else AssetLoader.texture(path,key)
		node.hframes = FieldOutcome.FRAMES
		node.vframes = 4 if creature else 1
		node.set_meta("art_path",path)
	var rendered_time: float = float(event.time)
	if not initial:
		rendered_time = clampf(float(node.get_meta("age",rendered_time))+delta,rendered_time-0.025,rendered_time+0.05)
	node.set_meta("age",rendered_time)
	var rendered: Dictionary = {"time":rendered_time,"span":event.span}
	var progress: float = FieldOutcome.progress(rendered)
	heading = int(node.get_meta("heading",heading))
	var frame: Vector2 = node.texture.get_size()/Vector2(node.hframes,node.vframes)
	node.offset = frame*0.5-anchor
	node.frame_coords = Vector2i(FieldOutcome.frame_index(rendered),clampi(heading,0,3) if creature else 0)
	node.scale = Vector2(fit*(side if not creature or heading<2 else 1.0),fit)
	var initial_contact: Vector2 = node.get_meta("initial_contact",contact)
	node.position = initial_contact.lerp(contact,smoothstep(0.0,0.18,progress))
	if creature:
		if path.begins_with(EncounterMotion.PAINTED_ART):
			var drawn_shadow: Dictionary = EncounterMotion.painted_defeat_shadow(heading,progress,fit)
			drawn_shadow["p"] = node.position+Vector2(drawn_shadow.offset)
			visible_art[key] = drawn_shadow
			return
		var shadow: PackedFloat32Array = FieldOutcome.falling_shadow(str(event.kind),heading,progress)
		if shadow.size()==6:
			var settle: float = smoothstep(0.0,0.17,progress)
			var offset: Vector2 = Vector2(shadow[0],shadow[1])*node.scale*settle
			var standing_width: float = EncounterMotion.DRAW_HEIGHT*0.24
			visible_art[key] = {"p":node.position+offset,"width":lerpf(standing_width,shadow[2],settle)*fit,
				"depth":lerpf(0.32,float(shadow[3])/maxf(float(shadow[2]),1.0),settle),
				"angle":float(shadow[4])*signf(node.scale.x)*settle,"alpha":lerpf(1.0,shadow[5],settle)}
			# Sort a body by where it actually lands instead of leaving it on the standing layer.
			var depth_order: float = clampf(offset.y*0.48,-26.0,26.0)
			node.position.y += depth_order
			node.offset.y -= depth_order/fit
		else:
			visible_art[key] = {"p":node.position,"width":20.0*fit,"depth":0.32}
	elif collapse:
		visible_art[key] = {"p":node.position,"width":20.0*fit,"depth":0.32}

func _present_crop(key: String,id: String,stage: float,contact: Vector2,height: float) -> void:
	var artwork: String = PlantMotion.atlas("crops",id)
	if artwork.is_empty():
		var crop: Dictionary = ConfigDB.entry("crops",id)
		var original: Sprite2D = _sprite(key,WorldArt.field_sprite(crop,stage),contact,height,Color.WHITE,32.0)
		original.material = grass_material
		return
	var node: Sprite2D = _sprite(key,artwork,contact,height,Color.WHITE,32.0,Vector2i(PlantMotion.FRAMES,3))
	PlantMotion.place(node,"crops",id,PlantMotion.stage(stage),PlantMotion.wind(clock,key,false),Vector2(32,height))

func _present_crop_harvest(id: String,event: Dictionary) -> void:
	var key: String = "outcome:"+id
	var seed: String = str(event.kind)
	var contact: Vector2 = IslandPlayer.point(event)+Vector2(0,9)
	if float(event.time)<0.0:
		_present_crop(key,seed,1.0,contact,28.0)
		visible_art[key] = {"p":contact,"width":9.8,"depth":0.28}
		return
	var progress: float = FieldOutcome.progress(event)
	var artwork: String = PlantMotion.atlas("harvest",seed)
	if artwork.is_empty():
		var reaction: Sprite2D = _sprite(key,FieldOutcome.ART+"touch_plant.png",contact,21,
			Color(1,1,1,1.0-progress),27,Vector2i(FieldOutcome.FRAMES,1))
		reaction.frame = FieldOutcome.frame_index(event)
		return
	var fade: float = 1.0-smoothstep(0.74,1.0,progress)
	var node: Sprite2D = _sprite(key,artwork,contact,28.0,Color(1,1,1,fade),32.0,Vector2i(PlantMotion.FRAMES,1))
	PlantMotion.place(node,"harvest",seed,0,mini(PlantMotion.FRAMES-1,floori(progress*PlantMotion.FRAMES)),Vector2(32,28))

func _present_plant_fall(id: String,event: Dictionary,zone: Dictionary) -> bool:
	var source: String = WorldArt.prop_path(str(event.kind),str(zone.biome),str(event.key))
	var species: String = source.get_file().get_basename()
	var artwork: String = PlantMotion.atlas("topple",species)
	if artwork.is_empty():
		return false
	var key: String = "outcome:"+id
	var contact: Vector2 = IslandPlayer.point(event)+Vector2(0,5)
	var progress: float = FieldOutcome.progress(event)
	var extent: Vector2 = WorldArt.prop_limits(str(event.kind),str(event.key))
	var fade: float = 1.0-smoothstep(0.86,1.0,progress)
	var tint: Color = WorldArt.prop_tint(str(event.kind),str(zone.biome))
	tint.a = fade
	var node: Sprite2D = _sprite(key,artwork,contact,extent.y,tint,extent.x,Vector2i(PlantMotion.FRAMES,1))
	PlantMotion.place_fall(node,species,mini(PlantMotion.FRAMES-1,floori(progress*PlantMotion.FRAMES)),extent,float(event.side))
	visible_art[key] = {"p":contact,"width":minf(22.0,extent.x*.29),"depth":0.36,"alpha":fade}
	return true

func _present_fixture_motion(row: Dictionary,spec: Dictionary,foot: Vector2,extent: Vector2,delta: float,staffed: bool=false) -> void:
	if not staffed and not BuildingMotion.needed(row,spec):
		return
	var key: String = "fixture-motion:"+str(row.id)
	var sprite: BuildingMotion = entries.get(key)
	if sprite==null:
		sprite = BuildingMotion.new()
		entries[key] = sprite
		sprites.add_child(sprite)
	live[key] = true
	sprite.present(row,spec,foot,extent,clock,delta,staffed)

func _present_cabin(zone: Dictionary, point: Vector2, bounds: Rect2, delta: float) -> void:
	var room: Rect2 = WorldArt.home_shelter(zone)
	if not room.has_area() or not bounds.intersects(room):
		return
	var cutaway: bool = room.grow(30.0).has_point(point)
	cabin_opacity = lerpf(cabin_opacity,0.0 if cutaway else 1.0,1.0-exp(-delta*13.0))
	if cabin_opacity<0.025:
		return
	var anchor: Vector2 = Vector2(room.get_center().x,room.end.y-10.0)
	_sprite("home_shelter",WorldArt.HOME_SHELTER_ART,anchor,WorldArt.HOME_SHELTER_HEIGHT,Color(1,1,1,cabin_opacity),WorldArt.HOME_SHELTER_WIDTH)
	visible_art["home_shelter"] = {"patch":Rect2(anchor-Vector2(room.size.x*0.43,5.2),Vector2(room.size.x*0.86,7.0))}

func _present_person(actor: Dictionary, delta: float, islander: bool) -> Vector2:
	var id: String = str(actor.id)
	var avatar: AvatarSprite = avatars.get(id)
	if avatar==null:
		avatar = AvatarSprite.new()
		sprites.add_child(avatar)
		avatars[id] = avatar
		avatar.position = IslandPlayer.point(actor)
		if islander:
			avatar.person = str(actor.kind)
	var costume: Dictionary = AvatarArt.npc_style(str(actor.kind)) if islander else {}
	avatar.present(actor,delta,costume,_render_contact(actor) if motion!=null else Vector2.INF)
	visible_art[id] = {"p":avatar.position,"width":12.0,"depth":0.37}
	return avatar.position

func _render_contact(row: Dictionary) -> Vector2:
	var ground: Vector2 = IslandPlayer.point(row)
	return motion.locate(str(view.zone.id),str(row.id),ground,motion_blend) if motion!=null else ground

func _sprite(id: String,path: String,p: Vector2,height: float,tint: Color,width: float=2000.0,sheet: Vector2i=Vector2i.ZERO) -> Sprite2D:
	live[id] = true
	var node: Sprite2D = entries.get(id)
	if node==null:
		node = Sprite2D.new()
		sprites.add_child(node)
		entries[id] = node
	if node.get_meta("art_path","")!=path:
		node.texture = AssetLoader.texture(path,id)
		node.hframes = sheet.x if sheet.x>0 else (6 if path.ends_with("_sheet.png") or path.ends_with("_motion.png") else 1)
		node.vframes = sheet.y if sheet.y>0 else (4 if path.ends_with("_sheet.png") else 1)
		node.set_meta("art_path",path)
		node.frame = 0
		if node.hframes==1 and node.vframes==1 and not ground_contacts.has(path):
			ground_contacts[path] = WorldArt.visible_sprite_box(node.texture)
		node.remove_meta("art_limits")
	var limits: Vector2 = Vector2(width,height)
	if node.get_meta("art_limits",Vector2.ZERO)!=limits:
		var frame: Vector2 = node.texture.get_size()/Vector2(node.hframes,node.vframes)
		node.scale = WorldArt.sprite_scale(frame,limits)
		node.set_meta("origin_scale",node.scale.x)
		node.offset = WorldArt.grounded_offset(frame,ground_contacts[path]) if ground_contacts.has(path) else Vector2(0,-frame.y*0.5)
		node.set_meta("art_limits",limits)
	node.position = p
	node.modulate = tint
	return node

func _effect(id: String,kind: String,point: Vector2,height: float,width: float,fps: float,opacity: float) -> void:
	var path: String = "res://assets/sprites/effects/%s_motion.png" % kind
	if not ResourceLoader.exists(path,"Texture2D"):
		return
	var frame: Sprite2D = _sprite(id,path,point,height,Color(1,1,1,opacity),width)
	frame.frame = posmod(floori(clock*fps)+posmod(id.hash(),6),6)

func _actor(row: Dictionary, spec: Dictionary, height: float, delta: float) -> void:
	var id: String = str(row.id)
	var goal: Vector2 = _render_contact(row)
	var node: Sprite2D = entries.get(id)
	if node==null:
		node = Sprite2D.new()
		node.position = goal
		sprites.add_child(node)
		entries[id] = node
		animators[id] = EncounterMotion.new()
		var kind: String = str(row.kind)
		AssetLoader.animation_atlases.request(EncounterMotion.texture_path(kind,"idle"),2)
		AssetLoader.animation_atlases.request(EncounterMotion.texture_path(kind,"walk"),0)
		AssetLoader.animation_atlases.request(EncounterMotion.defeat_path(kind),0)
	live[id] = true
	var old_p: Vector2 = node.position
	var reset: bool = old_p.distance_to(goal)>=64.0
	node.position = goal if reset or motion!=null else old_p.lerp(goal,1.0-exp(-delta*29.0))
	var movement: Vector2 = Vector2.ZERO if reset else node.position-old_p
	var animation: EncounterMotion = animators[id]
	animation.advance(row,movement,delta,float(spec.move_speed),height)
	var kind: String = str(row.kind)
	var path: String = EncounterMotion.texture_path(kind,animation.pose)
	var cache: AnimationAtlasCache = AssetLoader.animation_atlases
	if animation.pose=="warn":
		AssetLoader.animation_atlases.request(EncounterMotion.texture_path(kind,"attack"),4)
		AssetLoader.animation_atlases.request(EncounterMotion.defeat_path(kind),2)
	elif animation.pose=="hurt":
		AssetLoader.animation_atlases.request(EncounterMotion.defeat_path(kind),4)
	var on_screen: String = str(node.get_meta("art_path",""))
	cache.touch(on_screen)
	if on_screen!=path:
		var display_pose: String = animation.pose
		var display_path: String = path
		var atlas: Texture2D = cache.request(path,5)
		if atlas==null and animation.pose in ["walk","run"] and str(node.get_meta("art_motion","")) not in ["walk","run"]:
			display_pose = "run" if animation.pose=="walk" else "walk"
			display_path = EncounterMotion.texture_path(kind,display_pose)
			atlas = cache.request(display_path,0)
		if atlas!=null:
			node.texture = atlas
			node.hframes = EncounterMotion.FRAMES
			node.vframes = 4
			node.offset = Vector2(0,float(atlas.get_height()/4)*0.5-EncounterMotion.BASELINE)
			node.scale = Vector2.ONE*height/EncounterMotion.DRAW_HEIGHT
			node.set_meta("art_path",display_path)
			node.set_meta("art_motion",display_pose)
		elif node.texture==null:
			var poster: String = WorldArt.catalog_path("enemies",spec)
			node.texture = AssetLoader.texture(poster,id)
			if not ground_contacts.has(poster):
				ground_contacts[poster] = WorldArt.visible_sprite_box(node.texture)
			var box: Rect2i = ground_contacts[poster]
			node.offset = WorldArt.grounded_offset(node.texture.get_size(),box)
			node.scale = Vector2.ONE*height/maxf(1.0,float(box.size.y))
			node.set_meta("art_path",poster)
	if node.vframes==4 and node.get_meta("art_path","")==path:
		node.frame_coords = Vector2i(animation.frame,animation.heading)
	elif node.vframes==4 and animation.pose in ["walk","run"] and str(node.get_meta("art_motion","")) in ["walk","run"]:
		# The last loaded gait can keep stepping while the desired clip streams.
		node.frame_coords = Vector2i(clampi(floori(animation.phase*EncounterMotion.FRAMES),0,EncounterMotion.FRAMES-1),animation.heading)
	node.modulate = Color(1.09,1.04,1.02) if float(row.get("flash",0))>0.04 else Color.WHITE
	visible_art[id] = {"p":node.position,"width":height*0.24,"depth":0.32}

func _draw() -> void:
	if view.is_empty():
		return
	var zone: Dictionary = view.zone
	var player: Dictionary = view.self
	var screen: Vector2 = get_viewport_rect().size/camera.zoom
	var visible_bounds: Rect2 = _camera_bounds()
	var biome: int = int(WorldArt.BIOME_INDEX.get(zone.biome,0))
	var sand: Color = Color("#bdaa89") if biome!=4 else Color("#c7c2b3")
	for track: Dictionary in footprints:
		var p: Vector2 = track.pos + Vector2(3.3*float(track.side),2.0)
		draw_circle(p,2.3,Color(0.05,0.10,0.11,0.42*(1.0-(clock-float(track.time))/3.0)))
	if zone.id==ZoneManager.HOME:
		for plot: Dictionary in view.market.plots.values():
			var estate: Rect2 = Construction.plot_rect(plot)
			if visible_bounds.intersects(estate):
				draw_rect(estate,Color(0.99,0.73,0.26,0.56),false,1.5)
	for b: Dictionary in zone.buildings.values():
		var p: Vector2 = IslandPlayer.point(b)
		if visible_bounds.has_point(p):
			_building(b,p)
	for shape: Dictionary in visible_art.values():
		if shape.has("patch"):
			if shape.get("pad",false):
				_setting_stone(shape.patch)
			_ground_pressure(shape.patch)
		else:
			_shadow(shape.p,float(shape.width),float(shape.depth),float(shape.get("angle",0.0)),float(shape.get("alpha",1.0)))
	if visible_art.has("landmark"):
		var position: Vector2 = visible_art.landmark.patch.get_center()
		if position.distance_to(IslandPlayer.point(player))<112.0:
			var place: Dictionary = IslandLandmark.PLACES[zone.biome]
			_sign(position-Vector2(0,float(place.size.y)+12.0),str(place.name))
	for key: String in zone.portals:
		var p: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
		if not visible_bounds.has_point(p):
			continue
		if WorldMap.harbor_tile(zone).x>=0:
			if p.distance_to(IslandPlayer.point(player))<145.0:
				_sign(p+Vector2(0,-76),"灰帆渡口 · 出航" if zone.id==ZoneManager.HOME else "灰帆渡口 · 返航")
			continue
		var id: String = zone.portals[key]
		var model: Dictionary = ConfigDB.entry("biomes",id)
		var needed: Variant = model.get("unlock_key_item")
		var locked: bool = needed!=null and not view.unlocks.has(needed)
		if p.distance_to(IslandPlayer.point(player))<145.0:
			_sign(p+Vector2(0,-108),str(model.get("name","返回家园")) + (" · 锁定" if locked else ""))
	for mob: Dictionary in zone.enemies.values():
		var p: Vector2 = _render_contact(mob)
		if not visible_bounds.has_point(p):
			continue
		BattleCues.enemy(self,mob,p)
		var model: Dictionary = ConfigDB.entry("enemies",mob.kind)
		var boss: bool = model.is_boss
		if int(mob.hp)<int(mob.max_hp) or boss:
			var height: float = WorldArt.enemy_height(model)+12.0
			var name: String = str(ConfigDB.entry("enemies",mob.kind).name)
			_bar(p+Vector2(-26,-height),52.0,float(mob.hp)/float(mob.max_hp),WARM)
			if boss:
				_sign(p+Vector2(0,-height-13),"%s · 阶段 %d" % [name,int(mob.phase)+1])
		if mob.action=="sleep":
			_sign(p+Vector2(0,-68),"Zzz")
		elif mob.action=="warn" and mob.has("warning_name") and p.distance_squared_to(IslandPlayer.point(player))<350.0*350.0:
			var skill_height: float = WorldArt.enemy_height(model)+(54.0 if boss else 12.0)
			_sign(p+Vector2(0,-skill_height),str(mob.warning_name))
	for actor: Dictionary in view.actors.values():
		var p: Vector2 = _render_contact(actor)
		if actor.id!=local_id:
			_sign(p+Vector2(0,-60),actor.name)
		var pose: String = str(actor.action)
		BattleCues.player(self,actor,p)
		if pose in ["walk","run","roll"]:
			for i: int in range(3):
				var phase: float = fposmod(clock*3.0+float(i)*0.21,1.0)
				var gap: Vector2 = Vector2(float(actor.dx),float(actor.dy))*-(6.0+phase*19.0)
				draw_circle(p+gap+Vector2(2.0*i,-phase*5.0),2.2*(1.0-phase),Color(sand,0.58*(1.0-phase)))
		if pose in ["sleep","downed","eat"]:
			_sign(p+Vector2(0,-71),{"sleep":"Zzz","downed":"救援 %ds" % actor.downed,"eat":"嚼嚼"}[pose])
	if combat_aim.is_finite() and not selecting:
		var aim: Vector2 = combat_aim
		var local: Dictionary = view.actors.get(str(player.id),{})
		if local.get("action","")=="attack" and float(local.get("action_left",0.0))>float(local.get("combat_span",0.0))-float(local.get("combat_windup",0.0)):
			aim = Vector2(float(local.get("combat_aim_x",aim.x)),float(local.get("combat_aim_y",aim.y)))
		var origin: Vector2 = IslandPlayer.point(player)
		if clock-aim_sample_at>0.045 or not aim_sample.is_finite() or aim.distance_squared_to(aim_sample)>12.0 or origin.distance_squared_to(aim_sample_origin)>12.0:
			aim_sample = aim
			aim_sample_origin = origin
			aim_sample_at = clock
			aim_solution = IslandCombat.aim_preview(zone,player,aim)
		BattleCues.aim(self,aim_solution)
	else:
		aim_sample = Vector2.INF
	var neighbours: Array = zone.visitors.values()
	if zone.id==ZoneManager.HOME:
		neighbours.append_array(view.market.clerks.values())
	for row: Dictionary in neighbours:
		var p: Vector2 = _render_contact(row)
		var mood: String = str(row.get("state",""))
		if mood in ["haggle","queue"]:
			_sign(p+Vector2(0,-62),"议价  %.0fs" % row.patience if mood=="haggle" else "等待收银")
		elif (mood=="chat" or float(row.get("speech_left",0.0))>0.0) and p.distance_to(IslandPlayer.point(player))<156.0:
			var line: String = str(row.get("social_line",""))
			if not line.is_empty():
				_sign(p+Vector2(0,-69),line)
	for row: Dictionary in zone.get("field_visitors",{}).values():
		var p: Vector2 = _render_contact(row)
		if p.distance_squared_to(IslandPlayer.point(player))<190.0*190.0:
			_sign(p+Vector2(0,-65),str(row.get("name","旅人")))
	if selection_kind=="claim_plot" and selection.is_finite():
		if claim_area.has_area():
			var border: Color = Color("#e1c37c") if selection_error.is_empty() else Color("#d38772")
			draw_rect(claim_area,Color(border,0.18))
			draw_rect(claim_area,border,false,2.0,true)
	if selection_kind=="guard_patrol" and not patrol_preview.is_empty():
		var route: PackedVector2Array = patrol_preview.duplicate()
		if selection.is_finite():
			route.append(selection)
		if route.size()>1:
			draw_polyline(route,Color("#e9bf72"),2.2,true)
		for stop: Vector2 in patrol_preview:
			draw_circle(stop,6.4,Color("#dca957"),true,-1,true)
	for projectile: Dictionary in zone.projectiles.values():
		var p: Vector2 = IslandPlayer.point(projectile)-Vector2(0,17)
		if not visible_bounds.has_point(p):
			continue
		var tone: Color = BattleCues.hazard_tone(str(projectile.get("style",""))) if projectile.hostile else (GOLD if float(projectile.radius)<=0.0 else Color("#c8b5ff"))
		var trail := Vector2(float(projectile.vx),float(projectile.vy))
		var tip: float = 4.0 if float(projectile.radius)>0.0 else 2.4
		draw_line(p-trail*0.038,p,tone,tip,true)
		draw_circle(p,tip,tone.lightened(0.25))
	var settling_creatures: Array[Vector2] = []
	for outcome: Dictionary in zone.get("outcomes",{}).values():
		if outcome.type=="enemy" and FieldOutcome.progress(outcome)<0.72:
			settling_creatures.append(IslandPlayer.point(outcome))
	for drop: Dictionary in zone.drops.values():
		if drop.owner!="" and drop.owner!=local_id:
			continue
		var p: Vector2 = IslandPlayer.point(drop)
		if not visible_bounds.has_point(p):
			continue
		_shadow(p,6.0)
		var icon: Texture2D = AssetLoader.item_icon(str(drop.item),int(drop.q))
		var icon_path: String = icon.resource_path
		if not ground_contacts.has(icon_path):
			ground_contacts[icon_path] = WorldArt.visible_sprite_box(icon)
		var box: Rect2i = ground_contacts[icon_path]
		draw_texture_rect(icon,WorldArt.grounded_rect(p,icon.get_size(),box,Vector2(16,16)),false)
		var settling_nearby: bool = settling_creatures.any(func(anchor: Vector2)->bool: return anchor.distance_squared_to(p)<34.0*34.0)
		if not settling_nearby and p.distance_to(IslandPlayer.point(player))<140:
			_sign(p+Vector2(0,-25),str(ConfigDB.entry("items",drop.item).name))
	if not construction_marks.is_empty():
		for mark: Dictionary in construction_marks:
			var at: Vector2 = mark.anchor
			var valid: bool = mark.valid
			for cell: Vector2i in Construction.footprint(selection_spec,ZoneManager.tile_at(at),construction_rotation):
				_draw_construction_cell(cell,valid)
			if WorldArt.lying_flat(selection_spec):
				_floor_object(selection_spec,at,construction_rotation,_construction_tint(valid))
			var contact: Vector2 = WorldArt.building_contact(selection_spec,at,construction_rotation)
			var color: Color = Color("#d4f1b5") if valid else Color("#ffb99c")
			draw_line(contact-Vector2(5,0),contact+Vector2(5,0),color,1.4,true)
			draw_line(contact-Vector2(0,3),contact+Vector2(0,3),color,1.4,true)
	elif selecting:
		var tile: Vector2i = ZoneManager.tile_at(selection)
		var reach: bool = selection.distance_to(IslandPlayer.point(player))<135.0
		_draw_construction_cell(tile,reach and Construction.bounds(zone,tile) and WorldMap.surface(zone,tile)!="water")
	if biome in [1,3,4,5]:
		var fx: Color = biome_tints.get(zone.biome,Color.WHITE).lightened(0.25)
		for i: int in range(14):
			var sx: float = fposmod(float(i*163)+clock*(3.0+i%4),screen.x)
			var sy: float = fposmod(float(i*271)+clock*(11.0 if biome==4 else -4.0),screen.y)
			var drifting: Vector2 = camera_pos-screen*0.5+Vector2(sx,sy)
			draw_circle(drifting,1.0+float(i%3)*0.32,Color(fx,0.18+float(i%4)*0.08))

func _draw_construction_cell(cell: Vector2i,valid: bool) -> void:
	var point: Vector2 = ZoneManager.center(cell)
	var ground: Rect2 = Rect2(point-Vector2(15,15),Vector2(30,30))
	var ink: Color = Color("#d1e3af") if valid else Color("#ec9579")
	draw_rect(ground,Color(ink,0.23))
	draw_rect(ground,Color("#293a30") if valid else Color("#6c352a"),false,1.9)
	draw_rect(ground.grow(-1.2),Color(ink,0.74),false,0.9)

func _shadow(p: Vector2,width: float,depth: float=0.38,angle: float=0.0,alpha: float=1.0) -> void:
	var extent: Vector2 = Vector2(width,width*depth)*1.10
	draw_set_transform(p+Vector2(0,1),angle)
	draw_texture_rect(contact_shadow,Rect2(-extent,extent*2),false,Color(1,1,1,alpha))
	draw_set_transform(Vector2.ZERO)

func _shadow_texture() -> ImageTexture:
	const SIZE: int = 64
	var ink: Image = Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			var radius: float = ((Vector2(x,y)+Vector2.ONE*0.5)/32.0-Vector2.ONE).length()*1.10
			var pass_through: float = 1.0
			for ring: int in range(3):
				var edge: float = 0.72+ring*0.17
				var density: float = 0.10+(2-ring)*0.043
				pass_through *= 1.0-density*(1.0-smoothstep(edge-0.018,edge+0.016,radius))
			ink.set_pixel(x,y,Color(0.10,0.12,0.08,1.0-pass_through))
	return ImageTexture.create_from_image(ink)

func _founded_terrain(zone: Dictionary,bounds: Rect2) -> Dictionary:
	var result: Dictionary = {}
	for key: String in zone.farms:
		var tile: Vector2i = ZoneManager.unkey(key)
		if not bounds.has_point(ZoneManager.center(tile)) or not Construction.at(zone,tile,true).is_empty() or WorldMap.surface(zone,tile) in ["water","hazard"]:
			continue
		result[key] = "garden_wet" if float(zone.farms[key].water)>0.05 else "garden"
	for building: Dictionary in zone.buildings.values():
		var p: Vector2 = IslandPlayer.point(building)
		if not bounds.grow(64.0).has_point(p):
			continue
		var spec: Dictionary = ConfigDB.entry("buildings",str(building.kind))
		if spec.is_empty():
			continue
		if spec.kind=="floor" and zone.get("expansion_enabled",false):
			var floor: String = "boards" if str(building.kind)=="wood_floor" else "stone_paving"
			for cell: Vector2i in Construction.footprint(spec,ZoneManager.tile_at(p),int(building.rot)):
				result[ZoneManager.key(cell)] = floor
			continue
		if WorldArt.lying_flat(spec) or spec.free_place:
			continue
		for cell: Vector2i in Construction.footprint(spec,ZoneManager.tile_at(p),int(building.rot)):
			var key: String = ZoneManager.key(cell)
			var old: String = WorldMap.surface(zone,cell)
			var finish: String = WorldArt.foundation_surface(spec,old,zone.buildings.has("floor:"+key),str(building.get("art_style","")))
			if finish!=old:
				result[key] = finish
	if WorldMap.harbor_tile(zone).x<0:
		for key: String in zone.portals:
			if bounds.has_point(ZoneManager.center(ZoneManager.unkey(key))) and zone.terrain.get(key,"grass")!="water":
				result[key] = "footing_stone"
	return result

func _night_lights(state: Dictionary,paper: ShaderMaterial,night: float) -> void:
	var sources: PackedVector3Array = PackedVector3Array()
	sources.resize(10)
	var extent: Vector2 = get_viewport_rect().size
	paper.set_shader_parameter("screen_extent",extent)
	if night>0.012:
		var transform: Transform2D = get_viewport().get_canvas_transform()
		var lit: Rect2 = Rect2(Vector2.ZERO,extent).grow(270.0)
		var active: int = 0
		for actor: Dictionary in state.actors.values():
			if str(actor.get("held_item",""))!="hand_torch" or active>=sources.size():
				continue
			var at: Vector2 = transform*(_render_contact(actor)-Vector2(0,34))
			if lit.has_point(at):
				sources[active] = Vector3(at.x,at.y,180.0*camera.zoom.x)
				active += 1
		for building: Dictionary in state.zone.buildings.values():
			if active>=sources.size():
				break
			if str(building.kind) not in ["torch","lantern","frost_lamp","wayfarer_lantern"] or not BuildingUse.is_lit(building):
				continue
			var at: Vector2 = transform*(IslandPlayer.point(building)-Vector2(0,29))
			if lit.has_point(at):
				sources[active] = Vector3(at.x,at.y,(145.0 if building.kind=="torch" else 205.0)*camera.zoom.x)
				active += 1
	paper.set_shader_parameter("flames",sources)

func _ground_pressure(patch: Rect2) -> void:
	var w: float = patch.size.x
	var h: float = patch.size.y
	var shape: PackedVector2Array = [Vector2(0,h*.45),Vector2(w*.16,0),Vector2(w*.85,0),
		Vector2(w,h*.45),Vector2(w*.86,h),Vector2(w*.14,h)]
	draw_set_transform(patch.position)
	draw_polygon(shape,PackedColorArray([Color(0.18,0.16,0.12,0.16),Color(0.18,0.16,0.12,0.42),
		Color(0.18,0.16,0.12,0.42),Color(0.18,0.16,0.12,0.16),Color(0.18,0.16,0.12,0.02),Color(0.18,0.16,0.12,0.02)]))
	draw_set_transform(Vector2.ZERO)

func _setting_stone(patch: Rect2) -> void:
	var at: Vector2 = patch.get_center()+Vector2(0,0.5)
	var span: Vector2 = Vector2(patch.size.x*0.61+1.5,patch.size.y*0.70+1.3)
	var stone: PackedVector2Array = []
	var paint: PackedColorArray = []
	for i: int in range(10):
		var radial: Vector2 = Vector2.from_angle(TAU*float(i)/10.0)
		stone.append(span*radial*(0.92+0.10*sin(float(i)*2.4)))
		paint.append(Color("#a4977e") if radial.y>0.12 else Color("#b3a58b"))
	draw_set_transform(at)
	draw_polygon(stone,paint)
	draw_line(Vector2(-span.x*0.61,1.4),Vector2(span.x*0.58,1.8),Color("#93866f"),0.65,true)
	draw_set_transform(Vector2.ZERO)

func _bar(p: Vector2,width: float,fraction: float,color: Color) -> void:
	draw_rect(Rect2(p,Vector2(width,4)),INK)
	draw_rect(Rect2(p+Vector2(1,1),Vector2(maxf(0,width-2)*clampf(fraction,0,1),2)),color)

func _sign(p: Vector2,text: String) -> void:
	var width: float = hud_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	draw_rect(Rect2(p-Vector2(width*0.5+6,13),Vector2(width+12,18)),Color(0.08,0.13,0.12,0.87))
	draw_string(hud_font,p-Vector2(width*0.5,0),text,HORIZONTAL_ALIGNMENT_LEFT,-1,13,PARCHMENT)

func _building(b: Dictionary,p: Vector2) -> void:
	var spec: Dictionary = ConfigDB.entry("buildings",str(b.kind))
	if WorldArt.lying_flat(spec):
		_floor_object(spec,p,int(b.rot))
		return
	var contact: Vector2 = WorldArt.building_contact(spec,p,int(b.rot))
	if float(b.get("sold",0.0))>0.0:
		var lift: float = (1.0-float(b.sold))*14.0
		draw_circle(contact-Vector2(0,WorldArt.building_height(spec)+5.0+lift),3.0,GOLD)

func _floor_object(spec: Dictionary,p: Vector2,rotation: int,tint: Color=Color.WHITE) -> void:
	var size: Vector2 = WorldArt.floor_size(spec,rotation)
	var texture: Texture2D = AssetLoader.texture(WorldArt.catalog_path("buildings",spec),str(spec.id))
	draw_set_transform(p,0.0 if spec.kind=="floor" else PI*0.5*rotation)
	draw_texture_rect(texture,Rect2(-size*0.5,size),false,tint)
	draw_set_transform(Vector2.ZERO)


