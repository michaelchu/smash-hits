extends RefCounted

## A stream of fixed-size records, ordered by TCP. Both peers play the
## decoded input, including the sender, so analogue rounding is identical.
const Command := preload("res://src/simulation/player_command.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const PROTOCOL := 1
const RULESET := 9
const Roster := preload("res://src/players/roster.gd")
const RATE := 120
const LEAD := 6
const CHECK_PERIOD := 240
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
	&"jump",
	&"hit",
	&"hold",
	&"release",
	&"charge_clear",
	&"charge_drop",
	&"charge_smash",
	&"charge_drive",
	&"charge_slice"
]
# A peer can run one input lead ahead, plus its own queued lead.
const CAPACITY := 2 * (LEAD + 1)

var frame := 0
var near: Command
var far: Command
var desync_frame := -1
var wants_input: bool:
	get:
		return desync_frame < 0 and _local.size() == LEAD

var _side: int
var _local: Array[PackedByteArray] = []
var _remote: Array[PackedByteArray] = []


func _init(side: int) -> void:
	_side = side
	for i in LEAD:
		var neutral := _record(INPUT, i)
		_local.append(neutral)
		_remote.append(neutral)


static func _record(kind: int, value: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(SIZE)
	bytes.fill(0)
	bytes.encode_u16(0, MAGIC)
	bytes[2] = PROTOCOL
	bytes[3] = kind
	bytes.encode_u32(4, value)
	return bytes


static func hello(seed_value: int, mode: int, near_id := 0, far_id := 0) -> PackedByteArray:
	if not Roster.valid(near_id) or not Roster.valid(far_id):
		return PackedByteArray()
	if seed_value < 0 or seed_value > 0x7fffffff or mode < 0 or mode >= Board.Format.size():
		return PackedByteArray()
	var bytes := _record(HELLO, seed_value)
	bytes.encode_u32(8, RULESET)
	bytes[12] = mode
	bytes[13] = LEAD
	bytes.encode_u16(14, RATE)
	bytes.encode_u16(16, CHECK_PERIOD)
	bytes[18] = near_id
	bytes[19] = far_id
	return bytes


static func valid_hello(bytes: PackedByteArray) -> bool:
	return (
		bytes.size() == SIZE
		and bytes == hello(bytes.decode_u32(4), bytes[12], bytes[18], bytes[19])
	)


func submit(command: Command, game: Simulation = null) -> PackedByteArray:
	if not wants_input or command == null or frame + LEAD > 0xffffffff:
		return PackedByteArray()
	var move := command.movement
	var action := ACTIONS.find(command.action)
	if action < 0 or not move.is_finite() or not is_finite(command.aim):
		return PackedByteArray()
	var bytes := _record(INPUT, frame + LEAD)
	move = move.limit_length()
	bytes.encode_s16(8, roundi(move.x * SCALE))
	bytes.encode_s16(10, roundi(move.y * SCALE))
	bytes.encode_s16(12, roundi(clampf(command.aim, -1, 1) * SCALE))
	bytes[14] = action
	bytes[15] = int(command.sprint)
	if game != null and frame > 0 and frame % CHECK_PERIOD == 0:
		bytes.encode_u32(16, _state_tag(game))
	_local.append(bytes.duplicate())
	return bytes


func receive(bytes: PackedByteArray) -> bool:
	if bytes.size() != SIZE or _remote.size() >= CAPACITY or desync_frame >= 0:
		return false
	if bytes.decode_u16(0) != MAGIC or bytes[2] != PROTOCOL or bytes[3] != INPUT:
		return false
	var index := bytes.decode_u32(4)
	if index != frame + _remote.size() or bytes[14] >= ACTIONS.size() or bytes[15] > 1:
		return false
	var x := bytes.decode_s16(8)
	var y := bytes.decode_s16(10)
	if (
		absi(x) > SCALE
		or absi(y) > SCALE
		or absi(bytes.decode_s16(12)) > SCALE
		or x * x + y * y > (SCALE + 1) * (SCALE + 1)
	):
		return false
	if bytes.decode_u32(16) != 0 and (index <= LEAD or (index - LEAD) % CHECK_PERIOD != 0):
		return false
	_remote.append(bytes.duplicate())
	return true


func consume() -> bool:
	if wants_input or _remote.is_empty() or desync_frame >= 0:
		return false
	var local: PackedByteArray = _local.pop_front()
	var remote: PackedByteArray = _remote.pop_front()
	if local.decode_u32(16) != remote.decode_u32(16):
		desync_frame = frame - LEAD
		return false
	near = _decode(local if _side == 0 else remote)
	far = _decode(remote if _side == 0 else local)
	frame += 1
	return true


## Only close a proven gap in the received stream. Continue held input
## for this fresh command frame and never replay the preceding button edge.
func catch_up_input() -> Command:
	if not wants_input or _remote.size() <= LEAD + 2:
		return null
	var held := _decode(_local.back())
	held.action = &"hold" if held.action == &"hold" or Command.CHARGES.has(held.action) else &""
	return held


static func _decode(bytes: PackedByteArray) -> Command:
	var move := Vector2(bytes.decode_s16(8), bytes.decode_s16(10)) / SCALE
	return Command.new(
		move, float(bytes.decode_s16(12)) / SCALE, ACTIONS[bytes[14]], bytes[15] == 1
	)


static func _state_tag(game: Simulation) -> int:
	var board := game.board
	var state := [
		game.kind,
		game.bird,
		game.velocity,
		game.receiver,
		game.waiting,
		game.serving,
		game.pause,
		game.hitter,
		game.strokes,
		game.outcome,
		board.format,
		board.server,
		board.score,
		board.games,
		board.history,
		board.winner,
		board.ends_swapped,
		board.game_over
	]
	for feet in [game.human_feet, game.cpu_feet]:
		state.append_array(
			[
				feet.position,
				feet.velocity,
				feet.energy,
				feet.stats.id,
				feet.endurance,
				feet.exertion,
				feet.jump_height,
				feet.recovery,
				feet.stroke,
				feet.stroke_age,
				feet.swing,
				feet.swing_aim,
				feet.swing_depth,
				feet.charging,
				feet.charge_shot,
				feet.charge_time,
				feet.charge_armed,
				feet.approach,
				feet.lunge
			]
		)
	# Zero denotes a frame without a comparison.
	return maxi(1, hash(state) & 0xffffffff)
