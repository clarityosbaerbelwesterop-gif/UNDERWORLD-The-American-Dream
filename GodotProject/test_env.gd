extends SceneTree

func _ready():
    var env = Environment.new()
    print("env.background_mode = ", env.background_mode)
    for k in env.get_property_list():
        if "background" in k.name.lower():
            print(k)
    quit()