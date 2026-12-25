extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/simulation/charge_forecast.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session_base.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Replay := preload("res://src/presentation/replay.gd")
const Frame := preload("res://src/presentation/match_frame.gd")

const Controls := preload("res://src/app/court_controls.gd")
const Prompts := preload("res://src/app/match_prompts.gd")
var simulation: Simulation
var _charge_forecast: ChargeForecast
var _prompts: Prompts

var _controls: Controls


func _init(game: Simulation, dual := false, swapped := false) -> void:
	_controls = Controls.new(game, dual, swapped)
	simulation = game
	_charge_forecast = ChargeForecast.new(game.config)
	_prompts = Prompts.new(game, _charge_forecast, _controls)


func capture(
	replay: Replay, training: Training, link: Session, competition: bool, guide_enabled: bool
) -> Frame:
	var prompt := _prompts.build(training, link, competition, guide_enabled)
	var frame := replay.capture(simulation, prompt.text, link.side if link is Four else -1)
	frame.dual = _controls.dual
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


## Name the stroke for the touch button. The forecast knows whether a held
## shuttle is still high enough to smash or drive.
func _gesture_stroke(feet: Feet) -> String:
	match feet.intent:
		Feet.Intent.CLEAR:
			return "Clear"
		Feet.Intent.DROP:
			return "Drop"
		Feet.Intent.SMASH:
			var kind := _charge_forecast.kind
			if kind == &"" or simulation.config.is_smash(kind):
				return "Smash"
		Feet.Intent.DRIVE:
			if _charge_forecast.kind in [&"", &"drive"]:
				return "Drive"
	return ""


func _capture_jump(frame: Frame, link: Session) -> void:
	var side := _controls.return_seat(link)
	if (
		simulation.waiting
		or not _controls.controls_return(side)
		or simulation.lineup.assigned != side
	):
		return
	var feet := simulation.lineup.players[side]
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
	if simulation.serve_input == Simulation.ServeInput.AIMING:
		var server := simulation.server_id
		if link and link.side != server:
			return
		frame.aiming_serve = true
		frame.steering = true
		frame.charge = clampf(
			(
				simulation.serve_hold
				/ maxf(simulation.config.high_serve_hold, Simulation.TIME_EPSILON)
			),
			0,
			1
		)
		var short := simulation.serve_short and not simulation.flicking()
		if short:
			frame.charge = 0.0
		frame.stroke = _serve_name()
		frame.charging = true
		frame.charge_key = _charge_key(
			&"drop" if short else &"hit", _controls.shared_device(server, link)
		)
		frame.charge_target = _charge_forecast.predict(simulation, server)
		frame.charge_ready = (
			frame.charge_target.is_finite()
			and simulation.board.service_in(frame.charge_target, simulation.config)
		)
		return
	if simulation.serve_remaining > 0.0:
		# The release can still change a touch serve, so name the final one.
		if simulation.server_id == (link.side if link else Simulation.HUMAN):
			frame.stroke = _serve_name()
		return
	var side := _controls.return_seat(link)
	if simulation.waiting or not _controls.controls_return(side):
		return
	var feet := simulation.lineup.players[side]
	var lead := link.input_delay if link else 0.0
	# Forecast first, so a fresh swipe is never named after the previous shot.
	var landing := _charge_forecast.predict(simulation, side, lead)
	frame.steering = feet.steering
	if not feet.charging:
		frame.stroke = _gesture_stroke(feet)
		return
	frame.swing_pending = true
	if feet.charge_time < feet.charge_threshold:
		frame.stroke = _gesture_stroke(feet)
		return
	frame.charging = true
	frame.charge_key = _charge_key(feet.charge_shot, _controls.shared_device(side, link))
	frame.charge = feet.charge_ratio
	frame.charge_target = landing
	frame.stroke = _gesture_stroke(feet)
	var window := feet.hit_window(simulation.incoming_stroke(), simulation.bird, true)
	frame.charge_ready = (
		frame.charge_target.is_finite()
		and _charge_forecast.seconds <= lead + window - Simulation.MAX_INTERVAL
	)


func _serve_name() -> String:
	if simulation.flicking():
		return "Flick"
	return "Short" if simulation.serve_short else "High"


func _charge_key(shot: StringName, shared_side: int) -> String:
	if shot == &"hit":
		return "ENTER" if shared_side == 1 else "SPACE"
	var keys: Dictionary = Keyboard.ACTIONS[0 if shared_side == 0 else 1]
	return "%c" % keys.find_key(shot)
