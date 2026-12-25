extends RefCounted

## Self-contained display state. Replaying a frame never advances the match.
const Pose := preload("res://src/presentation/player_pose.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")

var end_fov := 0.0
var lead_fov := 0.0
var competition := false
var drill := -1
var practice_speed := 1.0
var meter := Vector3(-1, 0, 0)
var target: Vector3
var radius: float
var attempts: int
var targets: int
var summary: String
var doubles := false
var division := Simulation.Lineup.Pair.OPEN
var mixed := false
var human_blue := false
var dual := false
var versus := false
var local_second := -1
var network_side := -1
var network_seat := -1
var active_seats := 0
var quality := ""
var call_id := -1
var call_action: StringName
var hitter := -1
var server_id := 0
var assigned := 1
var ally: Vector3
var rival: Vector3
var ally_pose: Pose
var rival_pose: Pose
var human: Vector3
var cpu: Vector3
var return_center := Vector3.INF
var return_landing := Vector3.ZERO
var return_opens := INF
var bird: Vector3
var impact := false
var point_contact: Vector3
var held_axis: Vector3
var skirt: Vector3
var attitude := Quaternion.IDENTITY
var velocity: Vector3
var near_pose := Pose.new()
var far_pose := Pose.new()
var fatigue_threshold: float
var totals: Array[Vector2i] = []
var score: Vector2i
var games: Vector2i
var game_number: int
var difficulty: int
var style: int
var format: Board.Format
var server: int
var receiver: int
var rally_practice: bool
var best_rally: int
var strokes: int
var speed: int
var actionable := false
var hint: String
var auto_shot: StringName
var short_service: float
var hit_window: float
var result: String
var history: Array[Vector2i] = []
var winner: int
var outcome: int
var live: bool
var swing_pending: bool
var return_queued := false
var jump_available := false
var jump_queued := false
var charging := false
var charge_key := ""
var charge := 0.0
# What a touch gesture will play if released now.
var stroke := ""
# Whether the touch stick is aiming instead of moving.
var steering := false
var aiming_serve := false
var flick_serve := false
var charge_ready := false
var charge_target := Vector3.INF
var clipped: bool
var ready: bool
var game_over: bool
var swapped: bool


## A single optional snapshot for developer inspection, outside the replay ring.
class SinglesPlan:
	var state: String
	var intent: String
	var tendency: String
	var shot: String
	var recovery := Vector3.INF
	var interception := Vector3.INF
	var target := Vector3.INF

	func capture(lineup: Simulation.Lineup) -> void:
		var ai := lineup.controllers[1]
		state = ai.singles.state
		intent = ai.singles.intent
		tendency = ai.singles.tendency
		shot = String(ai.planned_shot).capitalize()
		recovery = ai.recovery_target
		interception = ai.interception
		target = ai.singles.target


class DoublesPlan:
	var formations := PackedStringArray(["", ""])
	var roles := PackedStringArray(["", "", "", ""])
	var targets := PackedVector3Array()

	func capture(lineup: Simulation.Lineup) -> void:
		for team in 2:
			formations[team] = lineup.formation_name(team)
		targets.resize(4)
		for id in 4:
			roles[id] = lineup.role_name(id)
			targets[id] = lineup.cover_target(id)


func energy(seat: int) -> float:
	match seat:
		0:
			return near_pose.energy
		1:
			return far_pose.energy
		2:
			return ally_pose.energy
		_:
			return rival_pose.energy


func hint_side() -> int:
	return receiver if live and actionable else -1


## The end of a tick can be well past the racket on a fast return.
func display_bird() -> Vector3:
	return hitter_pose().contact if impact else bird


func hitter_pose() -> Pose:
	match hitter:
		2:
			return ally_pose
		3:
			return rival_pose
		1:
			return far_pose
	return near_pose


func receiver_position() -> Vector3:
	return position_of(assigned)


func position_of(id: int) -> Vector3:
	match id:
		2:
			return ally
		3:
			return rival
		1:
			return cpu
	return human


