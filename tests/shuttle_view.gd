extends RefCounted

const Shuttle := preload("res://src/presentation/shuttle.gd")


func run(check: Callable, root: Window) -> bool:
	var shuttle := Shuttle.new()
	root.add_child(shuttle)
	var cork := Vector3(-1.3, 1.6, 3.5)
	shuttle.sync(cork, Vector3.UP * 25.0, 1.0 / 60.0)
	check.call(shuttle.position == cork, "Cork follows the simulated contact point")
	check.call(absf(shuttle.basis.y.y) < 0.2, "Reversal flips through a sideways pose")
	for tick in 5:
		shuttle.sync(cork, Vector3.UP * 10.0, 1.0 / 60.0)
	check.call(-shuttle.basis.y.dot(Vector3.UP) > 0.998, "Nose settles in direction of travel")
	var direction := Vector3(-1, -2, 3).normalized()
	for tick in 12:
		shuttle.sync(cork, direction * 5.0, 1.0 / 120.0)
	check.call(-shuttle.basis.y.dot(direction) > 0.998, "Nose tracks a descending diagonal")
	shuttle.sync(cork, Vector3.ZERO, 1.0 / 60.0)
	check.call(shuttle.basis == Basis.IDENTITY, "Serve resets rotation")
	shuttle.free()
	return true
