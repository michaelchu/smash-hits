extends RefCounted

## Eight feeds on a dedicated singles court. The coach sets the initial
## flight and judges the resulting stroke and official landing.
enum Drill { CLEAR, DROP, SMASH, FOOTWORK }

const Simulation := preload("res://src/simulation/match.gd")
const Rules := preload("res://src/simulation/rules.gd")
const LABELS := ["Clears", "Drops", "Smashes", "Footwork"]
const TOTAL := 8
const STROKES := [&"clear", &"drop", &"smash", &"clear"]
const KEYS := ["J", "K", "L", "J"]
const CLEAN_QUALITY := 0.88
const SPEEDS := [1.0, 0.75, 0.5]
const SPEED_LABELS := ["Full speed", "75%", "50%"]
const METER_APPROACH := 2.0
const METER_LATE := 0.35

var actionable := false
var drill: int
var speed: float
var target: Vector3
var radius := 0.70
var attempts: int
var hits: int
var timed: int
var clean: int
var score: int
var complete: bool:
	get:
		return attempts == TOTAL

var _game: Simulation
var _started: bool
var _note: String
var _timing_height: float


func _init(game: Simulation, mode: int = Drill.CLEAR, speed_index := 0) -> void:
	_game = game
	_game.cpu_enabled = false
	drill = clampi(mode, Drill.CLEAR, Drill.FOOTWORK)
	speed = SPEEDS[clampi(speed_index, 0, SPEEDS.size() - 1)]
	_timing_height = game.config.smash_height
	if drill == Drill.SMASH:
		_timing_height = game.config.practice_smash_height
	restart()


func restart() -> void:
	attempts = 0
	hits = 0
	timed = 0
	clean = 0
	score = 0
	_started = false
	_game.lineup.restart()
	_game.reset_point()
	_set_up(Vector3(0, 0, _game.config.start_depth))


func _set_up(position: Vector3) -> void:
	var config := _game.config
	var side := -1.0 if mini(attempts, TOTAL - 1) % 2 == 0 else 1.0
	var depth := config.clear.x
	if drill == Drill.DROP:
		depth = config.drop.x
	elif drill == Drill.SMASH:
		# Centre the ring between the flatter grounded smash and steeper jump.
		depth = config.smash.x - radius * 0.5
	target = Vector3(
		side * (config.half_width - radius), 0, -minf(depth, config.half_length - radius)
	)
	_game.board.restart(Simulation.CPU)
	_game.receiver = Simulation.HUMAN
	_game.human = position
	_game.cpu = Vector3(-config.serve_offset.x, 0, -config.start_depth)
	_game.bird = _game.cpu + config.serve_offset * Vector3(1, 1, -1)
	_note = "Miss   •   Swing as the bar reaches mint"


func _feed() -> void:
	var config := _game.config
	if drill == Drill.SMASH:
		_game.hit(
			Simulation.CPU,
			signf(target.x) * config.aim_width,
			config.high_clear.x,
			config.clear.y,
			&"lift"
		)
		return
	var x := -signf(target.x) * config.aim_width if drill == Drill.FOOTWORK else 0.0
	_game.hit(Simulation.CPU, x, config.start_depth + 0.6, config.serve.y, &"lift")


func step(dt: float, movement: Vector2, aim: float, action: StringName, sprint := false) -> void:
	if action == &"restart":
		restart()
		return
	if (not _started or complete) and action == &"serve":
		if complete:
			restart()
		_started = true
		_feed()
		action = &""
	if not _started:
		return

	dt *= speed
	# Catch each point before the singles intermission resets the court.
	while dt > Simulation.TIME_EPSILON and (not complete or _game.pause > 0):
		var interval := minf(dt, Simulation.MAX_INTERVAL)
		var resting := _game.waiting
		var position := _game.human
		if (
			not resting
			and _game.receiver == Simulation.HUMAN
			and action in [&"release", &"hit", &"clear", &"drop", &"smash", &"drive", &"slice"]
		):
			_note = _miss_hint()
		_game.step(interval, movement, aim, action, sprint)
		if not resting and _game.waiting:
			_judge()
		elif resting and _game.pause == 0:
			_set_up(
				position if drill == Drill.FOOTWORK else Vector3(0, 0, _game.config.start_depth)
			)
			if not complete:
				_feed()
		action = Simulation.Command.continued_action(action)
		dt -= interval


func _miss_hint() -> String:
	if (
		_game.velocity.y > 0
		or _game.bird.y > _game.config.max_contact + _game.human_feet.jump_height
	):
		return "Early   •   Wait for the shuttle to drop"
	if _game.bird.y < _timing_height:
		return "Late   •   Swing earlier"
	return "Miss   •   Move closer to the shuttle"


