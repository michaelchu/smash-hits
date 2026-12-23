extends RefCounted

## One host and one guest. Construction is offline. A user action must
## explicitly start host() or join(), then call poll() on each physics tick.
const Lockstep := preload("res://src/network/lockstep.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const PORT := 28427
const LOCAL := "127.0.0.1"
const TIMEOUT := 8.0

var side: int
var port: int
var seed_value: int
var mode: Board.Format
var profiles := PackedInt32Array([0, 0])
var ready := false
var stalled := false
var ended := false
var status := "Offline"
var wants_input: bool:
	get:
		return ready and _queue.wants_input
var frame: int:
	get:
		return _queue.frame if _queue else 0
var near: Command:
	get:
		return _queue.near if _queue else null
var far: Command:
	get:
		return _queue.far if _queue else null

var _listener: TCPServer
var _peer: StreamPeerTCP
var _connected := false
var _silence := 0.0
var _out := PackedByteArray()
var _queue: Lockstep
var _frame_at_poll := 0


## Accept numeric IPv4 only. Never resolve a hostname or bind a wildcard.
static func valid_address(address: String) -> bool:
	if address == LOCAL:
		return true
	if address.length() > 15:
		return false
	var fields := address.split(".")
	if fields.size() != 4:
		return false
	for field in fields:
		var n := field.to_int()
		if str(n) != field or n < 0 or n > 255:
			return false
	var second := fields[1].to_int()
	return (
		fields[0] == "10"
		or (fields[0] == "172" and second >= 16 and second <= 31)
		or (fields[0] == "192" and second == 168)
	)


func host(
	seed_number := 27,
	format_id: int = Board.Format.QUICK,
	bind_port := PORT,
	address := LOCAL,
	athlete := 0
) -> Error:
	close()
	if not valid_address(address) or bind_port < 0 or bind_port > 65535:
		return _finish("Choose a local address and port", ERR_INVALID_PARAMETER)
	if Lockstep.hello(seed_number, format_id, athlete).is_empty():
		return _finish("Invalid match settings", ERR_INVALID_PARAMETER)
	_listener = TCPServer.new()
	var error := _listener.listen(bind_port, address)
	if error != OK:
		return _finish("Could not host on this address and port", error)
	side = 0
	profiles = PackedInt32Array([athlete, 0])
	seed_value = seed_number
	mode = format_id as Board.Format
	port = _listener.get_local_port()
	ended = false
	status = "Waiting for a player"
	return OK


func join(address := LOCAL, host_port := PORT, athlete := 0) -> Error:
	close()
	if not Lockstep.Roster.valid(athlete):
		return _finish("Invalid player", ERR_INVALID_PARAMETER)
	profiles = PackedInt32Array([0, athlete])
	if not valid_address(address) or host_port <= 0 or host_port > 65535:
		return _finish("Choose a local address and port", ERR_INVALID_PARAMETER)
	_peer = StreamPeerTCP.new()
	var error := _peer.connect_to_host(address, host_port)
	if error != OK:
		return _finish("Could not connect", error)
	side = 1
	port = host_port
	ended = false
	status = "Connecting"
	return OK


func close() -> void:
	_finish("Disconnected")
	_queue = null


func _finish(message: String, error := ERR_CONNECTION_ERROR) -> Error:
	if _listener:
		_listener.stop()
		_listener = null
	if _peer:
		_peer.disconnect_from_host()
		_peer = null
	_connected = false
	_out.clear()
	_silence = 0
	ready = false
	stalled = false
	ended = true
	status = message
	return error


func poll(dt: float) -> void:
	_frame_at_poll = frame
	if _listener:
		_accept_connection()
	if not _peer:
		return
	_silence += maxf(dt, 0.0)
	if (
		_peer.poll() != OK
		or _peer.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR]
	):
		_finish("Connection closed")
		return
	if _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		if not _connected:
			_connected = true
			_peer.set_no_delay(true)
			status = "Checking match settings"
			if side == 0 and not _send(Lockstep.hello(seed_value, mode, profiles[0])):
				return
		if not _flush():
			return
		# TCP can split or coalesce records. Leave partial reads on the socket.
		for i in Lockstep.CAPACITY + 1:
			if _peer.get_available_bytes() < Lockstep.SIZE:
				break
			var data := _peer.get_data(Lockstep.SIZE)
			if data[0] != OK:
				_finish("Connection closed")
				return
			if not _receive(data[1]):
				return
			_silence = 0
	if _silence >= TIMEOUT:
		_finish("Connection timed out")


func _receive(bytes: PackedByteArray) -> bool:
	if ready:
		if _queue.receive(bytes):
			return true
		_finish("Invalid or out-of-order input")
		return false
	if (
		not Lockstep.valid_hello(bytes)
		or (side == 0 and bytes != Lockstep.hello(seed_value, mode, profiles[0], bytes[19]))
		or (side == 1 and bytes[19] != 0)
	):
		_finish("Incompatible match settings or game version")
		return false
	if side == 1:
		seed_value = bytes.decode_u32(4)
		mode = bytes[12] as Board.Format
		profiles[0] = bytes[18]
		if not _send(Lockstep.hello(seed_value, mode, profiles[0], profiles[1])):
			return false
	else:
		profiles[1] = bytes[19]
	_queue = Lockstep.new(side)
	ready = true
	status = "Connected"
	return true


func _send(bytes: PackedByteArray) -> bool:
	if _out.size() + bytes.size() > Lockstep.CAPACITY * Lockstep.SIZE:
		_finish("Connection too slow")
		return false
	_out.append_array(bytes)
	return _flush()


func _flush() -> bool:
	if _out.is_empty():
		return true
	var sent := _peer.put_partial_data(_out)
	if sent[0] == ERR_BUSY:
		return true
	if sent[0] != OK:
		_finish("Connection closed")
		return false
	_out = _out.slice(sent[1])
	return true


## Only sample a command when wants_input is true. During a stall keep
## polling and call advance(null, game) to retry the already queued frame.
func advance(command: Command = null, game: Simulation = null) -> bool:
	if not ready:
		return false
	if wants_input:
		if command == null:
			return false
		var bytes := _queue.submit(command, game)
		if bytes.is_empty():
			_finish("Invalid local input")
			return false
		if not _send(bytes):
			return false
	if _queue.consume():
		stalled = false
		status = "Connected"
		return true
	if _queue.desync_frame >= 0:
		_finish("Match desynchronised at frame %d" % _queue.desync_frame)
	else:
		stalled = true
		status = "Waiting for input"
	return false


## Call after stepping the simulation on a successful advance(). Permit
## at most one extra fixed step per poll, using a fresh actionless sample.
func catch_up(game: Simulation = null) -> bool:
	if not ready or frame != _frame_at_poll + 1:
		return false
	var held := _queue.catch_up_input()
	return held != null and advance(held, game)


func _accept_connection() -> void:
	if not _listener.is_connection_available():
		return
	_peer = _listener.take_connection()
	_listener.stop()
	_listener = null
	if not _peer or not valid_address(_peer.get_connected_host().trim_prefix("::ffff:")):
		_finish("Only local connections are supported")
