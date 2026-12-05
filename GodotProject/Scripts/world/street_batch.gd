# UNDERWORLD - a MultiMesh of one street piece, rebuilt from saved transforms at load time
# (T-OW-01). Headless builds cannot author MultiMesh buffers (the dummy RenderingServer returns
# an empty buffer, the saved .tscn had instance_count but no transforms), so the builder stores
# the transforms (12 floats each, basis columns + origin) and this node fills the MultiMesh.
extends MultiMeshInstance3D

@export var batch_mesh: Mesh
@export var xforms: PackedFloat32Array

func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = batch_mesh
	var n := xforms.size() / 12
	mm.instance_count = n
	for i in n:
		var o := i * 12
		var b := Basis(Vector3(xforms[o], xforms[o + 1], xforms[o + 2]), Vector3(xforms[o + 3], xforms[o + 4], xforms[o + 5]),
			Vector3(xforms[o + 6], xforms[o + 7], xforms[o + 8]))
		mm.set_instance_transform(i, Transform3D(b, Vector3(xforms[o + 9], xforms[o + 10], xforms[o + 11])))
	multimesh = mm

func instance_count() -> int:
	return xforms.size() / 12