func _judge() -> void:
	attempts += 1
	var feet := _game.human_feet
	if feet.stroke == &"":
		return
	hits += 1
	timed += int(feet.contact.y >= _timing_height)
	clean += int(feet.quality >= CLEAN_QUALITY)
	var kind := &"smash" if feet.stroke == &"jump_smash" else feet.stroke
	if kind == &"lift" and STROKES[drill] == &"clear":
		_note = "Lift   •   Swing earlier for a clear"
	elif kind != STROKES[drill]:
		_note = "Try %s for a %s" % [KEYS[drill], STROKES[drill]]
	elif _game.outcome == Rules.Outcome.OUT:
		_note = "Out   •   Set your feet before swinging"
	elif _game.outcome != Rules.Outcome.DOWN:
		_note = (
			"Net   •   Take the shuttle higher" if _game.outcome == Rules.Outcome.NET else "Short"
		)
	elif _game.point_contact.distance_to(target) > radius:
		_note = "In   •   Aim for the ring with WASD"
	else:
		score += 1
		_note = "On target   •   %d%% quality" % roundi(feet.quality * 100)


func hint() -> String:
	actionable = false
	if complete:
		return "Set complete   •   SPACE    Try again"
	var cue := "%s + %s   %s" % ["LEFT" if target.x < 0 else "RIGHT", KEYS[drill], STROKES[drill]]
	if not _started:
		return "SPACE    Start %d feeds   •   %s" % [TOTAL, cue]
	if _game.waiting:
		return _note
	if _game.receiver == Simulation.CPU:
		var timing := "On time" if _game.human_feet.contact.y >= _timing_height else "Late"
		return "%s   •   %d%% quality" % [timing, roundi(_game.human_feet.quality * 100)]
	if drill == Drill.SMASH:
		return _smash_hint()
	return _approach_hint(cue)


func _smash_hint() -> String:
	var feet := _game.human_feet
	var cue := "A + L" if target.x < 0 else "D + L"
	if feet.swing != &"":
		return "Jump queued" if feet.jump_pending or feet.airborne() else "Smash queued"
	if _game.velocity.y < 0 and _game.bird.y < _timing_height:
		return "Late   •   Take it higher next time"
	if not feet.in_circle:
		var offset := _game.lineup.target.center - _game.human
		var direction := ""
		if absf(offset.z) > _game.config.return_radius * 0.5:
			direction = "back " if offset.z > 0 else "forward "
		if absf(offset.x) > _game.config.return_radius * 0.5:
			direction += "left" if offset.x < 0 else "right"
		return "Move " + direction.strip_edges() + "   •   " + cue
	var meter := timing_meter()
	if meter.x < 0:
		return "Ground smash   •   " + cue
	if meter.x >= meter.y:
		actionable = true
		return "NOW   •   Jump smash   •   " + cue
	return "Get set   •   " + cue


func _approach_hint(cue: String) -> String:
	if _game.reachable(_game.human) and _game.bird.y >= _timing_height:
		actionable = true
		return "NOW   •   " + cue
	if _game.velocity.y < 0 and _game.bird.y < _timing_height:
		return "Late   •   Take it higher next time"
	if drill == Drill.FOOTWORK:
		var offset := -signf(target.x) * _game.config.aim_width - _game.human.x
		if absf(offset) > _game.config.reach * 0.5:
			return ("Move right" if offset > 0 else "Move left") + "   •   " + cue
	if _game.velocity.y < 0 and _game.bird.y < _game.config.max_contact + 1.0:
		return "Get set   •   " + cue
	return "Watch the shuttle   •   " + cue


## Cursor, opening and closing positions in a left-to-right display.
func timing_meter() -> Vector3:
	if not _started or complete or _game.waiting or _game.receiver != Simulation.HUMAN:
		return Vector3(-1, 0, 0)
	if drill == Drill.SMASH:
		return _jump_meter()
	if _game.velocity.y >= 0:
		return Vector3(-1, 0, 0)
	var high := _game.config.max_contact + _game.human_feet.jump_height
	var start := high + METER_APPROACH
	var end := _timing_height - METER_LATE
	return Vector3(
		clampf(inverse_lerp(start, end, _game.bird.y), 0.0, 1.0),
		inverse_lerp(start, end, high),
		inverse_lerp(start, end, _timing_height)
	)


# Show the time to request a jump, well before standing racket contact.
func _jump_meter() -> Vector3:
	var feet := _game.human_feet
	var flight := _game.lineup.target
	var wait := flight.jump_wait(feet)
	if feet.swing != &"" or not is_finite(wait):
		return Vector3(-1, 0, 0)
	var age := _game.cpu_feet.stroke_age
	var opens := age - flight.peak_offset() - _game.config.queue_grace
	var closes := age + wait
	var start := maxf(0, opens - _game.config.practice_lead)
	if closes <= opens:
		return Vector3(-1, 0, 0)
	return Vector3(
		clampf(inverse_lerp(start, closes, age), 0, 1), inverse_lerp(start, closes, opens), 1
	)


func summary() -> String:
	return (
		"%d/%d targets   •   %d hits   •   %d on time   •   %d clean"
		% [score, TOTAL, hits, timed, clean]
	)
