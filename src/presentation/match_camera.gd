extends Camera3D

enum Angle { END, SIDELINE, OVERHEAD, TRACKING }
const LABELS := ["End court", "Sideline", "Overhead", "Tracking"]
const Frame := preload("res://src/presentation/match_frame.gd")
const Flight := preload("res://src/simulation/flight.gd")
const END_FOV := 45.288
const DESIGN_ASPECT := 1280.0 / 800.0
var flight: Flight
var angle := -1
var _end_fov := END_FOV
var _lead_fov := END_FOV
var _forecast := Flight.State.new()
var _guest := false


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_view)
	select(Angle.END)


func select(next: int, guest := false) -> void:
	if next == angle and _guest == guest:
		return
	angle = next
	_guest = guest
	match angle:
		Angle.END:
			_end_fov = END_FOV
			_lead_fov = END_FOV
			position = Vector3(0, 9.716, -12.276 if guest else 12.276)
			rotation_degrees = Vector3(-37.921, 180 if guest else 0, 0)
		Angle.SIDELINE:
			position = Vector3(11.6, 4.8, 0)
			look_at(Vector3(0, 2.0, 0))
		Angle.OVERHEAD:
			position = Vector3(0, 13, 0)
			look_at(Vector3.ZERO, Vector3.LEFT)
	_fit_view()


func _fit_view() -> void:
	# Keep the original vertical span on wide screens and horizontal span on tall ones.
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		return
	var narrow := viewport_size.aspect() < DESIGN_ASPECT
	keep_aspect = KEEP_WIDTH if narrow else KEEP_HEIGHT
	if angle == Angle.OVERHEAD:
		set_orthogonal(10.6 * (DESIGN_ASPECT if narrow else 1.0), 0.05, 100.0)
	else:
		var degrees: float = [_end_fov, 62.0, 0.0, 44.0][angle]
		if narrow:
			# The end view has spare room beside the doubles lines on portrait phones.
			var span := DESIGN_ASPECT
			if angle == Angle.END:
				span = maxf(1.16, viewport_size.aspect())
			degrees = rad_to_deg(2.0 * atan(tan(deg_to_rad(degrees) / 2.0) * span))
		set_perspective(degrees, 0.05, 100.0)


func track(focus: Vector3) -> void:
	var elevation := maxf(1.38, 0.40 + focus.y * 0.71)
	position = Vector3(clampf(6.6 + focus.x, 5.3, 8.4), 2.75, 0.58 * focus.z)
	look_at(Vector3(focus.x, elevation, focus.z))


func follow(frame: Frame, delta: float, restore := false) -> void:
	if angle != Angle.END:
		return
	if restore and frame.end_fov > 0:
		_end_fov = frame.end_fov
		_lead_fov = frame.lead_fov if frame.lead_fov > 0 else frame.end_fov
	else:
		var depth := -frame.cpu.z if _guest else frame.human.z
		if frame.doubles:
			depth = maxf(depth, -frame.rival.z if _guest else frame.ally.z)
		var feet := Vector3(0, 0, -depth if _guest else depth)
		var foot_limit := lerpf(0.84, 0.83, smoothstep(6.7, 7.3, depth))
		var span := maxf(_span(frame.display_bird(), 0.78), _span(feet, foot_limit))
		var minimum := maxf(END_FOV, rad_to_deg(2.0 * atan(span)))
		var target := minimum
		if frame.live and frame.return_landing.z * position.z > 0:
			var landing := frame.return_landing
			landing.y = 0
			target = maxf(target, rad_to_deg(2.0 * atan(_span(landing, 0.84))))
		if frame.live and flight and frame.velocity.y > 0:
			# Look ahead on the rising arc only. Stop at the apex so the
			# forecast never follows the shuttle below the floor.
			_forecast.reset(frame.bird, frame.velocity)
			for i in 14:
				flight.advance(_forecast, 0.05)
				var local := to_local(_forecast.position)
				if local.y > 0:
					target = maxf(target, rad_to_deg(2.0 * atan(local.y / (-local.z * 0.87))))
				if _forecast.velocity.y <= 0:
					break
		# Two low-pass stages ease into the move and settle more slowly.
		# Keep a hard framing limit for unexpected contacts or fast recoveries.
		if delta <= 0:
			_lead_fov = minimum
			_end_fov = minimum
		else:
			var rate := 7.0 if target > _lead_fov else 3.1
			_lead_fov = lerpf(_lead_fov, target, 1 - exp(-rate * delta))
			_end_fov = maxf(minimum, lerpf(_end_fov, _lead_fov, 1 - exp(-rate * delta)))
		frame.end_fov = _end_fov
		frame.lead_fov = _lead_fov
	_fit_view()


func _span(point: Vector3, lower_limit: float) -> float:
	var local := to_local(point)
	var margin := 0.895 if local.y > 0 else lower_limit
	return absf(local.y) / (maxf(0.1, -local.z) * margin)
