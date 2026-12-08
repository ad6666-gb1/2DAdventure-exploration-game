extends SceneTree

const Gesture = preload("res://src/ui/islander_gesture.gd")
const Body = preload("res://src/ui/hero_body_rig.gd")

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var roster: Array = root.get_node("ConfigDB").call("rows","npcs")
	var tested: int = 0
	var arms: int = 0
	for person: Dictionary in roster:
		if person.type=="order":
			continue
		for action: String in Gesture.POSES:
			for heading: int in range(4):
				var silhouette: Dictionary = {}
				for frame: int in range(16):
					var track: Dictionary = Gesture.sample(person.id,action,float(frame)/16.0)
					var pair: Dictionary = Gesture.pair(person.id,heading,54.85,track)
					var active: Array[Vector3] = pair.near.pose
					silhouette[active[2]] = true
					for leg: Vector2 in [Vector2(-7.0,0.0),Vector2(7.0,0.0)]:
						if Body.body_point(leg,pair.near)!=leg:
							_fail("Grounded boot moved at %s/%s/%d/%d" % [person.id,action,heading,frame])
							return
					for arm: Dictionary in [pair.near,pair.far]:
						if arm.is_empty():
							continue
						var links: Array[Vector3] = arm.pose
						var lengths: Vector2 = arm.lengths
						if not is_equal_approx(links[0].distance_to(links[1]),lengths.x) or not is_equal_approx(links[1].distance_to(links[2]),lengths.y):
							_fail("Arm length changed at %s/%s/%d/%d" % [person.id,action,heading,frame])
							return
						arms += 1
					tested += 1
				if silhouette.size()!=16:
					_fail("Repeated hand poses at %s/%s/%d" % [person.id,action,heading])
					return
	for file: String in ["res://assets/sprites/characters/travel/smith_2.png",
			"res://assets/sprites/characters/wardrobe/0_0_2.png"]:
		var art: Texture2D = load(file)
		var source: Image = art.get_image()
		if source.is_compressed():
			source.decompress()
		var cloth: Image = Body.undergarment(art,true).get_image()
		if cloth.get_used_rect().size.y<24:
			_fail("Raised-arm lining lacks coverage: "+file)
			return
		for y: int in range(source.get_height()):
			for x: int in range(source.get_width()):
				if cloth.get_pixel(x,y).a>source.get_pixel(x,y).a+.007:
					_fail("Raised-arm lining escaped the painted silhouette: "+file)
					return
	print("PASS ",tested," articulated NPC poses, ",arms," conserved 3D arms and fixed soles")
	quit()

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)
