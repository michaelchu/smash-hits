extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/presentation/charge_forecast.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Shots := preload("res://src/simulation/shots.gd")
const STROKES := [&"clear", &"drop", &"drive", &"slice", &"smash"]
const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")

const Prompt := preload("res://src/app/prompt.gd")
var simulation: Simulation
var link: Session
var competition: bool
var _guide_enabled: bool
var _charge_forecast: ChargeForecast
var _forecast: Contacts
var _prompt := Prompt.new()


func _init(game: Simulation, forecast: ChargeForecast) -> void:
	simulation = game
	_charge_forecast = forecast
	_forecast = Contacts.new(Flight.new(game.config))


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
		if link and link.online and simulation.board.winner >= 0:
			return _rematch_hint()
		if competition and simulation.board.winner >= 0:
			return "SPACE    Return to tour"
		var shared := simulation.kind == Simulation.Kind.VERSUS and not link
		var keys := "SPACE or ENTER" if shared else "SPACE"
		return keys + ("    Rematch" if simulation.board.winner >= 0 else "    Next game")
	if not simulation.feedback.is_empty():
		return simulation.feedback
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_serve_hint()
	return _serve_hint()


func _versus_serve_hint() -> String:
	if link:
		return (
			"SPACE    High serve       K    Short serve"
			if simulation.server == link.side
			else "Waiting for service"
		)
	return (
		"MINT     Space   High serve     G   Short"
		if simulation.server == 0
		else "GOLD     Enter   High serve     K   Short"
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
		return "SPACE    High serve       K    Short serve"
	return "SPACE    Receive"


func _four_serve() -> String:
	if simulation.server_id == link.side:
		return "SPACE    High serve       K    Short serve"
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
	var player := simulation.lineup.players[side]
	var point := simulation.bird
	var velocity := simulation.velocity
	var config := player.stats.motion
	var lead := link.input_delay if link else 0.0
	if player.stroke_age + lead < config.swing_cooldown:
		return ""
	if link:
		if not _forecast.forecast(point, velocity, lead):
			return ""
		point = _forecast.end.position
		velocity = _forecast.end.velocity
	# A tap now can connect before its window expires. Don't light up
	# based solely on sprint speed if braking would leave us short.
	var elapsed := 0.0
	# Leave one simulation tick of margin for steering between samples.
	_prompt.hit_window = player.hit_window(simulation.incoming_stroke(), point)
	if config.is_soft(simulation.incoming_stroke()):
		_prompt.auto_shot = _charge_forecast.pickup(simulation, side, point, velocity)
		if _prompt.auto_shot != &"":
			_prompt.actionable = true
			_prompt.hit_window = config.pickup_window
			return (
				"Enter   Hit"
				if simulation.kind == Simulation.Kind.VERSUS and not link and side == 1
				else "Space   Hit"
			)
	var horizon := maxf(0.0, _prompt.hit_window - Simulation.MAX_INTERVAL)
	var jump := player.height_after(lead)
	var speed := player.velocity.length()
	var stop_time := speed / config.braking if config.braking > 0 and not player.airborne() else INF
	while true:
		var body := player.position + player.velocity * (lead + elapsed)
		var relative := point - Vector3.UP * jump
		if Movement.reachable(body, relative, config):
			var braking := minf(elapsed, stop_time)
			var coast := braking * (1.0 - 0.5 * braking / maxf(stop_time, 0.001))
			var stopped := player.position + player.velocity * (lead + coast)
			if Movement.reachable(stopped, relative, config):
				break
		var dt := minf(Simulation.MAX_INTERVAL, horizon - elapsed)
		if dt <= Simulation.TIME_EPSILON or not _forecast.forecast(point, velocity, dt):
			return ""
		elapsed += dt
		point = _forecast.end.position
		velocity = _forecast.end.velocity
		jump = player.height_after(lead + elapsed)
	var expected := player.position + player.velocity * (lead + elapsed)
	var request := Shots.automatic(
		point,
		expected,
		player.velocity,
		jump,
		player.energy,
		player.recovery,
		config,
		simulation.incoming_stroke()
	)
	_prompt.actionable = true
	_prompt.auto_shot = Shots.classify(request, point, jump, config)
	var versus := simulation.kind == Simulation.Kind.VERSUS
	var keys: Dictionary = Keyboard.ACTIONS[side if versus and not link else 1]
	var options := PackedStringArray()
	if versus:
		options.append("MINT" if side == 0 else "GOLD")
	if elapsed > config.swing_window - Simulation.MAX_INTERVAL + Simulation.TIME_EPSILON:
		options.append("Enter   Hit" if versus and not link and side == 1 else "Space   Hit")
		return "     ".join(options)
	for action: StringName in STROKES:
		if point.y - jump >= Shots.minimum(action, config) - Movement.EPSILON:
			var shot := Shots.classify(action, point, jump, config)
			options.append("%c   %s" % [keys.find_key(action), String(shot).capitalize()])
	if not versus and simulation.too_low and point.y - jump < config.smash_height:
		options.append("•   " + simulation.feedback)
	return "     ".join(options)
