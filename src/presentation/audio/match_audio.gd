extends Node

## Keep the action audible over footsteps and applause. Each cue reuses
## one of seven players in this node, independent of other scenes' audio.
enum Lane { HIT_A, HIT_B, CONTACT, NEAR_SHOE, FAR_SHOE, CROWD, UI }

const SoundBank := preload("res://src/presentation/audio/sound_bank.gd")

var _bank: SoundBank
var _players: Array[AudioStreamPlayer] = []
var _random := RandomNumberGenerator.new()
var _enabled := true
var _takes: Dictionary[StringName,int] = {}
var _next_hit := Lane.HIT_A


func _ready() -> void:
	for lane: String in Lane.keys():
		var player := AudioStreamPlayer.new()
		player.name = lane
		add_child(player)
		_players.append(player)
	stop_all()
	set_enabled(_enabled)


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		stop_all()
	elif _bank == null and is_inside_tree():
		_bank = SoundBank.new()


func stop_all() -> void:
	for player in _players:
		player.stop()
	_takes.clear()
	_random.seed = 30157
	_next_hit = Lane.HIT_A


func impact(kind: StringName, speed_mps: float, point: Vector3) -> void:
	if not _enabled:
		return
	var key: StringName
	match kind:
		&"kill", &"jump_smash", &"smash", &"half_smash":
			key = &"smash"
		&"drive":
			key = &"drive"
		&"slice":
			key = &"slice"
		&"net", &"block", &"drop", &"fast_drop":
			key = &"touch"
		&"serve":
			key = &"serve"
		_:
			key = &"clear"
	var power := clampf(speed_mps / 82.0, 0.0, 1.0)
	var gain := lerpf(0.075, 0.32, sqrt(power))
	if kind in [&"net", &"block"]:
		gain *= 0.64
	_play(_next_hit, key, gain, 0.94 + power * 0.10, point)
	_next_hit = Lane.HIT_B if _next_hit == Lane.HIT_A else Lane.HIT_A


func floor_hit(point: Vector3) -> void:
	_play(Lane.CONTACT, &"floor", 0.050, 1.0, point)


func net(point: Vector3) -> void:
	_play(Lane.CONTACT, &"cord", 0.083, 0.97, point)


func point_won(human: bool, game_over: bool, match_over: bool, strokes: int) -> void:
	var key := &"ovation" if game_over or match_over else &"applause"
	var gain := 0.033 + 0.043 * smoothstep(2.0, 12.0, strokes)
	if game_over:
		gain = 0.082
	if match_over:
		gain = 0.113
	_play(Lane.CROWD, key, gain, 1.02 if human else 0.97)


func step_at(point: Vector3, sprint: bool) -> void:
	if not _enabled:
		return
	var lane := Lane.NEAR_SHOE if point.z >= 0.0 else Lane.FAR_SHOE
	var skid := sprint and _random.randf() < 0.42
	_play(
		lane,
		&"skid" if skid else &"shoe",
		0.025 if sprint else 0.016,
		_random.randf_range(0.95, 1.05),
		point
	)


func ui(accepted: bool) -> void:
	_play(Lane.UI, &"select" if accepted else &"back", 0.069, 1.0)


func _play(lane: Lane, key: StringName, gain: float, pitch: float, point := Vector3.ZERO) -> void:
	if not _enabled or _bank == null or not is_inside_tree():
		return
	var player := _players[lane]
	var pan := int(signf(point.x)) if absf(point.x) > 0.68 else 0
	var distance_gain := lerpf(1.0, 0.72, smoothstep(0, 6.7, -point.z))
	var take: int = _takes.get(key, 0)
	player.stream = _bank.stream(key, pan, take)
	_takes[key] = take + 1
	player.volume_linear = gain * distance_gain * _random.randf_range(0.94, 1.0)
	player.pitch_scale = pitch * _random.randf_range(0.973, 1.027)
	player.play()
