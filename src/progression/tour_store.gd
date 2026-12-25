extends RefCounted

## Reject a
## corrupt or newer file without replacing it with a blank season.
const Roster := preload("res://src/players/roster.gd")
const Circuit := preload("res://src/progression/circuit.gd")
const VERSION := 8
const MatchModel := preload("res://src/progression/tour_match.gd")
const MAX_SEASON := 2147483647
const MAX_BYTES := 4194304

var baseline: Array = []
var archive: Array = []
var scores: Array = []

var version := VERSION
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
	baseline = data.get("baseline", [])
	archive = data.get("archive", [])
	scores = data.get("scores", [])
	version = int(data.version)
	athlete = int(data.get("athlete", 0))
	seed_value = int(data.seed)
	season = int(data.season)
	results = data.results
	_revision = text
	return OK


func write(
	base: int,
	number: int,
	log_text: String,
	profile := 0,
	legacy := false,
	seasons: Array = [],
	marks: Array = [],
	baseline_rows: Variant = null
) -> Error:
	var data := {
		"version": 5 if legacy else (7 if baseline_rows == null else VERSION),
		"seed": base,
		"season": number,
		"results": log_text,
		"athlete": profile
	}
	if baseline_rows != null:
		data.baseline = baseline_rows
	if not legacy:
		data.archive = seasons
		data.scores = marks
	if not _valid(data):
		return ERR_INVALID_PARAMETER
	if _path.is_empty():
		return OK
	var text := JSON.stringify(data)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	return _commit(text)


func erase() -> Error:
	if _path.is_empty():
		return OK
	return _commit("")


func _commit(text: String) -> Error:
	# Atomic directory creation serializes the revision check and rename across processes.
	var lock := _path + ".lock"
	var error := DirAccess.make_dir_absolute(lock)
	if error != OK:
		return ERR_BUSY if DirAccess.dir_exists_absolute(lock) else error
	var result := _write_locked(text)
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

	if text.is_empty():
		return DirAccess.remove_absolute(_path)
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
		data.size() != (8 if data.version == VERSION else (7 if data.version == 7 else 5))
		or not _integer(
			data.get("athlete"),
			0,
			65535 if data.version >= 4 else (255 if data.version == 3 else Roster.ALL.size() - 1)
		)
		or not (
			Roster.valid(int(data.athlete))
			or (data.version >= 4 and Roster.World.valid(int(data.athlete)))
			or (data.version >= 5 and Roster.Teams.valid(int(data.athlete)))
		)
	):
		return false
	if not _integer(data.seed, 0, 0x7fffffff) or not data.results is String:
		return false
	return _valid_circuit(data) if data.version == VERSION else _valid_previous(data)


static func _valid_previous(data: Dictionary) -> bool:
	var expanded: bool = data.version >= 6 and not Roster.valid(int(data.get("athlete", 0)))
	return (
		_valid_results(data.results, MatchModel.ROUNDS.size() if expanded else 3)
		and (data.version < 7 or _valid_history(data))
	)


static func _valid_history(data: Dictionary) -> bool:
	if not data.get("archive") is Array or not data.get("scores") is Array:
		return false
	if data.scores.size() > data.results.length() or data.archive.size() >= data.season:
		return false
	for mark: Variant in data.scores:
		if not mark is String or mark.length() > 40:
			return false
	for summary: Variant in data.archive:
		if not _summary_valid(summary):
			return false
	return true


static func _valid_results(results: String, limit: int) -> bool:
	var events := 0
	var rounds := 0
	for result in results:
		if events == 3 or result not in ["W", "L"]:
			return false
		rounds += 1
		if result == "L" or rounds == limit:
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


static func _summary_valid(row: Variant) -> bool:
	if (
		not row is Dictionary
		or not row.has_all(
			[
				"season",
				"rank",
				"points",
				"wins",
				"losses",
				"titles",
				"finishes",
				"opponents",
				"results"
			]
		)
	):
		return false
	for key: String in ["season", "rank", "points", "wins", "losses", "titles"]:
		if not _integer(row[key], 0, MAX_SEASON):
			return false
	if not _valid_placements(row.finishes):
		return false
	if (
		not row.results is String
		or not row.opponents is Array
		or row.opponents.size() != row.results.length()
		or row.opponents.size() > 6 * Circuit.EVENTS.size()
	):
		return false
	for id: Variant in row.opponents:
		if not _integer(id, 0, 65535):
			return false
	return true


static func _valid_placements(items: Variant) -> bool:
	if not items is Array or items.size() not in [3, Circuit.EVENTS.size()]:
		return false
	for placement: Variant in items:
		if not placement is String or placement.length() > 32:
			return false
	return true


static func _valid_circuit(data: Dictionary) -> bool:
	var size := 64 if Roster.Teams.valid(int(data.athlete)) else 128
	if (
		Roster.valid(int(data.athlete))
		or not Circuit.valid_baseline(data.get("baseline"), size)
		or not _valid_history(data)
	):
		return false
	var event := 0
	var stage := 0
	for result in data.results:
		if event >= Circuit.EVENTS.size() or result not in ["W", "L", "S"]:
			return false
		if result == "S" and stage != 0:
			return false
		stage += 1
		if result != "W" or stage == Circuit.rounds(event):
			event += 1
			stage = 0
	return true
