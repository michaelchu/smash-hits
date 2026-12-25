extends RefCounted

## Socket-free protocol checks. See tools/network_report.gd for loopback.
const Four := preload("res://src/network/four_session.gd")
const Lockstep := preload("res://src/network/lockstep.gd")
const Session := preload("res://src/network/session.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")


class SocketProbe:
	extends Four
	var result := OK

	func _connect_socket(_address: String, _capacity: int, _inbound := 0) -> Error:
		return result


class RoomProbe:
	extends Session
	var notices := PackedStringArray()
	var records: Array[PackedByteArray] = []

	func _text(message: String) -> bool:
		notices.append(message)
		return true

	func _send(bytes: PackedByteArray) -> bool:
		records.append(bytes)
		return true


func run(check: Callable, _root: Window) -> bool:
	_sync_checks(check)
	var offline := Session.new()
	check.call(
		not offline.ready and not offline.wants_input and not offline.advance(Command.new()),
		"Constructing a session starts no match"
	)
	for address: String in ["127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.1.2", "192.168.0.2"]:
		check.call(Session.valid_address(address), "Local numeric IPv4 allowed")
	for address: String in [
		"",
		"*",
		"0.0.0.0",
		"localhost",
		"127.1",
		"10.0.0.256",
		"10.0.0.-1",
		"172.15.0.1",
		"172.32.0.1",
		"192.169.2.1",
		"010.0.0.1",
		"192.168.2.1 ",
		"::1"
	]:
		check.call(
			not Session.valid_address(address), "Reject wildcard, public or ambiguous addresses"
		)
	_records(check)
	_rooms(check)
	_doubles(check)
	check.call(_delayed(), "A stall preserves each queued press and both court sides exactly once")
	for action: StringName in [&"smash", &"serve", &"charge_smash", &"hold", &"release"]:
		check.call(_catch_up(action), "Catch-up preserves holds and consumes edges for %s" % action)
	check.call(_comparison(), "Divergent simulation state stops both streams at a shared frame")
	return true


func _rooms(check: Callable) -> void:
	check.call(Session.valid_code("Z2AG9W"), "Allow six-character room codes")
	for code: String in ["123456", "OABCDE", "AB", "AAAAAAA", "ABC 34", "abc234"]:
		check.call(not Session.valid_code(code), "Reject malformed or ambiguous room codes")
	var hello := Lockstep.hello(42, Board.Format.QUICK, 0, 3, true)
	check.call(
		Lockstep.valid_hello(hello, true) and not Lockstep.valid_hello(hello),
		"Both players must agree on the larger online lead"
	)
	var peer := RoomProbe.new()
	peer.online = true
	peer.seed_value = 42
	peer.mode = Board.Format.QUICK
	peer.request_rematch()
	check.call(peer.notices.is_empty(), "No vote before handshake")
	check.call(
		(
			peer._control("ROOM ABC234")
			and peer._control("START")
			and peer._receive(hello)
			and peer.ready
			and peer.room_code == "ABC234"
			and is_equal_approx(peer.input_delay, 0.1)
		),
		"Host enters the room and accepts guest profile with the right delay"
	)
	var other := Lockstep.new(1, true)
	for index in Lockstep.ONLINE_LEAD:
		check.call(peer.advance(Command.new()), "Cover one lead of in-flight records")
	check.call(not peer.advance(Command.new()) and peer.stalled, "Stop at a missing record")
	check.call(
		peer._control("OFFER") and peer.offered and peer.round_id == 0, "A vote only invites"
	)
	peer.request_rematch()
	peer.request_rematch()
	check.call(
		peer.notices == PackedStringArray(["REMATCH"]) and peer.voted,
		"Duplicate rematch taps send only one vote"
	)
	check.call(
		(
			peer._control("AGAIN")
			and peer.round_id == 1
			and peer.frame == 0
			and peer.ready
			and not peer.stalled
			and not peer.voted
			and not peer.offered
		),
		"Both votes start a fresh input queue"
	)
	var first := other.submit(Command.new())
	check.call(
		(
			peer._receive(first)
			and peer._receive(Lockstep.hello(43, Board.Format.QUICK, 0, 3, true))
			and peer._receive(first)
		),
		"Discard old-round traffic up to the new hello"
	)
	var finished := peer.create_match()
	for point in 11:
		finished.board.award(0)
	for tick in Lockstep.ONLINE_LEAD + 1:
		var command := Command.new(Vector2.ZERO, 0, &"serve")
		check.call(
			peer.tick(1.0 / 120, finished, command) == 1 and finished.board.winner == 0,
			"A delayed serve cannot restart online singles"
		)
	check.call(not peer._control("AGAIN") and peer.ended, "Reject a rematch without consent")


