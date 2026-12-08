extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures: int = 0
	var motion: RefCounted = load("res://src/ui/encounter_motion.gd").new()
	var step: float = 1.0/144.0
	var row: Dictionary = {"action":"walk","kind":"wolf"}
	for index: int in range(96):
		var displacement: Vector2 = Vector2(1.0,0.0) if index%2==0 else Vector2.ZERO
		motion.advance(row,displacement,step,85.0,64.0)
		if motion.pose!="walk":
			failures += 1
	if failures>0:
		printerr("FAIL creature switched out of walk ",failures," times across consecutive high-refresh samples")
		quit(1)
		return
	for index: int in range(24):
		motion.advance(row,Vector2.ZERO,step,85.0,64.0)
	if motion.pose!="idle":
		printerr("FAIL blocked creature did not settle")
		quit(1)
		return
	var samples: RefCounted = load("res://src/ui/world_motion.gd").new()
	samples.capture_network("home",[{"hero":{"x":10.0,"y":15.0}}],10,1000000)
	samples.capture_network("home",[{"hero":{"x":15.0,"y":15.0}}],11,1068000)
	var early: Vector2 = samples.locate("home","hero",Vector2(15,15),samples.network_weight(1090000))
	samples.capture_network("home",[{"hero":{"x":20.0,"y":15.0}}],12,1103000)
	var late: Vector2 = samples.locate("home","hero",Vector2(20,15),samples.network_weight(1103000))
	if early.x<=10.0 or late.x<=early.x or late.x>early.x+1.5:
		printerr("FAIL an irregular LAN update interrupted buffered stride playback")
		quit(1)
		return
	samples.capture_network("meadow",[{"hero":{"x":120.0,"y":45.0}}],13,1150000)
	if samples.locate("meadow","hero",Vector2(120,45),samples.network_weight(1150000))!=Vector2(120,45):
		printerr("FAIL the network buffer joined two unrelated zones")
		quit(1)
		return
	var assets: Node = root.get_node("AssetLoader")
	for index: int in range(18):
		var image: Image = Image.create_empty(1024,1024,false,Image.FORMAT_RGBA8)
		assets.call("_remember","budget-%d" % index,ImageTexture.create_from_image(image))
	var resident: Dictionary = assets.call("texture_memory")
	if resident.static_bytes!=64*1024*1024 or assets.cache.has("budget-0") or not assets.cache.has("budget-17"):
		printerr("FAIL static art exceeded the bounded cache or discarded newly used art")
		quit(1)
		return
	var world: Node = load("res://src/ui/world_view.gd").new()
	root.add_child(world)
	var fixture: Sprite2D = Sprite2D.new()
	world.add_child(fixture)
	world.entries.fixture = fixture
	var terrain: Dictionary = {"1,1":{"kind":"tree"}}
	world.prop_source = terrain
	world.update_view({},0.0)
	if not fixture.is_queued_for_deletion() or not world.entries.is_empty() or not world.prop_source.is_empty() or terrain.is_empty():
		printerr("FAIL returning to the title retained zone sprites or discarded saved terrain")
		quit(1)
		return
	print("PASS high-refresh gaps, network jitter, blocked stop, 64 MiB static-art eviction and release of title-hidden sprites")
	quit()
