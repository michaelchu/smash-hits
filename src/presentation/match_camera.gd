extends Camera3D

enum Angle { END, SIDELINE, OVERHEAD, TRACKING }
const LABELS := ["End court", "Sideline", "Overhead", "Tracking"]
const DESIGN_ASPECT := 1280.0 / 800.0
var angle := -1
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
			# Leave room above the far baseline for a high clear under the HUD.
			var end := -1.0 if guest else 1.0
			position = Vector3(0, 7.35, 13.45 * end)
			look_at(Vector3(0, 1.57, 1.98 * end))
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
		var degrees: float = [59.9, 62.0, 0.0, 44.0][angle]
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
