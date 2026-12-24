extends "res://src/presentation/audio/match_audio.gd"

const GAIT := preload("res://data/gait.tres")
const Frame := preload("res://src/presentation/match_frame.gd")
const Rules := preload("res://src/simulation/rules.gd")

var _strokes := 0
var _live := false
var _tape := false
var _landed := false
var _strides := Vector4.ZERO
var _lunge_speed := -Vector4.ONE


func reset() -> void:
	stop_all()
	_strokes = 0
	_live = false
	_tape = false
	_landed = false
	_strides = Vector4.ZERO
	_lunge_speed = -Vector4.ONE


func sync(frame: Frame, dt: float) -> void:
	# Practice can go straight from a missed feed to the next lift. Both
	# frames show one stroke, with no zero-stroke setup frame between them.
	if frame.strokes > 0 and (frame.strokes != _strokes or (frame.live and not _live)):
		var pose := frame.hitter_pose()
		impact(pose.stroke, frame.speed / 3.6, pose.contact)
	if frame.clipped and not _tape:
		net(frame.bird)
	var landed := frame.skirt != Vector3.ZERO
	if landed and not _landed:
		floor_hit(frame.point_contact if frame.point_contact.y == 0.0 else frame.bird)
	_landed = landed
	if _live and not frame.live and frame.outcome != Rules.Outcome.LIVE:
		if frame.outcome == Rules.Outcome.NET:
			net(frame.bird)
		point_won(frame.server == 0, frame.game_over, frame.winner != -1, frame.strokes)
	if frame.live:
		_stride(0, frame.near_pose, frame.human, dt, frame.short_service)
		_stride(1, frame.far_pose, frame.cpu, dt, frame.short_service)
		if frame.doubles:
			_stride(2, frame.ally_pose, frame.ally, dt, frame.short_service)
			_stride(3, frame.rival_pose, frame.rival, dt, frame.short_service)
	else:
		_strides = Vector4.ZERO
		_lunge_speed = -Vector4.ONE
	_live = frame.live
	_strokes = frame.strokes
	_tape = frame.clipped


func _stride(seat: int, pose: Frame.Pose, point: Vector3, dt: float, net_limit: float) -> void:
	var speed := pose.velocity.length()
	# A lunge ends at contact or full extension. Use approach speed before braking.
	var approach := _lunge_speed[seat]
	_lunge_speed[seat] = -1.0
	if pose.jump_height > 0.0:
		return
	if pose.lunging:
		_lunge_speed[seat] = maxf(approach, speed)
		_strides[seat] = 0.0
		return
	if approach >= 0.0:
		step_at(point, approach, seat, absf(point.z) <= net_limit)
		return
	_strides[seat] += speed * dt
	if _strides[seat] >= GAIT.step_m:
		step_at(point, speed, seat)
		_strides[seat] = fmod(_strides[seat], GAIT.step_m)