func _records(check: Callable) -> void:
	var step := Command.new(Vector2.UP, 1, &"hold", false, true)
	var wire := Lockstep.Codec.encode(step, 0)
	var decoded := Lockstep.Codec.decode(wire)
	check.call(
		(
			Lockstep.Codec.valid(wire, 0)
			and decoded.fine
			and not decoded.sprint
			and decoded.aim == 1
			and decoded.depth_aim(0) == 1
		),
		"Fine positioning keeps both aim axes online"
	)
	step.movement = Vector2(0.3, -0.5)
	for gesture: Command.Gesture in Command.Gesture.values():
		step.gesture = gesture
		wire = Lockstep.Codec.encode(step, 0)
		decoded = Lockstep.Codec.decode(wire)
		check.call(
			(
				Lockstep.Codec.valid(wire, 0)
				and decoded.fine
				and decoded.gesture == gesture
				and decoded.movement.distance_to(step.movement) < 0.001
			),
			"Gesture %d travels with the movement stick" % gesture
		)
	wire[15] = Command.Gesture.size() << 2
	check.call(not Lockstep.Codec.valid(wire, 0), "Reject an unknown touch gesture")
	wire[15] = 3
	check.call(not Lockstep.Codec.valid(wire, 0), "Reject conflicting movement modes")
	for mode in Board.Format.size():
		var hello := Lockstep.hello(42, mode)
		check.call(
			hello.size() == Lockstep.SIZE and Lockstep.valid_hello(hello),
			"Each scoring format has a fixed handshake"
		)
	# Pre-dive builds also used 31, but calculate different state tags.
	for online in [false, true]:
		var previous := Lockstep.hello(27, Board.Format.QUICK, 0, 0, online)
		previous.encode_u32(8, 32)
		check.call(not Lockstep.valid_hello(previous, online), "Reject ruleset 32 before playing")
	var hello := Lockstep.hello(27, Board.Format.QUICK)
	for offset: int in [0, 2, 3, 7, 8, 12, 13, 14, 16]:
		var changed := hello.duplicate()
		changed[offset] = 255
		check.call(not Lockstep.valid_hello(changed), "Reject incompatible match field %d" % offset)
	for action: StringName in [&"smash", &"hit", &"hold", &"release"]:
		var packet := Lockstep.new(0).submit(Command.new(Vector2.ZERO, 0, action))
		check.call(Lockstep.new(1).receive(packet), "Accept live %s command" % action)
	var source := Lockstep.new(0)
	for action: StringName in [&"jump", &"restart", &"level", &"format", &"style"]:
		check.call(
			source.submit(Command.new(Vector2.ZERO, 0, action)).is_empty(),
			"Only in-match actions can be sent"
		)
	var input := Command.new(Vector2(0.2, 0.8), 0.7, &"slice", true)
	input.aim = NAN
	check.call(source.submit(input).is_empty(), "Reject nonfinite inputs")
	input.aim = 0.7
	var valid := source.submit(input)
	var receiver := Lockstep.new(1)
	check.call(
		(
			not receiver.receive(valid.slice(0, -1))
			and not receiver.receive(valid + valid)
			and not receiver.receive(hello)
		),
		"Input records have a fixed size and type"
	)
	for offset: int in [0, 2, 4, 14, 15, 16]:
		var invalid := valid.duplicate()
		invalid[offset] = 255
		check.call(not receiver.receive(invalid), "Reject invalid command field %d" % offset)
	for offset: int in [8, 10, 12]:
		var invalid := valid.duplicate()
		invalid.encode_s16(offset, -32768)
		check.call(not receiver.receive(invalid), "Reject invalid axis %d" % offset)
	var diagonal := valid.duplicate()
	diagonal.encode_s16(8, 32767)
	check.call(not receiver.receive(diagonal), "Reject overlong movement")
	check.call(receiver.receive(valid) and not receiver.receive(valid), "Reject duplicates")
	for index in range(Lockstep.LEAD + 1, Lockstep.CAPACITY):
		valid.encode_u32(4, index)
		check.call(receiver.receive(valid), "Allow bounded input lead")
	valid.encode_u32(4, Lockstep.CAPACITY)
	check.call(not receiver.receive(valid), "Reject excess lookahead")


