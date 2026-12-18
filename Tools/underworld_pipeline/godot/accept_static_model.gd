extends SceneTree
## Acceptance for a textured, collidable static GLB in an already imported Godot project.
## -- res://asset.glb ExactRequiredMaterial [AdditionalRequiredMaterial ...]
var failures := 0

func reject(reason: String) -> void:
    failures += 1
    print("[MODEL][FAIL] ", reason)

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() < 2 or not args[0].begins_with("res://") or not args[0].ends_with(".glb"):
        reject("Usage: -- res://asset.glb RequiredMaterial [AdditionalMaterial ...]")
        quit(2)
        return
    var packed := ResourceLoader.load(args[0], "PackedScene") as PackedScene
    if packed == null:
        reject("Not an imported PackedScene: " + args[0])
        quit(1)
        return
    var asset := packed.instantiate()
    var seen := {}
    var mesh_count := 0
    var collisions := 0
    for node in asset.find_children("*", "", true, false) + [asset]:
        if node is MeshInstance3D and node.mesh != null and locally_visible(node):
            var size: Vector3 = node.get_aabb().size
            if not size.is_finite() or size.length_squared() <= 0.0:
                reject("Empty or invalid mesh bounds: " + str(node.name))
            mesh_count += 1
            for index in node.mesh.get_surface_count():
                var material := node.get_active_material(index) as BaseMaterial3D
                if material == null or not material.resource_name in args.slice(1):
                    continue
                seen[material.resource_name] = true
                var label := "%s surface %d (%s)" % [node.name, index, material.resource_name]
                if not valid_texture(material.albedo_texture):
                    reject(label + ": missing albedo texture")
                if not material.normal_enabled or not valid_texture(material.normal_texture):
                    reject(label + ": missing or disabled normal texture")
                if not packed_orm_valid(material):
                    reject(label + ": missing or incorrectly packed ORM texture (AO/R, roughness/G, metallic/B)")
        elif node is CollisionShape3D and node.get_parent() is StaticBody3D and not node.disabled:
            var shape: Shape3D = node.shape
            if (shape is ConvexPolygonShape3D and shape.points.size() >= 4
                    or shape is ConcavePolygonShape3D and shape.get_faces().size() >= 3
                    or shape is BoxShape3D and shape.size.is_finite()
                    and minf(shape.size.x, minf(shape.size.y, shape.size.z)) > 0.0):
                collisions += 1
    if mesh_count == 0:
        reject("No visible imported mesh")
    if collisions == 0:
        reject("No enabled static collision with usable geometry")
    for required in args.slice(1):
        if not seen.has(required):
            reject("Required material absent from visible surfaces: " + required)
    asset.free()
    if failures == 0:
        print("[MODEL][PASS] ", args[0], " meshes=", mesh_count, " collision_shapes=", collisions,
            " verified_materials=", seen.size())
    quit(1 if failures else 0)

func valid_texture(texture: Texture2D) -> bool:
    return texture != null and texture.get_width() > 0 and texture.get_height() > 0

func locally_visible(node: Node) -> bool:
    var cursor := node
    while cursor != null:
        if cursor is Node3D and not cursor.visible:
            return false
        cursor = cursor.get_parent()
    return true

func packed_orm_valid(material: BaseMaterial3D) -> bool:
    if material is ORMMaterial3D:
        return material.ao_enabled and valid_texture(material.orm_texture)
    return (material.ao_enabled and valid_texture(material.ao_texture)
        and material.ao_texture == material.roughness_texture
        and material.ao_texture == material.metallic_texture
        and material.ao_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_RED
        and material.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN
        and material.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_BLUE)
