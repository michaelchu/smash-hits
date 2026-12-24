extends RefCounted

## Side IDs stay fixed for the whole match. Camera-relative +Z always faces
## side 0. A change of ends moves the camera with that side.
enum Format { CLASSIC, FIFTEEN, QUICK }

const Config := preload("res://src/simulation/config.gd")
const LINE_WIDTH := 0.040
# Vector3 stores boundary coordinates as floats, Config stores doubles.
const LINE_EPSILON := 0.000001

var rally_practice := false
var format: Format
var target := 21
var cap := 30
var games_to_win := 2
var change_at := 11

var score: Array[int] = [0, 0]
var games: Array[int] = [0, 0]
var history: Array[Vector2i] = []
var server: int
var winner := -1
var game_over := false
var ends_swapped := false
var changed_ends := false


func _init(mode := Format.CLASSIC, first_server := 0) -> void:
	format = mode
	match mode:
		Format.FIFTEEN:
			target = 15
			cap = 21
			change_at = 8
		Format.QUICK:
			target = 11
			cap = 15
			games_to_win = 1
			change_at = 6
	restart(first_server)


func restart(first_server := 0) -> void:
	score.fill(0)
	games.fill(0)
	history.clear()
	server = first_server
	winner = -1
	game_over = false
	ends_swapped = false
	changed_ends = false


## Call once per decided rally. A let just replays with no award.
func award(side: int) -> bool:
	if game_over or side < 0 or side > 1:
		return false
	server = side
	score[side] += 1
	# Keep service parity and doubles rotation without a game boundary.
	if rally_practice:
		return true
	var points := score[side]
	var opposing := score[1 - side]
	game_over = points == cap or (points >= target and points - opposing >= 2)
	if game_over:
		history.append(Vector2i(score[0], score[1]))
		games[side] += 1
		if games[side] == games_to_win:
			winner = side
		changed_ends = winner == -1
	else:
		# Both sides are one game from victory in a deciding game.
		var deciding := games[0] == games_to_win - 1 and games[1] == games_to_win - 1
		changed_ends = deciding and points == change_at and opposing < change_at
	if changed_ends:
		ends_swapped = not ends_swapped
	return true


## Hold each completed score through the point announcement. Its winner
## already owns service for the next game.
func next_game() -> bool:
	if not game_over or winner != -1:
		return false
	score.fill(0)
	game_over = false
	changed_ends = false
	return true


## X sign of either player's box. Both stand on their own right for an
## even serving score, and both on their own left for an odd one.
func service_sign(side: int) -> int:
	var right := 1 if side == 0 else -1
	return right if score[server] % 2 == 0 else -right


func _width(config: Config) -> float:
	return config.half_width


func _service_limit(config: Config) -> float:
	return config.half_length


## The centre stripe counts as in for either service court.
func service_in(point: Vector3, config: Config) -> bool:
	var receiver := 1 - server
	return (
		landing_in(point, receiver, config)
		and absf(point.z) <= _service_limit(config) + LINE_EPSILON
		and absf(point.z) >= config.short_service - LINE_EPSILON
		and point.x * service_sign(receiver) >= -LINE_WIDTH / 2.0 - LINE_EPSILON
	)


## Test a foot contact point, excluding all boundary paint. A caller with
## foot geometry can check every extremity of each sole.
func stance_in(point: Vector3, side: int, config: Config) -> bool:
	var x := point.x * service_sign(side)
	var depth := absf(point.z)
	return (
		landing_in(point, side, config)
		and x > LINE_WIDTH / 2.0 + LINE_EPSILON
		and x < _width(config) - LINE_WIDTH - LINE_EPSILON
		and depth > config.short_service + LINE_WIDTH + LINE_EPSILON
		and depth < _service_limit(config) - LINE_WIDTH - LINE_EPSILON
	)


func landing_in(point: Vector3, receiver: int, config: Config) -> bool:
	return _inside(point, receiver, _width(config), config.half_length)


## Court extents include the paint. The simulated point is the first
## contact with the floor, independent of the enlarged display mesh.
static func singles_in(point: Vector3, receiver: int, config: Config) -> bool:
	return _inside(point, receiver, config.half_width, config.half_length)


static func _inside(point: Vector3, receiver: int, width: float, length: float) -> bool:
	var depth := point.z if receiver == 0 else -point.z
	return depth > 0.0 and depth <= length + LINE_EPSILON and absf(point.x) <= width + LINE_EPSILON


func sync_state() -> Array:
	return [
		format,
		server,
		score,
		games,
		history,
		winner,
		ends_swapped,
		game_over,
		changed_ends,
		rally_practice
	]
