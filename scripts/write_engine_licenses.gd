extends SceneTree

func _initialize() -> void:
	var out: FileAccess = FileAccess.open("res://release/Godot-Licenses.txt",FileAccess.WRITE)
	if out==null:
		quit(1)
		return
	out.store_line("Godot Engine " + str(Engine.get_version_info().string))
	out.store_line(Engine.get_license_text())
	out.store_line("\nIncluded components\n")
	for component: Dictionary in Engine.get_copyright_info():
		out.store_line(str(component.name))
		for part: Dictionary in component.parts:
			for owner: String in part.copyright:
				out.store_line(owner)
			out.store_line("License: " + str(part.license))
		out.store_line("")
	for id: String in Engine.get_license_info():
		out.store_line("\n--- " + id + " ---\n")
		out.store_line(str(Engine.get_license_info()[id]))
	out.close()
	quit()

