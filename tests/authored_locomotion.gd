extends SceneTree

const PLAYER: String = "res://src/ui/animated_figure.gd"

func _initialize() -> void:
	call_deferred("_run")

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)

func _run() -> void:
	if not ResourceLoader.exists(PLAYER,"Script"):
		_fail("there is no complete-cel locomotion player")
		return
	var player: Script = load(PLAYER)
	var unique: Dictionary = {}
	for frame: int in range(6):
		var first: int = player.call("frame_at",(float(frame)+.2)/6.0,6)
		var later: int = player.call("frame_at",(float(frame)+.75)/6.0,6)
		if first!=later or first!=frame or player.call("frame_at",1.0+(float(frame)+.2)/6.0,6)!=frame:
			_fail("a six-pose clip changes texture within the frame hold or at the wrap")
			return
		unique[first] = true
	if unique.size()!=6:
		_fail("the player skipped a complete painted cel")
		return
	for slot: int in range(12):
		var progress: float = (slot+.5)/12.0
		var expected: Rect2i = Rect2i(Vector2i(slot,2)*AvatarArtwork.SIZE,AvatarArtwork.SIZE)
		if player.call("source_region",2,progress)!=expected or player.call("source_region",3,progress)!=expected:
			_fail("the two horizontal facings should sample the same unchanged profile cel")
			return
	var appearance: Dictionary = AvatarArt.DEFAULT.duplicate()
	appearance.merge({"accessory":0,"skin":3,"hair_color":2,"outfit_color":4},true)
	var base: Image = Image.create_empty(164,224,false,Image.FORMAT_RGBA8)
	var mask: Image = Image.create_empty(164,224,false,Image.FORMAT_RGBA8)
	var shape: Rect2i = Rect2i(45,24,74,193)
	base.fill_rect(shape,Color("#8d7066"))
	mask.fill_rect(Rect2i(45,24,74,50),Color.RED)
	mask.fill_rect(Rect2i(45,74,74,50),Color.GREEN)
	mask.fill_rect(Rect2i(45,124,74,93),Color.BLUE)
	var painted: Image = AvatarArtwork.custom_motion_cel(appearance,base,mask,1,{"crown":[45,24,119]})
	if painted.get_used_rect()!=shape or painted.get_pixel(82,38)==base.get_pixel(82,38) or +			painted.get_pixel(82,90)==base.get_pixel(82,90) or painted.get_pixel(82,145)==base.get_pixel(82,145):
		_fail("the complete cel does not retain its silhouette while applying all three dyes")
		return
	if AvatarArtwork.motion_actor(appearance,"")!="0_0" or AvatarArtwork.motion_actor({},"farmer")!="farmer":
		_fail("actor selection discarded the exact outfit and hair or distinct NPC identity")
		return
	var track: RefCounted = player.new()
	track.call("advance","idle",0.0,44.0,1.0/60.0,true)
	if track.get("clip")!="":
		_fail("a world snap should show a stable pose")
		return
	track.call("advance","walk",1.0,44.0,1.0/60.0,false)
	var phase: float = track.get("phase")
	if track.get("clip")!="walk" or phase<=0.0:
		_fail("the first actual movement should begin the walk from the supported passing pose")
		return
	track.call("advance","walk",0.0,44.0,1.0/60.0,false)
	if track.get("phase")!=phase:
		_fail("an actor failing to move should not advance the walk cycle")
		return
	track.call("advance","run",1.0,54.0,1.0/60.0,false)
	if track.get("clip")!="walk" or float(track.get("phase"))<=phase:
		_fail("switching speed must continue the walk until the matching contact beat")
		return
	for tick: int in range(45):
		track.call("advance","run",1.7,54.0,1.0/60.0,false)
	if track.get("clip")!="run":
		_fail("the runner never switched to the run clip")
		return
	phase = track.get("phase")
	track.call("advance","idle",0.0,54.0,1.0/60.0,false)
	if track.get("clip")!="run" or float(track.get("phase"))<phase:
		_fail("release should finish the nearest stable complete cel without rewinding")
		return
	for tick: int in range(16):
		track.call("advance","idle",0.0,54.0,1.0/60.0,false)
	if track.get("clip")!="" or float(track.get("phase"))-phase>1.0/6.0:
		_fail("the actor continued a full step in place before settling")
		return
	print("PASS full-cel texture holds and dye silhouette, grounded cycle transitions and stable stop")
	quit()
