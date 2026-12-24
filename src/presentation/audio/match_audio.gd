extends Node

## Keep the action audible over footsteps and applause. Each cue reuses
## one of nine players in this node, independent of other scenes' audio.
enum Lane { HIT_A, HIT_B, CONTACT, NEAR_SHOE, FAR_SHOE, ALLY_SHOE, RIVAL_SHOE, CROWD, UI }

const SoundBank := preload("res://src/presentation/audio/sound_bank.gd")

const ImpactMix := preload("res://src/presentation/audio/impact_mix.gd")
const MIX: ImpactMix = preload("res://data/impact_mix.tres")

const COURT := SoundBank.MIX
const SHOES: Array[Lane] = [Lane.NEAR_SHOE, Lane.FAR_SHOE, Lane.ALLY_SHOE, Lane.RIVAL_SHOE]
var _levels := Vector3.ONE
var _base_gain: Array[float] = []
var _bank: SoundBank
var _players: Array[AudioStreamPlayer] = []
var _random := RandomNumberGenerator.new()
var _enabled := true
var _takes: Dictionary[StringName,int] = {}
var _next_hit := Lane.HIT_A


func _ready() -> void:
	for lane: String in Lane.keys():
		var player := AudioStreamPlayer.new()
		player.volume_linear = 0.0
		player.name = lane
		add_child(player)
		_players.append(player)
		_base_gain.append(0.0)
	stop_all()
	set_enabled(_enabled)


func set_levels(effects: float, crowd: float, menu: float) -> void:
	_levels = Vector3(effects, crowd, menu).clampf(0.0, 1.0)
	for i in _players.size():
		_apply_gain(i as Lane)


func _apply_gain(lane: Lane) -> void:
	var level := _levels.x
	if lane == Lane.CROWD:
		level = _levels.y
	elif lane == Lane.UI:
		level = _levels.z
	_players[lane].volume_linear = _base_gain[lane] * level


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
	var key: StringName = MIX.cues.get(kind, &"clear")
	var power := MIX.power(speed_mps)
	_play(_next_hit, key, MIX.gain(kind, power), MIX.pitch(power), point)
	_next_hit = Lane.HIT_B if _next_hit == Lane.HIT_A else Lane.HIT_A


func floor_hit(point: Vector3) -> void:
	_play(Lane.CONTACT, &"floor", COURT.floor_gain, COURT.floor_pitch, point)


func net(point: Vector3) -> void:
	_play(Lane.CONTACT, &"cord", COURT.net_gain, COURT.net_pitch, point)


func point_won(human: bool, game_over: bool, match_over: bool, strokes: int) -> void:
	var key := (
		&"ovation" if game_over or match_over or strokes >= COURT.cheer_strokes else &"applause"
	)
	var gain := lerpf(
		COURT.applause_gain.x,
		COURT.applause_gain.y,
		smoothstep(COURT.applause_strokes.x, COURT.applause_strokes.y, strokes)
	)
	if game_over:
		gain = COURT.game_gain
	if match_over:
		gain = COURT.match_gain
	_play(Lane.CROWD, key, gain, COURT.crowd_pitch.y if human else COURT.crowd_pitch.x)


func _shoe_cue(speed: float, net_lunge: bool) -> StringName:
	if not net_lunge:
		return &"shoe"
	if speed >= COURT.squeak_mps.y:
		return &"skid"
	return &"turn" if speed >= COURT.squeak_mps.x else &"quick"


func step_at(point: Vector3, speed: float, seat: int, net_lunge := false) -> void:
	if not _enabled:
		return
	var lane := SHOES[seat]
	var sprint := speed >= COURT.sprint_mps
	var gain := COURT.sprint_gain if sprint else COURT.step_gain
	if net_lunge:
		gain = COURT.net_lunge_gain.y if sprint else COURT.net_lunge_gain.x
	_play(
		lane,
		_shoe_cue(speed, net_lunge),
		gain,
		_random.randf_range(COURT.step_pitch.x, COURT.step_pitch.y),
		point
	)


func ui(accepted: bool) -> void:
	_play(Lane.UI, &"select" if accepted else &"back", COURT.ui_gain, COURT.ui_pitch)


func _play(lane: Lane, key: StringName, gain: float, pitch: float, point := Vector3.ZERO) -> void:
	if not _enabled or _bank == null or not is_inside_tree():
		return
	var player := _players[lane]
	var pan := int(signf(point.x)) if absf(point.x) > COURT.pan_threshold else 0
	var distance_gain := lerpf(1.0, COURT.far_gain, smoothstep(0, COURT.far_distance, -point.z))
	var take: int = _takes.get(key, 0)
	player.stream = _bank.stream(key, pan, take)
	_takes[key] = take + 1
	_base_gain[lane] = (
		gain * distance_gain * _random.randf_range(COURT.gain_variation.x, COURT.gain_variation.y)
	)
	_apply_gain(lane)
	player.pitch_scale = (
		pitch * _random.randf_range(COURT.pitch_variation.x, COURT.pitch_variation.y)
	)
	player.play()
