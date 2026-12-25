extends RefCounted
const Command := preload("res://src/simulation/player_command.gd")
const PROTOCOL := 1
const SIZE := 20
const MAGIC := 0x4853  # SH
const HELLO := 1
const INPUT := 2
const SCALE := 32767
const ACTIONS := [
	&"",
	&"serve",
	&"clear",
	&"drop",
	&"drive",
	&"smash",
	&"slice",
	&"hit",
	&"hold",
	&"release",
	&"charge_clear",
	&"charge_drop",
	&"charge_smash",
	&"charge_drive",
	&"charge_slice"
]
const FOUR_ACTIONS := ACTIONS + [&"mine", &"yours"]


static func record(kind: int, value: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(SIZE)
	bytes.fill(0)
	bytes.encode_u16(0, MAGIC)
	bytes[2] = PROTOCOL
	bytes[3] = kind
	bytes.encode_u32(4, value)
	return bytes


static func encode(command: Command, index: int, actions := ACTIONS) -> PackedByteArray:
	var move := command.movement
	var action := actions.find(command.action)
	if action < 0 or not move.is_finite() or not is_finite(command.aim):
		return PackedByteArray()
	var bytes := record(INPUT, index)
	move = move.limit_length()
	bytes.encode_s16(8, roundi(move.x * SCALE))
	bytes.encode_s16(10, roundi(move.y * SCALE))
	bytes.encode_s16(12, roundi(clampf(command.aim, -1, 1) * SCALE))
	bytes[14] = action
	bytes[15] = 2 if command.fine else int(command.sprint)
	# Low two bits are movement mode. Zero in the upper six bits means
	# keyboard aim, 1..63 encode short to deep with 32 exactly neutral.
	if is_finite(command.swipe_depth):
		bytes[15] |= (32 + roundi(clampf(command.swipe_depth, -1, 1) * 31)) << 2
	return bytes


static func decode(bytes: PackedByteArray, actions := ACTIONS) -> Command:
	var move := Vector2(bytes.decode_s16(8), bytes.decode_s16(10)) / SCALE
	var command := Command.new(
		move,
		float(bytes.decode_s16(12)) / SCALE,
		actions[bytes[14]],
		(bytes[15] & 3) == 1,
		(bytes[15] & 3) == 2
	)
	var depth := bytes[15] >> 2
	if depth:
		command.swipe_depth = (depth - 32) / 31.0
	return command


static func valid(
	bytes: PackedByteArray, index: int, version := PROTOCOL, actions := ACTIONS
) -> bool:
	if (
		bytes.size() != SIZE
		or bytes.decode_u16(0) != MAGIC
		or bytes[2] != version
		or bytes[3] != INPUT
	):
		return false
	if bytes.decode_u32(4) != index or bytes[14] >= actions.size() or (bytes[15] & 3) == 3:
		return false
	var x := bytes.decode_s16(8)
	var y := bytes.decode_s16(10)
	return (
		absi(x) <= SCALE
		and absi(y) <= SCALE
		and absi(bytes.decode_s16(12)) <= SCALE
		and x * x + y * y <= (SCALE + 1) * (SCALE + 1)
	)
