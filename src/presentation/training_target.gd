extends MeshInstance3D


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in 60:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * segment / 60.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (segment + 1) / 60.0)
		shape.set_color(Color(1.0, 0.69, 0.16, 0.33))
		for vertex: Vector3 in [a, b, Vector3.ZERO]:
			shape.add_vertex(vertex)
		shape.set_color(Color(1.0, 0.84, 0.33, 1.0))
		for vertex: Vector3 in [
			a, b, b * 0.91, a * 0.91, a, b * 0.91, a * 0.16, b * 0.16, Vector3.ZERO
		]:
			shape.add_vertex(vertex)
	mesh = shape.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = material
	visible = false
