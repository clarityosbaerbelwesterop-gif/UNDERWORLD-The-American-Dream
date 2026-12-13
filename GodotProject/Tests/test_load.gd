extends SceneTree

func _initialize():
    var p = "res://Assets/Characters/SK_NPC_Marco/SK_NPC_Marco.glb"
    var ps = load(p) as PackedScene
    if ps == null:
        print("FAIL: load returned null")
    else:
        print("PASS: loaded scene")
    quit()