extends Node3D

const Config := preload("res://src/simulation/config.gd")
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


func setup(config: Config) -> void:
	RenderingServer.set_default_clear_color(Art.INK)
	add_child(camera)
	add_child(light)
	light.rotation_degrees = Vector3(-62, -25, 0)
	light.shadow_enabled = true
	light.light_energy = 1.35
	light.shadow_opacity = 0.48
	light.directional_shadow_max_distance = 29.0
	light.shadow_blur = 1.4
	add_child(_court)
	_court.setup(config)
	add_child(_actors)
	add_child(target)
	add_child(guide)
	guide.setup(config)
	add_child(_hud)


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


func sync(frame: Frame, delta: float, restore := false) -> void:
	_actors.partners(frame.doubles, frame.human_blue)
	if restore:
		_actors.display(frame)
	else:
		_actors.sync(
			frame.human,
			frame.cpu,
			frame.bird,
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
			_actors._ally.sync(frame.ally, frame.bird, frame.velocity, delta, frame.ally_pose)
			_actors._rival.sync(frame.rival, frame.bird, frame.velocity, delta, frame.rival_pose)
	target.visible = frame.drill >= 0 and frame.summary.is_empty()
	if target.visible:
		target.position = frame.target + Vector3.UP * 0.017
		target.scale = Vector3.ONE * frame.radius
	_court.service_guide(frame.ready and frame.drill < 0, frame.receiver_position(), frame.doubles)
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
		if frame.live and frame.charging and frame.charge_target.is_finite():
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
			_hud.review_point = camera.unproject_position(frame.hitter_pose().contact)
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
	_actors.partners(false)
	target.hide()
	guide.reset()
