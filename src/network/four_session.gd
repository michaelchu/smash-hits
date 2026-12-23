extends "res://src/network/session_base.gd"

## The room sequencer orders commands. Each device independently runs all
## four athletes, including the same seeded AI for every vacant seat.
const BUNDLE := 5 + Lockstep.SIZE * 4
const HISTORY := 40 * Lockstep.RATE
const GRACE := 30.0
var host_seat := -1
var humans := 0
var active_humans := 0
var cpu := 0
var ready_mask := 0
var votes := 0
var level := 1
var division := Lockstep.Roster.Pair.MEN
var quality := "Connecting"
var reconnecting := false
var swaps := PackedInt32Array([-1, -1, -1, -1])
var waiting_to_play: bool:
	get:
		return ready and (reconnecting or not (active_humans & (1 << side)) or _played < _resume_at)

var _url := ""
var _token := ""
var _request := ""
var _initial_mode := -1
var _lead := Lockstep.ONLINE_LEAD
var _played := 0
var _sent := 0
var _resume_at := 0
var _pending: Array[PackedByteArray] = []
var _retry := 0.0
var _deadline := 0
var _ping := 0.0


func _input_lead() -> int:
	return _lead


func _current_frame() -> int:
	return _played


# A graceful close may span multiple physics ticks. Leave close-reason
# handling to poll() and preserve pending input until the socket opens again.
func _open_socket() -> bool:
	return _web != null and _web.get_ready_state() == WebSocketPeer.STATE_OPEN


func _wants_input() -> bool:
	return _open_socket() and not waiting_to_play and _sent <= _played + _lead


func open_room(url: String, code: String, format_id: int, athlete: int) -> Error:
	close()
	if not code.is_empty() and not valid_code(code):
		return _finish("Enter a six-character room code", ERR_INVALID_PARAMETER)
	_url = url
	online = true
	ended = false
	status = "Connecting"
	_initial_mode = format_id if code.is_empty() else -1
	_request = "CREATE %d" % athlete if code.is_empty() else "JOIN %s %d" % [code, athlete]
	if not _connect_room():
		return _finish("Could not reach room server")
	return OK


func _connect_room() -> bool:
	_ping = 0
	return _connect_socket(_url, 512, 1024 * 1024) == OK


func close() -> void:
	if _open_socket():
		_web.send_text("LEAVE")
	super.close()
	_token = ""
	_request = ""
	_pending.clear()
	reconnecting = false
	_played = 0


func _send_control(message: String) -> void:
	if _connected and not reconnecting and _open_socket() and _web.send_text(message) != OK:
		_retry_later()


func set_profile(id: int) -> void:
	_send_control("PROFILE %d" % id)


func switch_seat(seat: int) -> void:
	_send_control("SEAT %d" % seat)


func toggle_cpu(seat: int) -> void:
	_send_control("CPU %d" % seat)


func toggle_ready() -> void:
	_send_control("READY")


func set_format(id: int) -> void:
	_send_control("FORMAT %d" % id)


func set_level(id: int) -> void:
	_send_control("LEVEL %d" % id)


func set_lineup(pair: Lockstep.Roster.Pair) -> void:
	_send_control("LINEUP %d" % pair)


func begin() -> void:
	_send_control("START")


func request_rematch() -> void:
	if ready and not voted and not reconnecting:
		voted = true
		_send_control("REMATCH")


func _retry_later() -> void:
	if not ready or _token.is_empty():
		_finish("Room connection closed")
		return
	if _web:
		_web.close()
		_web = null
	if not reconnecting:
		_deadline = Time.get_ticks_msec() + int(GRACE * 1000)
	reconnecting = true
	quality = "Reconnecting"
	_connected = false
	_retry = 0.6
	_pending.clear()
	_request = "RESUME %s %s %d %d" % [room_code, _token, round_id, _played]


func poll(dt: float) -> void:
	if ended:
		return
	if reconnecting and Time.get_ticks_msec() >= _deadline:
		_finish("Reconnect expired")
		return
	if not _web:
		_retry -= dt
		if _retry <= 0 and not _connect_room():
			_retry_later()
		return
	_silence += dt
	_web.poll()
	if _web.get_ready_state() == WebSocketPeer.STATE_CLOSED or _silence >= TIMEOUT:
		var reason := (
			_web.get_close_reason() if _web.get_ready_state() == WebSocketPeer.STATE_CLOSED else ""
		)
		if reason.is_empty() or reason == "Input timeout":
			_retry_later()
		else:
			_finish(reason.left(90))
		return
	if _web.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_pump(dt)


func _pump(dt: float) -> void:
	if not _connected:
		_connected = true
		if _web.send_text("%s %d" % [_request, Lockstep.RULESET]) != OK:
			_retry_later()
			return
	_ping -= dt
	if not reconnecting and _ping <= 0:
		_ping = 2
		_send_control("PING %d" % Time.get_ticks_msec())
	while _web and _web.get_available_packet_count() > 0:
		_silence = 0
		var bytes := _web.get_packet()
		if _web.was_string_packet():
			_notice(bytes.get_string_from_utf8())
		elif not _enqueue(bytes):
			_finish("Invalid room input")


