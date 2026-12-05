import bpy

# Import glTF
bpy.ops.import_scene.gltf(filepath='Assets/Characters/Shared/A_Humanoid_Locomotion.glb')
for act in bpy.data.actions:
    print(f'{act.name}: frames={act.frame_range[1]-act.frame_range[0]}, loop={act.use_cyclic}')
