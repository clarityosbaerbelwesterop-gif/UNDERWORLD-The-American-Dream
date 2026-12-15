@tool
extends Node3D

@export var npc_name: String = ""
@export var output_path: String = ""

var camera: Camera3D
var viewport: Viewport
var frame_count: int = 0

func _ready():
    # Read from environment if not set in editor
    if npc_name.is_empty():
        npc_name = OS.get_environment("NPC_NAME")
    if output_path.is_empty():
        output_path = OS.get_environment("OUTPUT_PATH")
    
    if npc_name.is_empty() or output_path.is_empty():
        printerr("Usage: NPC_NAME=SK_NPC_XXX OUTPUT_PATH=/path/to/output.png godot --headless --path GodotProject --scene res://Scenes/Tools/NPC_Capture.tscn")
        get_tree().quit()
        return
    
    camera = get_node("Camera3D")
    
    # Load NPC GLB
    var glb_path = "res://Assets/Characters/%s/%s.glb" % [npc_name, npc_name]
    var loaded = ResourceLoader.load(glb_path, "PackedScene")
    if loaded == null:
        printerr("Failed to load GLB: %s" % glb_path)
        get_tree().quit()
        return
    
    var npc_instance = loaded.instantiate()
    npc_instance.name = npc_name
    add_child(npc_instance)
    
    # The viewport is the main viewport, we'll capture from it after a few frames
    viewport = get_viewport()

func _process(delta: float):
    frame_count += 1
    if frame_count >= 3:
        _capture_and_quit()

func _capture_and_quit():
    var texture = viewport.get_texture()
    var image = texture.get_image()
    
    if image.is_empty():
        printerr("Captured image is empty")
        get_tree().quit()
        return
    
    var err = image.save_png(output_path)
    if err != OK:
        printerr("Failed to save PNG: %s" % err)
        get_tree().quit()
        return
    
    print("Phase 8 capture saved: %s" % output_path)
    get_tree().quit()