func _notice(message: String) -> void:
	if message == "ERROR Input timeout":
		_retry_later()
	elif message.begins_with("ERROR "):
		_finish(message.substr(6, 90))
	elif message.begins_with("WARN "):
		status = message.substr(5, 90)
	elif message.begins_with("PONG "):
		var ms := clampi(Time.get_ticks_msec() - message.substr(5).to_int(), 0, 10000)
		quality = "%d ms" % ms
		if not ready:
			_send_control("RTT %d" % ms)
	else:
		var state: Variant = JSON.parse_string(message)
		if state is not Dictionary or not _apply_state(state):
			_finish("Invalid room state")


func _apply_state(state: Dictionary) -> bool:
	if not state.has_all(
		[
			"code",
			"token",
			"slot",
			"host",
			"profiles",
			"swaps",
			"ready",
			"votes",
			"humans",
			"cpu",
			"level",
			"lineup",
			"format",
			"seed",
			"round",
			"lead",
			"frame"
		]
	):
		return false
	if (
		not valid_code(state.code)
		or state.profiles.size() != 4
		or state.swaps.size() != 4
		or not int(state.slot) in range(4)
		or not int(state.host) in range(4)
		or not int(state.format) in range(Board.Format.size())
		or not int(state.level) in range(3)
		or not int(state.lineup) in range(Lockstep.Roster.LINEUPS.size())
	):
		return false
	var ids := PackedInt32Array(state.profiles)
	for id in ids:
		if not Lockstep.Roster.valid(id):
			return false
	side = int(state.slot)
	host_seat = int(state.host)
	room_code = state.code
	_token = state.token
	profiles = ids
	swaps = PackedInt32Array(state.swaps)
	ready_mask = int(state.ready)
	votes = int(state.votes)
	voted = bool(votes & (1 << side))
	offered = bool(votes & ~(1 << side))
	humans = int(state.humans)
	cpu = int(state.cpu)
	level = int(state.level)
	division = int(state.lineup) as Lockstep.Roster.Pair
	mode = int(state.format) as Board.Format
	seed_value = int(state.seed)
	status = ""
	var resumed := reconnecting
	reconnecting = false
	var next_round := int(state.round)
	if next_round != round_id:
		round_id = next_round
		active_humans = humans
		_played = 0
		_pending.clear()
		resumed = true
	ready = round_id > 0
	if ready and resumed:
		_lead = clampi(int(state.lead), 12, 32)
		_resume_at = int(state.frame)
		_sent = _resume_at
		stalled = false
		for i in _lead:
			if not _submit(Command.new(), null):
				break
	if _initial_mode >= 0 and _initial_mode != mode:
		set_format(_initial_mode)
	_initial_mode = -1
	return true


func _enqueue(bytes: PackedByteArray) -> bool:
	if not ready or bytes.is_empty() or bytes.size() % BUNDLE != 0:
		return false
	for offset in range(0, bytes.size(), BUNDLE):
		if bytes.decode_u32(offset) != _played + _pending.size() or _pending.size() >= HISTORY:
			return false
		_pending.append(bytes.slice(offset, offset + BUNDLE))
	return true


func _submit(command: Command, game: Simulation) -> bool:
	var packet := Lockstep.Codec.encode(command, _sent, Lockstep.Codec.FOUR_ACTIONS)
	if packet.is_empty():
		_finish("Invalid local command")
		return false
	packet[2] = round_id & 255
	if game and _played > 0 and _played % Lockstep.CHECK_PERIOD == 0:
		packet.encode_u32(16, Lockstep._state_tag(game))
	if _web.put_packet(packet) != OK:
		_retry_later()
		return false
	_sent += 1
	return true


## While catching up, consume only the original ordered history. A seat lost
## mid-rally stays AI-controlled until the next serve on every client.
func tick(dt: float, game: Simulation, command: Command) -> int:
	if not ready or reconnecting or not _open_socket():
		return 0
	var count := 0
	while count < 24:
		if _played >= _resume_at and _sent <= _played + _lead:
			var local := command if command and not waiting_to_play else Command.new()
			if not _submit(local, game):
				break
		if _pending.is_empty():
			break
		var bundle: PackedByteArray = _pending.pop_front()
		if not _step(dt, game, bundle):
			_finish("Invalid doubles frame")
			break
		_played += 1
		count += 1
		if _played >= _resume_at:
			break
	stalled = count == 0
	return count


func _step(dt: float, game: Simulation, bundle: PackedByteArray) -> bool:
	var mask := int(bundle[4])
	active_humans &= mask
	if game.waiting and not game.serving:
		active_humans = mask
	var inputs: Array[Command] = [null, null, null, null]
	for seat in 4:
		if active_humans & (1 << seat):
			var offset := 5 + seat * Lockstep.SIZE
			var packet := bundle.slice(offset, offset + Lockstep.SIZE)
			if not Lockstep.Codec.valid(
				packet, _played, round_id & 255, Lockstep.Codec.FOUR_ACTIONS
			):
				return false
			inputs[seat] = Lockstep.Codec.decode(packet, Lockstep.Codec.FOUR_ACTIONS)
	game.step_four(dt, inputs)
	return true


func create_match() -> Simulation:
	return Simulation.new(
		seed_value, null, mode, level, 0, Simulation.Kind.DOUBLES, division, profiles
	)
