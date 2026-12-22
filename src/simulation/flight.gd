extends RefCounted

## Free flight in still air. The simulation and the launch solver use the same
## equations. No controls, collision geometry or scene nodes are involved here.
const Config := preload("res://src/simulation/config.gd")
const AIM_TOLERANCE := 0.0001
const SOLVE_ITERATIONS := 16
# Guard editor mistakes (such as milliseconds entered in a seconds field).
const MIN_SHOT_SECONDS := 0.01
const MAX_SHOT_SECONDS := 4.0


class State:
	var position: Vector3
	var velocity: Vector3

	func reset(origin: Vector3, initial_velocity: Vector3) -> void:
		position = origin
		velocity = initial_velocity


var config: Config


func _init(settings: Config) -> void:
	config = settings


func acceleration(v: Vector3) -> Vector3:
	return Vector3.DOWN * config.gravity - v * (v.length() / config.aerodynamic_length)


func advance(state: State, seconds: float) -> void:
	# Bound the distance per integration step when drag is strongest just
	# after impact. The time limit also bounds error around the apex.
	if not is_finite(seconds) or config.aerodynamic_length <= 0.0:
		return
	while seconds > 0.0:
		var speed := state.velocity.length()
		var dt := minf(seconds, 1.0 / 30.0)
		if speed * dt > 0.12 * config.aerodynamic_length:
			dt = 0.12 * config.aerodynamic_length / speed
		_rk4(state, dt)
		seconds -= dt


func _rk4(state: State, dt: float) -> void:
	var v1 := state.velocity
	var a1 := acceleration(v1)
	var v2 := v1 + a1 * (0.5 * dt)
	var a2 := acceleration(v2)
	var v3 := v1 + a2 * (0.5 * dt)
	var a3 := acceleration(v3)
	var v4 := v1 + a3 * dt
	var a4 := acceleration(v4)
	state.position += (v1 + 2.0 * (v2 + v3) + v4) * (dt / 6.0)
	state.velocity += (a1 + 2.0 * (a2 + a3) + a4) * (dt / 6.0)


func launch(origin: Vector3, target: Vector3, duration: float) -> Vector3:
	# Solve in displacement space. Without gravity the distance travelled
	# is L log(1 + speed * duration / L), so that part inverts directly.
	# Correct for gravity by feeding the simulated endpoint error back in.
	if not is_finite(duration) or duration < MIN_SHOT_SECONDS or duration > MAX_SHOT_SECONDS:
		return Vector3.ZERO
	var length := config.aerodynamic_length
	var offset := target - origin
	var aim := offset + Vector3.UP * (config.gravity * duration * duration / 3.0)
	var trial := State.new()
	for iteration in SOLVE_ITERATIONS:
		# Stay in the court-scale regime even if a resource was misconfigured.
		if not aim.is_finite() or length <= 0.0 or aim.length() > 10.0 * length:
			return Vector3.ZERO
		var speed := length * (exp(aim.length() / length) - 1.0) / duration
		var launch_velocity := aim.normalized() * speed
		trial.reset(Vector3.ZERO, launch_velocity)
		advance(trial, duration)
		var error := offset - trial.position
		if error.length() <= AIM_TOLERANCE:
			return launch_velocity
		aim += error
	# No solution within tolerance. Let the shuttle fall on the striker's side.
	return Vector3.ZERO