func _delayed() -> bool:
	var host := Lockstep.new(0)
	var guest := Lockstep.new(1)
	var delayed: Array[PackedByteArray] = []
	var near := Command.new(Vector2(0.2, 0.7), 0.65, &"serve", true)
	var far := Command.new(Vector2(-0.5, 0.1), -0.2, &"drop")
	for i in Lockstep.LEAD + 1:
		if not guest.receive(host.submit(near)):
			return false
		delayed.append(guest.submit(far))
		near.action = &""
		far.action = &""
		if not guest.consume():
			return false
		if (
			i < Lockstep.LEAD
			and (not host.consume() or host.near.action != &"" or guest.far.sprint)
		):
			return false
	return _resume_delayed(host, guest, delayed, near, far)


func _resume_delayed(
	host: Lockstep, guest: Lockstep, delayed: Array[PackedByteArray], near: Command, far: Command
) -> bool:
	var pending := Command.new(Vector2.LEFT, -1, &"drive")
	for i in 20:
		if host.consume() or host.wants_input or not host.submit(pending).is_empty():
			return false
	for bytes in delayed:
		if not host.receive(bytes):
			return false
	if not host.consume() or host.frame != guest.frame:
		return false
	if host.near.action != &"serve" or host.far.action != &"drop" or not host.near.sprint:
		return false
	if (
		host.near.movement != guest.near.movement
		or host.far.aim != guest.far.aim
		or host.near.movement.distance_to(near.movement) > 0.00005
		or absf(host.far.aim - far.aim) > 0.00005
	):
		return false
	return _check_pending(host, guest, pending, near, far)


func _check_pending(
	host: Lockstep, guest: Lockstep, pending: Command, near: Command, far: Command
) -> bool:
	for i in Lockstep.LEAD + 2:
		var next := pending if i == 0 else near
		if not host.receive(guest.submit(far)) or not guest.receive(host.submit(next)):
			return false
		if not host.consume() or not guest.consume():
			return false
		var expected := &"drive" if i == Lockstep.LEAD else &""
		if host.near.action != expected or guest.near.action != expected or guest.far.action != &"":
			return false
	return true


func _comparison() -> bool:
	var a := Lockstep.new(0)
	var b := Lockstep.new(1)
	var one := Simulation.new(11)
	var two := Simulation.new(11)
	var neutral := Command.new()
	var changed := Lockstep.CHECK_PERIOD * 2
	for index in changed + Lockstep.LEAD + 1:
		if index == changed:
			two.bird.x += 0.5
		if not b.receive(a.submit(neutral, one)) or not a.receive(b.submit(neutral, two)):
			return false
		var running := a.consume()
		if b.consume() != running:
			return false
		if not running:
			return (
				a.frame == changed + Lockstep.LEAD
				and a.desync_frame == changed
				and b.desync_frame == changed
				and not a.wants_input
				and not b.consume()
			)
	return false


func _catch_up(action: StringName) -> bool:
	var fast := Lockstep.new(0)
	var slow := Lockstep.new(1)
	for index in Lockstep.LEAD:
		if not slow.receive(fast.submit(Command.new())) or not fast.consume():
			return false
	var shot := Command.new(Vector2.RIGHT, -1, action, true)
	if not fast.receive(slow.submit(shot)) or not slow.consume():
		return false
	var extra := slow.catch_up_input()
	return (
		fast.catch_up_input() == null
		and extra != null
		and extra.movement == shot.movement
		and extra.sprint
		and extra.aim == shot.aim
		and extra.action == (&"hold" if action == &"hold" or Command.CHARGES.has(action) else &"")
		and shot.action == action
	)


