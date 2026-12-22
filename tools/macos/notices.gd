extends SceneTree


## Keep the full license expressions and each component's file groupings.
## Several parts combine more than one license from the final section.
func _initialize() -> void:
	quit(1)
	var engine := Engine.get_license_text()
	var components := Engine.get_copyright_info()
	var licenses := Engine.get_license_info()
	if engine.is_empty() or components.is_empty() or licenses.is_empty():
		push_error("Godot did not provide its complete license metadata.")
		return
	var output := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if not output:
		return
	output.store_line("Godot Engine %s\n" % Engine.get_version_info().string)
	output.store_line(engine)
	output.store_line("\nComponent notices\n=================")
	for component: Dictionary in components:
		output.store_line("\n" + component.name)
		for part: Dictionary in component.parts:
			output.store_line("  Files\n    " + "\n    ".join(part.files))
			output.store_line("  Copyright\n    " + "\n    ".join(part.copyright))
			output.store_line("  License  " + part.license)
	output.store_line("\nLicense texts\n=============")
	var names := licenses.keys()
	names.sort()
	for name: String in names:
		output.store_line("\n" + name + "\n")
		output.store_line(licenses[name])
	output.flush()
	if output.get_error() == OK:
		quit(0)
