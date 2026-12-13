extends SceneTree

func _initialize():
    test_pose()

func test_pose():
    var sk = Skeleton3D.new()
    sk.name = "TestSkeleton"
    get_tree().get_root().add_child(sk)
    
    var hip = sk.add_bone("Hips")
    var head = sk.add_bone("Head")
    sk.bone_set_parent(head, hip)
    
    var hips_pose = Transform3D.IDENTITY.translated(Vector3(0, 1, 0))
    sk.bone_set_rest(hip, hips_pose)
    sk.bone_set_pose(hip, hips_pose)
    
    var head_pose = hips_pose.translated(Vector3(0, 0.15, 0))
    sk.bone_set_rest(head, head_pose)
    sk.bone_set_pose(head, head_pose)
    
    var initial = sk.get_bone_pose(head)
    print("Initial basis x: ", initial.basis.x)
    
    # Apply rotation
    var rot = Quaternion(Vector3.RIGHT, 0.25)
    var new_basis = (Basis(rot) * initial.basis).orthonormalized()
    var new_pose = Transform3D(new_basis, initial.origin)
    sk.bone_set_pose(head, new_pose)
    
    var after = sk.get_bone_pose(head)
    print("After basis x: ", after.basis.x)
    var diff = initial.basis.x.distance_to(after.basis.x)
    print("Basis diff: ", diff)
    quit(0)
