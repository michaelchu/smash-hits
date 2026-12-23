extends "res://src/presentation/audio/match_audio.gd"

const Frame := preload("res://src/presentation/match_frame.gd")
const Rules := preload("res://src/simulation/rules.gd")

var _strokes := 0
var _live := false
var _tape := false
var _landed := false
var _strides := Vector2.ZERO


func reset() -> void:
	stop_all()
	_strokes = 0
	_live = false
	_tape = false
	_landed = false
	_strides = Vector2.ZERO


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
		for i in 2:
			var pose := frame.near_pose if i == 0 else frame.far_pose
			var speed := pose.velocity.length()
			if pose.jump_height == 0.0:
				_strides[i] += speed * dt
			if _strides[i] >= 1.05:
				step_at(frame.human if i == 0 else frame.cpu, speed > 4.5)
				_strides[i] -= 1.05
	else:
		_strides = Vector2.ZERO
	_live = frame.live
	_strokes = frame.strokes
	_tape = frame.clipped
