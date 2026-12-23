@abstract
extends RefCounted

const Lockstep := preload("res://src/network/lockstep.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const TIMEOUT := 8.0
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var side: int
var seed_value: int
var mode: Board.Format
var profiles := PackedInt32Array([0, 0])
var online := false
var room_code := ""
var voted := false
var offered := false
var round_id := 0
var input_delay: float:
	get:
		return float(_input_lead()) / Lockstep.RATE
var ready := false
var stalled := false
var ended := false
var status := "Offline"
var wants_input: bool:
	get:
		return ready and _wants_input()
var frame: int:
	get:
		return _current_frame()
var _web: WebSocketPeer
var _connected := false
var _silence := 0.0


static func valid_code(code: String) -> bool:
	if code.length() != 6:
		return false
	for letter in code:
		if not ALPHABET.contains(letter):
			return false
	return true


func close() -> void:
	_finish("Disconnected")
	online = false
	room_code = ""
	voted = false
	offered = false
	round_id = 0


func _finish(message: String, error := ERR_CONNECTION_ERROR) -> Error:
	if _web:
		_web.close()
		_web = null
	_connected = false
	_silence = 0
	ready = false
	stalled = false
	ended = true
	status = message
	return error


func _connect_socket(url: String, capacity: int, inbound := 0) -> Error:
	_connected = false
	_silence = 0
	_web = WebSocketPeer.new()
	_web.max_queued_packets = capacity
	if inbound > 0:
		_web.inbound_buffer_size = inbound
	return _web.connect_to_url(url)


func result_final(game: Simulation) -> bool:
	return online and game.board.winner >= 0 and game.pause == 0


## A tick returns the number of simulation intervals consumed. Only singles
## may consume another interval after presentation of the first.
func catch_up_tick(_dt: float, _game: Simulation) -> bool:
	return false


@abstract func tick(dt: float, game: Simulation, command: Command) -> int
@abstract func create_match() -> Simulation
@abstract func poll(dt: float) -> void
@abstract func request_rematch() -> void
@abstract func open_room(url: String, code: String, format_id: int, athlete: int) -> Error
@abstract func _input_lead() -> int
@abstract func _current_frame() -> int
@abstract func _wants_input() -> bool
