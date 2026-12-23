extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/simulation/charge_forecast.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session_base.gd")
const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Replay := preload("res://src/presentation/replay.gd")
const Frame := preload("res://src/presentation/match_frame.gd")

const Prompts := preload("res://src/app/match_prompts.gd")
var simulation: Simulation
var _charge_forecast: ChargeForecast
var _prompts: Prompts

var _swapped := false


func _init(game: Simulation, dual := false, swapped := false) -> void:
	_swapped = swapped
	simulation = game
	_charge_forecast = ChargeForecast.new(game.config)
	_prompts = Prompts.new(game, _charge_forecast)
	_prompts.dual = dual


func capture(
	replay: Replay, training: Training, link: Session, competition: bool, guide_enabled: bool
) -> Frame:
	var prompt := _prompts.build(training, link, competition, guide_enabled)
	var frame := replay.capture(simulation, prompt.text, link.side if link is Four else -1)
	frame.dual = _prompts.dual
	frame.actionable = prompt.actionable
	frame.auto_shot = prompt.auto_shot
	frame.hit_window = prompt.hit_window
	frame.competition = competition
	frame.network_side = Seats.team_of(link.side) if link else -1
	if link is Four:
		frame.quality = link.quality
		frame.active_seats = link.active_humans
		frame.call_id = simulation.lineup.call_id
		frame.call_action = simulation.lineup.call_action
	if training:
		frame.drill = training.drill
		frame.practice_speed = training.speed
		frame.meter = training.timing_meter()
		frame.target = training.target
		frame.radius = training.radius
		frame.attempts = training.attempts
		frame.targets = training.score
		frame.summary = training.summary() if training.complete else ""
	_capture_charge(frame, link)
	_capture_jump(frame, link)
	return frame


func _capture_jump(frame: Frame, link: Session) -> void:
	var side := link.side if link else simulation.receiver
	if simulation.local_second >= 0:
		side = simulation.lineup.assigned
	if (
		simulation.waiting
		or simulation.receiver != Seats.team_of(side)
		or simulation.lineup.assigned != side
	):
		return
	var feet := simulation.lineup.players[side]
	if not feet.human_controlled:
		return
	frame.jump_queued = feet.jump_pending or (feet.airborne() and feet.swing == &"smash")
	if frame.jump_queued:
		return
	var lead := link.input_delay if link else 0.0
	var target := simulation.lineup.target
	if is_finite(target.jump_wait(feet, lead)):
		frame.jump_available = target.peak_offset() + lead >= -simulation.config.queue_grace
		if frame.charging:
			frame.charge_ready = frame.jump_available and frame.charge_target.is_finite()


func _capture_charge(frame: Frame, link: Session) -> void:
	var shared := (frame.versus or frame.local_second >= 0) and not link and not frame.dual
	if simulation.serve_input == Simulation.ServeInput.AIMING:
		var server := simulation.server_id
		if link and link.side != server:
			return
		frame.aiming_serve = true
		frame.charge = clampf(
			(
				simulation.serve_hold
				/ maxf(simulation.config.high_serve_hold, Simulation.TIME_EPSILON)
			),
			0,
			1
		)
		frame.charging = true
		frame.charge_key = _charge_key(
			&"drop" if simulation.serve_short and not simulation.flicking() else &"hit",
			_device(server) if shared else -1
		)
		frame.charge_target = _charge_forecast.predict(simulation, server)
		frame.charge_ready = (
			frame.charge_target.is_finite()
			and simulation.board.service_in(frame.charge_target, simulation.config)
		)
		return
	var side := link.side if link is Four else simulation.receiver
	if frame.local_second >= 0:
		side = frame.assigned
		if not simulation.lineup.players[side].human_controlled:
			return
	if simulation.waiting or (link and Seats.team_of(link.side) != simulation.receiver):
		return
	var feet := simulation.lineup.players[side]
	if not feet.charging:
		return
	frame.swing_pending = true
	if feet.charge_time < feet.charge_threshold:
		return
	frame.charging = true
	frame.charge_key = _charge_key(feet.charge_shot, _device(side) if shared else -1)
	frame.charge = feet.charge_ratio
	var lead := link.input_delay if link else 0.0
	frame.charge_target = _charge_forecast.predict(simulation, side, lead)
	var window := feet.hit_window(simulation.incoming_stroke(), simulation.bird, true)
	frame.charge_ready = (
		frame.charge_target.is_finite()
		and _charge_forecast.seconds <= lead + window - Simulation.MAX_INTERVAL
	)


func _device(seat: int) -> int:
	return int(seat != 0) ^ int(_swapped)


func _charge_key(shot: StringName, shared_side: int) -> String:
	if shot == &"hit":
		return "ENTER" if shared_side == 1 else "SPACE"
	var keys: Dictionary = Keyboard.ACTIONS[0 if shared_side == 0 else 1]
	return "%c" % keys.find_key(shot)
