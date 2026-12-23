extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/simulation/charge_forecast.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session_base.gd")
const Availability := preload("res://src/simulation/stroke_availability.gd")
const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")

const SERVE_HINT := "SPACE   Tap flick / Hold 0.5s high     K   Short     WASD   Aim"
const Prompt := preload("res://src/app/prompt.gd")
var dual := false
var simulation: Simulation
var link: Session
var competition: bool
var _guide_enabled: bool
var _options: Availability
var _prompt := Prompt.new()


func _init(game: Simulation, forecast: ChargeForecast) -> void:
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
	if link is Four:
		return _four_hint(link)
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_hint()
	if simulation.receiver != Simulation.HUMAN:
		return _recovery_hint()
	return _return_hint()


func _four_hint(room: Four) -> String:
	if room.waiting_to_play:
		return "CPU covering    •    Control returns next point"
	if simulation.receiver != Seats.team_of(room.side) or simulation.lineup.assigned != room.side:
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
			return (
				"Rematch needs another player    •    %s to leave"
				% ("P" if OS.has_feature("web") else "Esc")
			)
		var action := "Waiting for players" if link.voted else "SPACE    Rematch"
		return "%s    •    %d / %d ready" % [action, count, total]
	if link.voted:
		return "Rematch requested    •    Waiting for opponent"
	if link.offered:
		return "Opponent wants a rematch    •    SPACE to accept"
	return "SPACE    Request rematch"


func _waiting_hint() -> String:
	if simulation.board.game_over and simulation.pause == 0:
		if link and link.result_final(simulation):
			return _rematch_hint()
		if competition and simulation.board.winner >= 0:
			return "SPACE    Return to tour"
		var shared := simulation.kind == Simulation.Kind.VERSUS and not link and not dual
		var keys := "SPACE or ENTER" if shared else "SPACE"
		return keys + ("    Rematch" if simulation.board.winner >= 0 else "    Next game")
	if not simulation.feedback.is_empty():
		return simulation.feedback
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_serve_hint()
	return _serve_hint()


func _versus_serve_hint() -> String:
	if dual:
		return ("MINT    " if simulation.server == 0 else "GOLD    ") + SERVE_HINT
	if link:
		return SERVE_HINT if simulation.server == link.side else "Waiting for service"
	return (
		"MINT     Space   Tap flick / Hold high     G   Short     WASD   Aim"
		if simulation.server == 0
		else "GOLD     Enter   Tap flick / Hold high     K   Short     Arrows   Aim"
	)


func _serve_hint() -> String:
	if link is Four:
		return _four_serve()
	if simulation.kind == Simulation.Kind.DOUBLES:
		if simulation.server_id == 2:
			return "SPACE    Partner serves"
		if simulation.lineup.assigned == 2:
			return "SPACE    Partner receives"
	if simulation.server == Simulation.HUMAN:
		return SERVE_HINT
	return "SPACE    Receive"


func _four_serve() -> String:
	if simulation.server_id == link.side:
		return SERVE_HINT
	if simulation.lineup.assigned == link.side:
		return "You receive"
	if simulation.server == Seats.team_of(link.side):
		return "Partner serves"
	return "Partner receives"


func _versus_hint() -> String:
	var side := simulation.receiver
	if link and link.side != side:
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
	var shared := versus and not link and not dual
	var hit := "Enter   Hit" if shared and side == 1 else "Space   Hit"
	if _options.pickup:
		return hit
	var keys: Dictionary = Keyboard.ACTIONS[side if shared else 1]
	var options := PackedStringArray()
	if versus:
		options.append("MINT" if side == 0 else "GOLD")
	if _options.hit_only:
		options.append(hit)
	else:
		for action: StringName in _options.manual:
			options.append(
				"%c   %s" % [keys.find_key(action), String(_options.manual[action]).capitalize()]
			)
		if not versus and simulation.too_low and _options.below_smash:
			options.append("•   " + simulation.feedback)
	return "     ".join(options)
