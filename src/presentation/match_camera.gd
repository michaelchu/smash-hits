extends Camera3D

enum Angle { END, SIDELINE, OVERHEAD, TRACKING }
const LABELS := ["End court", "Sideline", "Overhead", "Tracking"]
var angle := -1
var _guest := false


func _ready() -> void:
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
			set_perspective(59.9, 0.05, 100.0)
		Angle.SIDELINE:
			position = Vector3(11.6, 4.8, 0)
			look_at(Vector3(0, 2.0, 0))
			set_perspective(62.0, 0.05, 100.0)
		Angle.OVERHEAD:
			position = Vector3(0, 13, 0)
			look_at(Vector3.ZERO, Vector3.LEFT)
			set_orthogonal(10.6, 0.05, 100.0)
		Angle.TRACKING:
			set_perspective(44.0, 0.05, 100.0)


func track(focus: Vector3) -> void:
	var elevation := maxf(1.38, 0.40 + focus.y * 0.71)
	position = Vector3(clampf(6.6 + focus.x, 5.3, 8.4), 2.75, 0.58 * focus.z)
	look_at(Vector3(focus.x, elevation, focus.z))
