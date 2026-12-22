extends RefCounted

const MINT := Color("77ffcb")
const GOLD := Color("ffbd60")
const INK := Color("102237")


static func shape(
	parent: Node3D, pos: Vector3, size: Vector3, color: Color, rounded := false
) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	if rounded:
		item.mesh = SphereMesh.new()
	else:
		item.mesh = BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if color == Color.WHITE or color == MINT:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	item.material_override = mat
	parent.add_child(item)
	item.position = pos
	item.scale = size
	return item