func _doubles(check: Callable) -> void:
	var socket := SocketProbe.new()
	check.call(
		socket.open_room("", "", 0, 0) == OK and not socket.ended,
		"A successful doubles connection starts the lobby"
	)
	socket.result = ERR_CANT_CONNECT
	check.call(
		socket.open_room("", "", 0, 0) != OK and socket.ended,
		"Doubles connection error ends the session"
	)
	var room := Four.new()
	room.ready = true
	room.round_id = 1
	room.active_humans = 15
	room._web = WebSocketPeer.new()
	check.call(
		not room.wants_input and room.tick(1.0 / 120, null, null) == 0 and not room.ended,
		"A non-open socket waits for poll without sending or consuming a command"
	)
	var bytes := PackedByteArray()
	bytes.resize(Four.BUNDLE)
	bytes[4] = 15
	var wire: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://tests/doubles_wire.json")
	)
	check.call(
		(
			int(wire.ruleset) == Lockstep.RULESET
			and PackedStringArray(wire.actions) == PackedStringArray(Lockstep.Codec.FOUR_ACTIONS)
		),
		"Doubles wire contract"
	)
	var boundary := Lockstep.Codec.encode(
		Command.new(Vector2.ZERO, 0, &"yours"), 0, Lockstep.Codec.FOUR_ACTIONS
	)
	check.call(boundary.hex_encode() == wire.last_packet, "Doubles record layout")
	for id in [16, 17, 18]:
		boundary[14] = id
		check.call(
			Lockstep.Codec.valid(boundary, 0, 1, Lockstep.Codec.FOUR_ACTIONS) == (id == 16),
			"Doubles action boundary %d" % id
		)
	for i in 4:
		var command := Command.new(Vector2.ZERO, 0, &"mine" if i % 2 else &"yours")
		var packet := Lockstep.Codec.encode(command, 0, Lockstep.Codec.FOUR_ACTIONS)
		check.call(
			(
				Lockstep.Codec.decode(packet, Lockstep.Codec.FOUR_ACTIONS).action == command.action
				and Lockstep.Codec.encode(command, 0).is_empty()
			),
			"Partner calls only use the doubles protocol"
		)
		for j in Lockstep.SIZE:
			bytes[5 + i * Lockstep.SIZE + j] = packet[j]
	check.call(
		room._enqueue(bytes) and not room._enqueue(bytes), "Reject duplicate doubles bundles"
	)
	check.call(not room._enqueue(bytes.slice(0, 80)), "Reject truncated doubles frames")
	var game := Simulation.new(27, null, Board.Format.QUICK, 1, 0, Simulation.Kind.DOUBLES)
	game.waiting = false
	bytes[4] = 14
	check.call(
		room._step(1.0 / 120, game, bytes) and room.waiting_to_play, "AI takes a disconnected seat"
	)
	bytes[4] = 15
	game.waiting = false
	check.call(room._step(1.0 / 120, game, bytes) and room.waiting_to_play, "No takeover mid-rally")
	game.reset_point()
	check.call(
		room._step(1.0 / 120, game, bytes) and not room.waiting_to_play,
		"Seat returns at next point"
	)


func _sync_checks(check: Callable) -> void:
	var game := Simulation.new(11, null, Board.Format.CLASSIC, 1, 0, Simulation.Kind.DOUBLES)
	var baseline := Lockstep._state_tag(game)
	var board := game.board as Simulation.Doubles
	board.set_openers(0, 3)
	check.call(Lockstep._state_tag(game) != baseline, "Receiver rotation changes sync tag")
	board.set_openers(0, 1)
	game._windup.cpu_ready(Simulation.MAX_INTERVAL)
	check.call(Lockstep._state_tag(game) != baseline, "CPU serve delay changes sync tag")
	game._windup.reset()
	check.call(Lockstep._state_tag(game) == baseline, "Restored state has same tag")
	game.lineup.controllers[2]._rng.randf()
	check.call(
		Lockstep._state_tag(game) != baseline, "Partner RNG divergence detected before next shot"
	)
