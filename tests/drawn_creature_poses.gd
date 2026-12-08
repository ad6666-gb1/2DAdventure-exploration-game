extends SceneTree

const FRAME := Vector2i(152,146)
const DEFEAT_FRAME := Vector2i(256,210)
const GRID := Vector2i(16,4)
const FLYING: Array[String] = ["wasp","bat"]
const GROUNDED: Array[String] = ["boar","slime","hare","crab"]

func _initialize() -> void:
	var roster: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/enemies.json"))
	if not roster is Array or roster.is_empty():
		_fail("Creature roster unavailable")
		return
	var poses: Array[String] = EncounterMotion.POSES.duplicate()
	poses.append("defeat")
	var count: int = 0
	var complete_count: int = 0
	for row: Dictionary in roster:
		var creature: String = row.id
		var verified: int = 0
		for pose: String in poses:
			var file: String = EncounterMotion.defeat_path(creature) if pose=="defeat" else EncounterMotion.texture_path(creature,pose)
			if not file.begins_with(EncounterMotion.PAINTED_ART):
				_fail("Missing published %s %s atlas" % [creature,pose])
				return
			if not _verify(creature,pose,file):
				return
			verified += 1
		count += verified
		if verified==poses.size():
			complete_count += 1
	print("PASS ",count," published whole-creature action atlases, ",complete_count," complete species")
	print("PASS all headings, independently drawn keys, profile mirroring, ground and flight contact")
	quit()

func _verify(creature: String,pose: String,file: String) -> bool:
	var filename: String = file.get_file()
	var texture: Texture2D = load(file) as Texture2D
	var image: Image = texture.get_image() if texture!=null else null
	var cell: Vector2i = DEFEAT_FRAME if pose=="defeat" else FRAME
	if image==null or image.get_size()!=cell*GRID:
		return _fail("Missing or malformed whole-creature atlas "+filename)
	for heading: int in range(GRID.y):
		var hashes: Dictionary = {}
		var highest: int = cell.y
		var lowest: int = 0
		var first: Rect2i
		var last: Rect2i
		for index: int in range(GRID.x):
			var art: Image = image.get_region(Rect2i(Vector2i(index,heading)*cell,cell))
			var rect: Rect2i = art.get_used_rect()
			if not rect.has_area() or rect.position.x<1 or rect.position.y<1 or rect.end.x>=cell.x or rect.end.y>=cell.y:
				return _fail("Empty or clipped pose %s row %d frame %d" % [filename,heading,index])
			if index==0:
				first = rect
			if index==12:
				last = rect
			hashes[hash(art.get_data())] = true
			if heading==2:
				var right: Image = image.get_region(Rect2i(Vector2i(index,3)*cell,cell))
				right.flip_x()
				if not _same_paint(art,right,rect):
					return _fail("Misregistered left-facing profile %s frame %d" % [filename,index])
			var contact: int = _floor_row(art,rect)
			highest = mini(highest,contact)
			lowest = maxi(lowest,contact)
		if pose in ["walk","run"]:
			if hashes.size()!=6:
				return _fail("Expected six distinct travel keys in "+filename)
			if creature in FLYING and lowest>112:
				return _fail("Flying creature landed in a travel clip "+filename)
			if creature in GROUNDED and abs(lowest-117)>1:
				return _fail("Planted body or flight phase missed the ground registration in "+filename)
			if creature in ["boar","slime","hare"] and pose=="run" and highest>=lowest-2:
				return _fail("Missing spring phase for "+filename)
		elif pose=="defeat":
			if hashes.size()<4 or last.size.y>=first.size.y:
				return _fail("Defeat needs a visible rest pose below the initial body "+filename)
		elif hashes.size()!=4 and not (pose=="sleep" and hashes.size()==6):
			return _fail("Expected at least four distinct action keys in "+filename)
	return true

func _same_paint(left: Image,right: Image,rect: Rect2i) -> bool:
	if rect!=right.get_used_rect():
		return false
	if left.get_data()==right.get_data():
		return true
	# Texture import fills RGB outside the painted silhouette to avoid sampling dark borders.
	for y: int in range(rect.position.y,rect.end.y):
		for x: int in range(rect.position.x,rect.end.x):
			var paint: Color = left.get_pixel(x,y)
			var mirrored: Color = right.get_pixel(x,y)
			if paint.a!=mirrored.a or (paint.a>=0.1 and paint!=mirrored):
				return false
	return true

func _floor_row(art: Image,rect: Rect2i) -> int:
	for y: int in range(rect.end.y-1,rect.position.y-1,-1):
		var painted: int = 0
		for x: int in range(rect.position.x,rect.end.x):
			if art.get_pixel(x,y).a>=0.54:
				painted += 1
		if painted>=2:
			return y+1
	return rect.end.y

func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
