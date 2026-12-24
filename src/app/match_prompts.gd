extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/simulation/charge_forecast.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session_base.gd")
const Availability := preload("res://src/simulation/stroke_availability.gd")
const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")

const Controls := preload("res://src/app/court_controls.gd")
const Prompt := preload("res://src/app/prompt.gd")
var controls: Controls
var simulation: Simulation
var link: Session
var competition: bool
var _guide_enabled: bool
var _options: Availability
var _prompt := Prompt.new()


func _init(game: Simulation, forecast: ChargeForecast, mapping: Controls) -> void:
	controls = mapping
	simulation = game
	_options = Availability.new(game, forecast)


func build(training: Training, connection: Session, tour: bool, guide_enabled: bool) -> Prompt:
	link = connection
	competition = tour
	_guide_enabled = guide_enabled
	_prompt.reset(simulation.config.swing_window)
	if training:
		_prompt.text = training.hint()
		_prompt.actionable = training.actionable
	else:
		_prompt.text = _hint()
	link = null
	return _prompt


func _hint() -> String:
	if simulation.serve_remaining > 0:
		return ""
	if simulation.waiting:
		return _waiting_hint()
	if simulation.local_second >= 0:
		return _local_hint()
	if link is Four:
		return _four_hint(link)
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_hint()
	return _return_hint() if simulation.receiver == Simulation.HUMAN else _recovery_hint()


func _local_hint() -> String:
	var assigned := controls.return_seat(link)
	if not controls.controls_return(assigned):
		return "CPU covering"
	var hint := _stroke_hint(assigned)
	return _local_name(assigned) + ("   ·   " + hint if not hint.is_empty() else " to return")


func _four_hint(room: Four) -> String:
	if room.waiting_to_play:
		return "CPU covering    •    Control returns next point"
	if not controls.controls_return(room.side) or simulation.lineup.assigned != room.side:
		return ""
	if simulation.lineup.players[room.side].lunging():
		return ""
	return _stroke_hint(room.side)


func _rematch_hint() -> String:
	if link is Four:
		var count := 0
		var total := 0
		for id in 4:
			if link.humans & (1 << id):
				total += 1
				count += int(bool(link.votes & (1 << id)))
		if total < 2:
			return "Rematch needs another player"
		var action := "Waiting for players" if link.voted else "Rematch"
		return "%s    •    %d / %d ready" % [action, count, total]
	if link.voted:
		return "Rematch requested    •    Waiting for opponent"
	if link.offered:
		return "Opponent wants a rematch    •    Ready to accept"
	return "Request rematch"


func _waiting_hint() -> String:
	if simulation.board.game_over and simulation.pause == 0:
		if link and link.result_final(simulation):
			return _rematch_hint()
		if competition and simulation.board.winner >= 0:
			return "Return to tour"
		return "Rematch" if simulation.board.winner >= 0 else "Next game"
	if not simulation.feedback.is_empty():
		return simulation.feedback
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_serve_hint()
	return _serve_hint()


func _versus_serve_hint() -> String:
	if link:
		return "Your serve" if simulation.server == link.side else "Waiting for service"
	return "Player %d serves" % (simulation.server + 1)


func _local_name(seat: int) -> String:
	if seat == 0:
		return "Player 1"
	return "Player 2" if seat == simulation.local_second else "CPU"


func _serve_hint() -> String:
	if simulation.local_second >= 0:
		return (
			"%s serves   ·   %s receives"
			% [_local_name(simulation.server_id), _local_name(simulation.lineup.assigned)]
		)
	if link is Four:
		return _four_serve()
	if simulation.kind == Simulation.Kind.DOUBLES:
		if simulation.server_id == 2:
			return "Partner serves"
		if simulation.lineup.assigned == 2:
			return "Partner receives"
	if simulation.server == Simulation.HUMAN:
		return "Your serve"
	return "Ready to receive"


func _four_serve() -> String:
	if simulation.server_id == link.side:
		return "Your serve"
	if simulation.lineup.assigned == link.side:
		return "You receive"
	if simulation.server == Seats.team_of(link.side):
		return "Partner serves"
	return "Partner receives"


func _versus_hint() -> String:
	var side := controls.return_seat(link)
	if not controls.controls_return(side):
		return ""
	if simulation.lineup.players[side].lunging():
		return ""
	return _stroke_hint(side)


func _recovery_hint() -> String:
	if _guide_enabled and simulation.kind == Simulation.Kind.SINGLES and simulation.serving:
		var centre := Vector3.BACK * simulation.config.half_length * 0.5
		if simulation.human.distance_to(centre) > simulation.config.reach * 0.55:
			return "Recover to centre"
	return ""


func _return_hint() -> String:
	if simulation.kind == Simulation.Kind.DOUBLES and simulation.lineup.assigned == 2:
		if simulation.serving:
			return "Partner receives"
		if not simulation.reachable(simulation.human):
			return "Partner covering"
	if simulation.human_feet.lunging():
		return "Lunge"
	var hint := _stroke_hint(Simulation.HUMAN)
	if not hint.is_empty():
		return hint
	if simulation.kind == Simulation.Kind.DOUBLES and simulation.feedback.is_empty():
		return "Your return"
	return simulation.feedback


func _stroke_hint(side: int) -> String:
	_options.evaluate(simulation, side, link.input_delay if link else 0.0)
	_prompt.hit_window = _options.hit_window
	_prompt.auto_shot = _options.auto_shot
	_prompt.actionable = _options.auto_shot != &""
	if not _prompt.actionable:
		return ""
	var versus := simulation.kind == Simulation.Kind.VERSUS
	if _options.pickup:
		return "Hit"
	var options := PackedStringArray()
	if versus:
		options.append("PLAYER %d" % (side + 1))
	if _options.hit_only:
		options.append("Hit")
	else:
		for action: StringName in _options.manual:
			options.append(String(_options.manual[action]).capitalize())
		if not versus and simulation.too_low and _options.below_smash:
			options.append("•   " + simulation.feedback)
	return "   ·   ".join(options)
