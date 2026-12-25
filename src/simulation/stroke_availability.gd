extends RefCounted

## Estimate visible options without consuming commands or simulation randomness.
const Contacts := preload("res://src/simulation/contacts.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Shots := preload("res://src/simulation/shots.gd")
const STROKES := [&"clear", &"drop", &"drive", &"slice", &"smash"]
const Simulation := preload("res://src/simulation/match.gd")
const ChargeForecast := preload("res://src/simulation/charge_forecast.gd")
var auto_shot: StringName
var hit_window: float
var pickup: bool
var hit_only: bool
var below_smash: bool
var manual: Dictionary[StringName,StringName] = {}
var _charge_forecast: ChargeForecast
var _forecast: Contacts


func _init(game: Simulation, forecast: ChargeForecast) -> void:
	_charge_forecast = forecast
	_forecast = Contacts.new(Flight.new(game.config))


func evaluate(simulation: Simulation, side: int, lead: float) -> void:
	var player := simulation.lineup.players[side]
	var point := simulation.bird
	var velocity := simulation.velocity
	var config := player.stats.motion
	auto_shot = &""
	hit_window = simulation.config.swing_window
	pickup = false
	hit_only = false
	below_smash = false
	manual.clear()
	if player.stroke_age + lead < config.swing_cooldown:
		return
	if lead > 0:
		if not _forecast.forecast(point, velocity, lead):
			return
		point = _forecast.end.position
		velocity = _forecast.end.velocity
	# A tap now can connect before its window expires. Don't light up
	# based solely on sprint speed if braking would leave us short.
	var elapsed := 0.0
	# Leave one simulation tick of margin for steering between samples.
	hit_window = player.hit_window(simulation.incoming_stroke(), point)
	if config.is_soft(simulation.incoming_stroke(), player.low_forecourt):
		auto_shot = _charge_forecast.pickup(simulation, side, point, velocity)
		if auto_shot != &"":
			pickup = true
			hit_window = _charge_forecast.pickup_window
			return
	var horizon := maxf(0.0, hit_window - Simulation.MAX_INTERVAL)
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
			return
		elapsed += dt
		point = _forecast.end.position
		velocity = _forecast.end.velocity
		jump = player.height_after(lead + elapsed)
	var expected := player.position + player.velocity * (lead + elapsed)
	var plan := simulation.lineup.auto_plan(side)
	var request := Shots.automatic(
		point,
		expected,
		player.velocity,
		jump,
		player.energy,
		player.recovery,
		config,
		simulation.incoming_stroke(),
		plan,
		plan.lane(config)
	)
	auto_shot = Shots.classify(request, point, jump, config)
	hit_only = elapsed > config.swing_window - Simulation.MAX_INTERVAL + Simulation.TIME_EPSILON
	if hit_only:
		return
	below_smash = point.y - jump < config.attack_height(point.z)
	for action: StringName in STROKES:
		if point.y - jump >= Shots.minimum(action, config, point.z) - Movement.EPSILON:
			manual[action] = Shots.classify(action, point, jump, config)
