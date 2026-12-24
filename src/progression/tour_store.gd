extends RefCounted

## The save stores three events of at most three rounds each. Reject a
## corrupt or newer file without replacing it with a blank season.
const Roster := preload("res://src/players/roster.gd")
const VERSION := 3
const MAX_SEASON := 2147483647
const MAX_BYTES := 1024

var athlete := 0
var seed_value: int
var season: int
var results: String
var _path: String
var _revision := ""


func _init(path: String) -> void:
	_path = path


func read() -> Error:
	if _path.is_empty() or not FileAccess.file_exists(_path):
		return ERR_FILE_NOT_FOUND
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_length() > MAX_BYTES:
		return ERR_FILE_CORRUPT
	var text := file.get_as_text()
	var parser := JSON.new()
	if parser.parse(text) != OK or not _valid(parser.data):
		return ERR_FILE_CORRUPT
	var data: Dictionary = parser.data
	athlete = int(data.get("athlete", 0))
	seed_value = int(data.seed)
	season = int(data.season)
	results = data.results
	_revision = text
	return OK


func write(base: int, number: int, log_text: String, profile := 0) -> Error:
	var data := {
		"version": VERSION, "seed": base, "season": number, "results": log_text, "athlete": profile
	}
	if not _valid(data):
		return ERR_INVALID_PARAMETER
	if _path.is_empty():
		return OK
	# Atomic directory creation serializes the revision check and rename across processes.
	var lock := _path + ".lock"
	var error := DirAccess.make_dir_absolute(lock)
	if error != OK:
		return ERR_BUSY if DirAccess.dir_exists_absolute(lock) else error
	var result := _write_locked(JSON.stringify(data))
	if DirAccess.remove_absolute(lock) != OK:
		push_warning("Could not release tour save lock at " + lock)
	return result


func _write_locked(text: String) -> Error:
	# Refuse to overwrite an unread, corrupt or externally updated tour.
	if FileAccess.file_exists(_path):
		var existing := FileAccess.open(_path, FileAccess.READ)
		if existing == null:
			return FileAccess.get_open_error()
		if (
			_revision.is_empty()
			or existing.get_length() > MAX_BYTES
			or existing.get_as_text() != _revision
		):
			return ERR_BUSY
		existing.close()
	elif not _revision.is_empty():
		return ERR_FILE_NOT_FOUND

	return _replace(text)


func _replace(text: String) -> Error:
	var temp := _path + ".%d.%d.tmp" % [OS.get_process_id(), get_instance_id()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(text)
	file.flush()
	var status := file.get_error() if written else ERR_FILE_CANT_WRITE
	file.close()
	if status == OK:
		status = DirAccess.rename_absolute(temp, _path)
	if status != OK:
		DirAccess.remove_absolute(temp)
	else:
		_revision = text
	return status


static func _valid(data: Variant) -> bool:
	if not data is Dictionary or not data.has_all(["version", "seed", "season", "results"]):
		return false
	if not _integer(data.version, 1, VERSION) or not _integer(data.season, 1, MAX_SEASON):
		return false
	if data.version == 1:
		if data.size() != 4:
			return false
	elif (
		data.size() != 5
		or not _integer(
			data.get("athlete"), 0, 255 if data.version == VERSION else Roster.ALL.size() - 1
		)
		or not Roster.valid(int(data.athlete))
	):
		return false
	if not _integer(data.seed, 0, 0x7fffffff) or not data.results is String:
		return false
	return _valid_results(data.results)


static func _valid_results(results: String) -> bool:
	var events := 0
	var rounds := 0
	for result in results:
		if events == 3 or result not in ["W", "L"]:
			return false
		rounds += 1
		if result == "L" or rounds == 3:
			events += 1
			rounds = 0
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (
		(value is int or value is float)
		and value >= low
		and value <= high
		and value == floor(value)
	)