func capture(game: Simulation, message: String, local_seat := -1) -> void:
	# Ring slots and the idle frame are reused across matches and modes.
	competition = false
	drill = -1
	practice_speed = 1.0
	meter = Vector3(-1, 0, 0)
	target = Vector3.ZERO
	radius = 0.0
	attempts = 0
	targets = 0
	summary = ""
	network_side = -1
	network_seat = local_seat
	active_seats = 0
	quality = ""
	call_id = -1
	call_action = &""
	auto_shot = &""
	short_service = game.config.short_service
	hit_window = game.config.swing_window
	var board := game.board
	outcome = game.outcome
	live = not game.waiting and game.serve_remaining <= 0.0
	# The controller only fills a forecast on live, locally controlled shots.
	# Clear the last forecast when the replay buffer reuses this frame.
	jump_available = false
	jump_queued = false
	aiming_serve = false
	flick_serve = game.flicking()
	charging = false
	charge_key = ""
	charge = 0.0
	stroke = ""
	steering = false
	charge_ready = false
	charge_target = Vector3.INF
	clipped = game.clipped_tape
	ready = game.waiting and game.pause <= 0.0 and not board.game_over
	human = game.human
	cpu = game.cpu
	return_center = game.lineup.target.center
	return_landing = game.lineup.target.landing
	return_opens = game.lineup.target.opens
	bird = game.bird
	impact = false
	point_contact = game.point_contact
	held_axis = Vector3.ZERO
	skirt = game.landing.skirt if game.landing else Vector3.ZERO
	velocity = game.velocity
	server = game.server
	receiver = game.receiver
	local_second = game.local_second
	var focus := game.lineup.assigned if local_second >= 0 else receiver
	var observer := game.lineup.players[local_seat if local_seat >= 0 else focus]
	return_queued = (local_seat >= 0 or live) and observer.queue_age >= 0.0
	swing_pending = observer.swing != &"" and (local_seat >= 0 or game.feedback.is_empty())
	doubles = game.kind == Simulation.Kind.DOUBLES
	division = game.lineup.pair
	mixed = division in [Simulation.Lineup.Pair.MIXED_MAN, Simulation.Lineup.Pair.MIXED_WOMAN]
	human_blue = game.lineup.pair == Simulation.Lineup.Pair.MIXED_WOMAN
	versus = game.kind == Simulation.Kind.VERSUS
	server_id = game.server_id
	hitter = game.hitter
	assigned = game.lineup.assigned
	near_pose.sync(game.human_feet, ready and server_id == 0)
	far_pose.sync(game.cpu_feet, ready and server_id == 1)
	fatigue_threshold = game.config.fatigue_threshold
	if doubles:
		ally = game.lineup.players[2].position
		rival = game.lineup.players[3].position
		if not ally_pose:
			ally_pose = Pose.new()
			rival_pose = Pose.new()
		ally_pose.sync(game.lineup.players[2], ready and server_id == 2)
		rival_pose.sync(game.lineup.players[3], ready and server_id == 3)
		var poses: Array[Pose] = [near_pose, far_pose, ally_pose, rival_pose]
		for seat in 4:
			poses[seat].classic_model = Simulation.Lineup.Roster.classic_model(division, seat)
	_service_pose(game)
	if live:
		var feet := game.lineup.players[assigned]
		var ai := game.lineup.controllers[assigned]
		if feet.jump_pending or (not feet.human_controlled and ai and ai.wants_jump):
			var receiver_pose: Pose = [near_pose, far_pose, ally_pose, rival_pose][assigned]
			receiver_pose.takeoff_in = game.lineup.target.jump_wait(feet)
	format = board.format
	difficulty = game.difficulty
	style = game.style
	score = Vector2i(board.score[0], board.score[1])
	if totals != game.stats.totals:
		totals.assign(game.stats.totals)
	games = Vector2i(board.games[0], board.games[1])
	game_over = board.game_over
	game_number = board.history.size() + (0 if game_over else 1)
	winner = board.winner
	swapped = board.ends_swapped
	if history != board.history:
		history.assign(board.history)
	actionable = false
	hint = message
	result = game.feedback if game_over else ""
	rally_practice = board.rally_practice
	best_rally = game.best_rally
	strokes = game.strokes
	speed = roundi(game.launch_speed * 3.6)


func _service_pose(game: Simulation) -> void:
	var server_pose: Pose = [near_pose, far_pose, ally_pose, rival_pose][server_id]
	server_pose.short_serve = game.serve_short
	server_pose.flick_serve = game.serve_flick
	if ready or game.serve_remaining > 0.0:
		server_pose.serving = true
		server_pose.preparation = game.serve_progress()
		var held := game.service_point(game.config.low_serve_offset)
		var t := server_pose.preparation
		if ready or game.serve_short:
			bird = held
		else:
			# Move the held shuttle across, then release it for the underarm swing.
			var release := bird + Vector3.UP * 0.24
			bird = held.lerp(release, smoothstep(0, 0.45, t))
			bird.y -= 0.24 * pow(maxf(0.0, (t - 0.45) / 0.55), 2)
		held_axis = Vector3.UP.lerp(
			Vector3(0, 0.88, -0.48 if server == 0 else 0.48),
			1.0 if ready or game.serve_short else 1.0 - smoothstep(0, 0.45, t)
		)
