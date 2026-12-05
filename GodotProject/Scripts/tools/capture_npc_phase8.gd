extends SceneTree
## T-ART-06 Phase 8 - NPC full-body capture under gameplay lighting
## NPC_NAME=SK_NPC_XXX OUTPUT_PATH=/abs/path.png godot --headless --path GodotProject --script res://Scripts/tools/capture_npc_phase8.gd

const SUN := preload("res://Scripts/game/sun_preset.gd")

func _initialize() -> void:
    var npc_name = OS.get_environment("NPC_NAME")
    var output_path = OS.get_environment("OUTPUT_PATH")
    
    if npc_name.is_empty() or output_path.is_empty():
        push_error("Usage: NPC_NAME=SK_NPC_XXX OUTPUT_PATH=/abs/path.png godot --headless --path GodotProject --script res://Scripts/tools/capture_npc_phase8.gd")
        quit(1)
        return
    
    _run(npc_name, output_path)

func frames(n: int) -> void:
    for i in n:
        await process_frame

func _run(npc_name: String, output_path: String) -> void:
    var stage := Node3D.new()
    root.add_child(stage)
    
    # Midday sun preset
    stage.add_child(SUN.make_sun("midday"))
    var we := WorldEnvironment.new()
    we.environment = (SUN.environment("midday") as Environment).duplicate()
    stage.add_child(we)
    
    # Ground plane
    var ground := MeshInstance3D.new()
    var pm := PlaneMesh.new()
    pm.size = Vector2(40, 40)
    ground.mesh = pm
    var gm := StandardMaterial3D.new()
    gm.albedo_color = Color(0.42, 0.41, 0.39)
    ground.material_override = gm
    stage.add_child(ground)
    
    # Load NPC
    var glb_path = "res://Assets/Characters/%s/%s.glb" % [npc_name, npc_name]
    var npc := (load(glb_path) as PackedScene).instantiate() as Node3D
    stage.add_child(npc)
    
    # Play idle animation
    var ap := _find(npc, "AnimationPlayer") as AnimationPlayer
    if ap != null and ap.has_animation("A_Humanoid_Idle"):
        ap.play("A_Humanoid_Idle")
    
    await frames(20)
    
    # Camera for full-body shot
    var cam := Camera3D.new()
    stage.add_child(cam)
    cam.make_current()
    cam.fov = 50
    cam.global_position = Vector3(2.5, 1.0, 2.5)
    cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
    
    await frames(8)
    
    # Capture
    root.get_viewport().get_texture().get_image().save_png(output_path)
    print("[NPC_PHASE8] ", output_path)
    quit(0)

func _find(n: Node, nm: String) -> Node:
    if n.name == nm:
        return n
    for c in n.get_children():
        var r := _find(c, nm)
        if r != null:
            return r
    return null