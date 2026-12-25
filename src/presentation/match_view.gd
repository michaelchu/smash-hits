extends Node3D

const Display := preload("res://src/ui/display.gd")
const Config := preload("res://src/simulation/config.gd")
const Shuttle := preload("res://src/presentation/shuttle.gd")
const Art := preload("res://src/presentation/primitives.gd")
const Court := preload("res://src/presentation/court.gd")
const MatchCamera := preload("res://src/presentation/match_camera.gd")
const Actors := preload("res://src/presentation/actors.gd")
const ReturnGuide := preload("res://src/presentation/return_guide.gd")
const TrainingTarget := preload("res://src/presentation/training_target.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const SinglesOverlay := preload("res://src/ui/singles_overlay.gd")
const DoublesOverlay := preload("res://src/ui/doubles_overlay.gd")
const MatchHud := preload("res://src/ui/match_hud.gd")
const Rules := preload("res://src/simulation/rules.gd")

var singles_overlay: SinglesOverlay
var overlay: DoublesOverlay
var target := TrainingTarget.new()
var guide := ReturnGuide.new()
var light := DirectionalLight3D.new()
var camera := MatchCamera.new()
var _court := Court.new()
var _actors := Actors.new()
var _hud := MatchHud.new()
var _pending_impact: Frame
var _restore_after_draw: Frame


func setup(config: Config) -> void:
	RenderingServer.set_default_clear_color(Art.INK)
	camera.flight = MatchCamera.Flight.new(config)
	add_child(camera)
	add_child(light)
	light.rotation_degrees = Vector3(-62, -25, 0)
	light.shadow_enabled = true
	light.light_energy = 1.35
	light.shadow_opacity = 0.48
	light.directional_shadow_max_distance = 29.0
	light.shadow_blur = 1.4
	_court.fill_changed.connect(func(energy: float) -> void: light.light_energy = energy)
	add_child(_court)
	_court.setup(config)
	add_child(_actors)
	add_child(target)
	add_child(guide)
	guide.setup(config)
	add_child(_hud)


func use_phone_layout(phone: bool) -> void:
	_hud.phone = phone
	_hud.touch = Display.is_touch()
	_hud.queue_redraw()


func toggle_tactics(doubles: bool) -> void:
	if not doubles:
		if singles_overlay:
			singles_overlay.hide()
			singles_overlay.queue_free()
			singles_overlay = null
		else:
			singles_overlay = SinglesOverlay.new()
			singles_overlay.hide()
			_hud.add_child(singles_overlay)
		return
	if overlay:
		overlay.hide()
		overlay.queue_free()
		overlay = null
	else:
		overlay = DoublesOverlay.new()
		overlay.hide()
		_hud.add_child(overlay)


# Several 120 Hz updates can share a draw. Show the exact impact once
# even if a later update already captured the follow-through.
func _process(_delta: float) -> void:
	_restore_actors()
	if (
		_pending_impact
		and _hud.frame != _pending_impact
		and _hud.frame.strokes == _pending_impact.strokes
		and _hud.frame.hitter == _pending_impact.hitter
		and _hud.frame.hitter_pose().stroke_age < 1.0 / 30.0
	):
		_restore_after_draw = _hud.frame
		_actors.display(_pending_impact)
	_pending_impact = null


func _restore_actors() -> void:
	if _restore_after_draw:
		_actors.display(_restore_after_draw)
		_restore_after_draw = null


func sync(frame: Frame, delta: float, restore := false) -> void:
	_restore_actors()
	if (
		not frame.live
		or (restore and (_hud.frozen or _hud.replay_progress < 0.0))
		or (not restore and delta == 0.0)
	):
		_pending_impact = null
	elif frame.impact:
		_pending_impact = frame
	_actors.partners(frame.doubles, frame.human_blue)
	if restore:
		_actors.display(frame)
	else:
		var bird := frame.display_bird()
		_actors.sync(
			frame.human,
			frame.cpu,
			bird,
			frame.velocity,
			delta,
			frame.near_pose,
			frame.far_pose,
			frame.skirt
		)
		if frame.held_axis != Vector3.ZERO:
			_actors._shuttle.quaternion = Quaternion(Vector3.UP, frame.held_axis.normalized())
		frame.attitude = _actors._shuttle.quaternion
		if frame.doubles:
			_actors._ally.sync(frame.ally, bird, frame.velocity, delta, frame.ally_pose)
			_actors._rival.sync(frame.rival, bird, frame.velocity, delta, frame.rival_pose)
	camera.follow(frame, delta, restore)
	target.visible = frame.drill >= 0 and frame.radius > 0 and frame.summary.is_empty()
	if target.visible:
		target.position = frame.target + Vector3.UP * 0.017
		target.scale = Vector3.ONE * frame.radius
	_court.service_guide(
		(frame.ready or frame.aiming_serve) and frame.drill < 0,
		frame.receiver_position(),
		frame.doubles
	)
	if frame.local_second >= 0:
		for i in 2:
			var at := frame.position_of(0 if i == 0 else frame.local_second)
			_hud.local_at[i] = camera.unproject_position(at + Vector3.UP * 2.12)
	if frame.network_seat >= 0:
		_hud.you_at = camera.unproject_position(
			frame.position_of(frame.network_seat) + Vector3.UP * 2.1
		)
		if frame.call_id >= 0:
			_hud.call_at = camera.unproject_position(
				frame.position_of(frame.call_id) + Vector3.UP * 2.1
			)
	_hud.review_point = Vector2.INF
	_hud.charge_point = Vector2.INF
	if _hud.replay_progress < 0.0:
		if frame.charging and frame.charge_target.is_finite():
			_hud.charge_point = camera.unproject_position(frame.charge_target)
		guide.sync(frame)
	else:
		guide.reset()
		if (
			not frame.live
			and (
				frame.outcome
				in [
					Rules.Outcome.DOWN,
					Rules.Outcome.OUT,
					Rules.Outcome.SHORT,
					Rules.Outcome.SERVICE
				]
			)
			and is_zero_approx(frame.point_contact.y)
		):
			_hud.review_point = camera.unproject_position(frame.point_contact)
		elif _hud.show_contact:
			_hud.review_point = camera.unproject_position(
				Shuttle.visible_cork(frame.hitter_pose().contact)
			)
	_hud.sync(frame)
	var inspecting := (frame.live or frame.ready) and _hud.replay_progress < 0
	if singles_overlay:
		singles_overlay.visible = (
			inspecting and not frame.doubles and not frame.versus and frame.drill < 0
		)
		if singles_overlay.visible:
			singles_overlay.sync(camera)
	if overlay:
		overlay.visible = frame.doubles and inspecting
		if overlay.visible:
			overlay.sync(frame, camera)


func hide_extras() -> void:
	_restore_actors()
	_pending_impact = null
	_actors.partners(false)
	target.hide()
	guide.reset()
