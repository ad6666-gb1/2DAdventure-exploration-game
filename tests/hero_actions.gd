extends SceneTree

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 541867
	var identities: Dictionary = {}
	for index: int in range(28):
		var candidate: Dictionary = AvatarArt.random_style(random)
		if candidate!=AvatarArt.normalize(candidate):
			_fail("random style generated an invalid selection")
			return
		identities[candidate.hash()] = true
		for direction: int in range(3):
			var image: Image = AvatarArtwork.figure(candidate,direction,"").get_image()
			if image.is_compressed():
				image.decompress()
			var bounds: Rect2i = image.get_used_rect()
			var neck: Rect2i = image.get_region(Rect2i(52,104,62,14)).get_used_rect()
			var head_length: float = AvatarArtwork.PLAYER_JAW-float(bounds.position.y)
			var body_length: float = float(bounds.end.y)-AvatarArtwork.PLAYER_JAW
			if bounds.size.y<177 or bounds.size.y>217 or bounds.end.y<214 or neck.size.x<16 or head_length>body_length*0.78:
				_fail("human proportions or collar junction failed in %d, direction %d" % [index,direction])
				return
	if identities.size()!=28:
		_fail("random presets unexpectedly repeated")
		return
	for kind: String in HeroToolMotion.TRACKS:
		var carries_object: bool = kind not in ["hand","unarmed"]
		if carries_object and not ResourceLoader.exists(HeroToolMotion.texture_path(kind),"Texture2D"):
			_fail("missing held tool art for "+kind)
			return
		if carries_object:
			var tool: Image = (load(HeroToolMotion.texture_path(kind)) as Texture2D).get_image()
			if tool.is_compressed():
				tool.decompress()
			var solid_corners: int = 0
			for corner: Vector2i in [Vector2i.ZERO,Vector2i(tool.get_width()-1,0),Vector2i(0,tool.get_height()-1),tool.get_size()-Vector2i.ONE]:
				if tool.get_pixelv(corner).a>0.1:
					solid_corners += 1
			if solid_corners>=2:
				_fail("tool retained the backdrop: "+kind)
				return
		var phases: Dictionary = {}
		var depth_range: Array[float] = []
		for frame: int in range(21):
			var pose: Dictionary = HeroToolMotion.sample(kind,float(frame)/21.0)
			phases[hash(pose)] = true
			depth_range.append(float(pose.depth))
		if phases.size()!=21 or HeroToolMotion.sample(kind,0.0)!=HeroToolMotion.sample(kind,1.0) or depth_range.max()-depth_range.min()<1.0:
			_fail("tool motion freezes or fails to return to neutral: "+kind)
			return
	for kind: String in ["axe","pick"]:
		var swing: Dictionary = HeroToolMotion.sample(kind,0.29)
		var strike: Dictionary = HeroToolMotion.sample(kind,HeroToolMotion.contact_time(kind))
		if swing.grip.y>-15.0 or strike.grip.y<3.0 or strike.angle<1.7 or strike.bend<3.0:
			_fail("wind-up or synchronized contact changed for "+kind)
			return
	var first: Dictionary = HeroToolMotion.resolved("till_plant","starter_hoe",0.30,Vector2(40,0))
	var second: Dictionary = HeroToolMotion.resolved("till_plant","starter_hoe",0.80,Vector2(40,0))
	if first.kind!="hoe" or second.kind!="plant" or first.target!=second.target:
		_fail("first planting must show the hoe, then the seed bag near the same soil")
		return
	print("PASS 28 randomized human looks, 84 standing directions, eight tool motions and three weapon poses")
	quit()

func _fail(detail: String) -> void:
	printerr("FAIL hero actions: ",detail)
	quit(1)
