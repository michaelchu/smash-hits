extends RefCounted


## The exported game uses Godot's packed imports. A source checkout can
## also start via --script before the editor has built its import cache.
static func instantiate(path: String) -> Node3D:
	if _has_import(path):
		var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
		if scene:
			return scene.instantiate() as Node3D
	var reader := GLTFDocument.new()
	var state := GLTFState.new()
	var err := reader.append_from_file(path, state)
	if err != OK:
		push_error("Could not read %s (%s)" % [path, error_string(err)])
		return null
	return reader.generate_scene(state) as Node3D


static func _has_import(path: String) -> bool:
	if not OS.has_feature("editor"):
		return true
	var metadata := path + ".import"
	if not FileAccess.file_exists(metadata):
		return false
	var remap := ConfigFile.new()
	if remap.load(metadata) != OK:
		return false
	var target: String = remap.get_value("remap", "path", "")
	return not target.is_empty() and FileAccess.file_exists(target)
