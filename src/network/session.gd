extends RefCounted

## One host and one guest. Construction is offline. A user action must
## explicitly call host(), join() or open_room(), then call poll() on each physics tick.
const Lockstep := preload("res://src/network/lockstep.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const PORT := 28427
const LOCAL := "127.0.0.1"
const TIMEOUT := 8.0
const WAIT_FOR_GUEST := 305.0
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

var side: int
var port: int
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
var near: Command:
	get:
		return _queue.near if _queue else null
var far: Command:
	get:
		return _queue.far if _queue else null

var _web: WebSocketPeer
var _paired := false
var _awaiting_hello := false
var _listener: TCPServer
var _peer: StreamPeerTCP
var _connected := false
var _silence := 0.0
var _out := PackedByteArray()
var _queue: Lockstep
var _frame_at_poll := 0


func _input_lead() -> int:
	return Lockstep.ONLINE_LEAD if online else Lockstep.LEAD


func _wants_input() -> bool:
	return _queue.wants_input


func _current_frame() -> int:
	return _queue.frame if _queue else 0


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


static func valid_code(code: String) -> bool:
	if code.length() != 6:
		return false
	for letter in code:
		if not ALPHABET.contains(letter):
			return false
	return true


## The relay assigns the creator a code. The game never accepts a URL from
## another player. Joining requires only the six characters, not their IP.
func open_room(url: String, code: String, format_id: int, athlete: int) -> Error:
	close()
	if not code.is_empty() and not valid_code(code):
		return _finish("Enter a six-character room code", ERR_INVALID_PARAMETER)
	if Lockstep.hello(0, format_id, athlete).is_empty():
		return _finish("Invalid match settings", ERR_INVALID_PARAMETER)
	_web = WebSocketPeer.new()
	_web.max_queued_packets = 64
	var error := _web.connect_to_url(url)
	if error != OK:
		return _finish("Could not connect to the room server", error)
	online = true
	room_code = code
	side = 0 if code.is_empty() else 1
	profiles = PackedInt32Array([0, 0])
	profiles[side] = athlete
	seed_value = randi() & 0x7fffffff
	mode = format_id as Board.Format
	ended = false
	status = "Creating room" if side == 0 else "Joining room"
	return OK


func request_rematch() -> void:
	if online and ready and not voted:
		voted = _text("REMATCH")


func close() -> void:
	_finish("Disconnected")
	_queue = null
	online = false
	room_code = ""
	voted = false
	offered = false
	round_id = 0


func _finish(message: String, error := ERR_CONNECTION_ERROR) -> Error:
	if _web:
		_web.close()
		_web = null
	_paired = false
	_awaiting_hello = false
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
	if _web:
		_poll_room(maxf(dt, 0.0))
	else:
		_poll_lan(dt)


func _poll_lan(dt: float) -> void:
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


func _poll_room(dt: float) -> void:
	_web.poll()
	_silence += dt
	var state := _web.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		var reason := _web.get_close_reason()
		_finish(reason.left(90) if not reason.is_empty() else "Room connection closed")
		return
	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			if not _text("CREATE" if side == 0 else "JOIN " + room_code):
				return
		for i in mini(_web.get_available_packet_count(), Lockstep.ONLINE_CAPACITY + 4):
			var packet := _web.get_packet()
			if _web.was_string_packet():
				if not _control(packet.get_string_from_utf8()):
					return
			elif not _paired:
				_finish("Unexpected match input")
				return
			elif not _receive(packet):
				return
			# Stale inputs from the previous round cannot extend the handshake.
			if not _awaiting_hello or packet.size() != Lockstep.SIZE:
				_silence = 0
	var waiting := side == 0 and not room_code.is_empty() and not _paired
	if _silence >= (WAIT_FOR_GUEST if waiting else TIMEOUT):
		_finish("Room expired" if waiting else "Connection timed out")


func _text(message: String) -> bool:
	if _web.send_text(message) == OK:
		return true
	_finish("Room connection closed")
	return false


func _control(message: String) -> bool:
	if message.begins_with("ERROR "):
		_finish(message.substr(6, 90))
		return false
	if side == 0 and room_code.is_empty() and message.begins_with("ROOM "):
		var code := message.substr(5)
		if valid_code(code):
			room_code = code
			status = "Waiting for a player"
			return true
	if message == "START" and not _paired and not room_code.is_empty():
		_paired = true
		status = "Checking match settings"
		return side == 1 or _send(Lockstep.hello(seed_value, mode, profiles[0], 0, true))
	if message == "OFFER" and ready and not offered:
		offered = true
		return true
	if message == "AGAIN" and ready and voted:
		round_id += 1
		seed_value = (seed_value + 1) & 0x7fffffff
		_queue = Lockstep.new(side, true)
		_frame_at_poll = 0
		voted = false
		offered = false
		stalled = false
		_awaiting_hello = true
		return _send(_round_hello())
	_finish("Invalid room response")
	return false


func _round_hello() -> PackedByteArray:
	return Lockstep.hello(seed_value, mode, profiles[0], profiles[1], online)


func _receive(bytes: PackedByteArray) -> bool:
	# Each player keeps sending commands until AGAIN. A fresh hello from each
	# side separates late commands from the new round on the ordered stream.
	if _awaiting_hello:
		if bytes.size() == Lockstep.SIZE and bytes[3] == Lockstep.INPUT:
			return true
		if bytes != _round_hello():
			_finish("Incompatible rematch settings")
			return false
		_awaiting_hello = false
		return true
	if ready:
		if _queue.receive(bytes):
			return true
		_finish("Invalid or out-of-order input")
		return false
	return _handshake(bytes)


func _handshake(bytes: PackedByteArray) -> bool:
	if (
		not Lockstep.valid_hello(bytes, online)
		or (side == 0 and bytes != Lockstep.hello(seed_value, mode, profiles[0], bytes[19], online))
		or (side == 1 and bytes[19] != 0)
	):
		_finish("Incompatible match settings or game version")
		return false
	if side == 1:
		seed_value = bytes.decode_u32(4)
		mode = bytes[12] as Board.Format
		profiles[0] = bytes[18]
		if not _send(_round_hello()):
			return false
	else:
		profiles[1] = bytes[19]
	_queue = Lockstep.new(side, online)
	ready = true
	status = "Connected"
	return true


func _send(bytes: PackedByteArray) -> bool:
	if _web:
		if _web.get_current_outbound_buffered_amount() > Lockstep.ONLINE_CAPACITY * Lockstep.SIZE:
			_finish("Connection too slow")
			return false
		if _web.put_packet(bytes) != OK:
			_finish("Room connection closed")
			return false
		return true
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
