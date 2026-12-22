extends SceneTree


## Rasterize the project's vector icon at each scale expected by iconutil.
func _initialize() -> void:
	quit(1)
	var directory := OS.get_cmdline_user_args()[0]
	var svg := FileAccess.get_file_as_string("res://assets/icon.svg")
	var icon := Image.new()
	if icon.load_svg_from_string(svg) != OK or icon.get_width() != icon.get_height():
		return
	var width := float(icon.get_width())
	for size: int in [16, 32, 128, 256, 512]:
		for scale: int in [1, 2]:
			var name := "icon_%dx%d%s.png" % [size, size, "@2x" if scale == 2 else ""]
			if icon.load_svg_from_string(svg, size * scale / width) != OK:
				return
			if icon.save_png(directory.path_join(name)) != OK:
				return
	quit(0)
