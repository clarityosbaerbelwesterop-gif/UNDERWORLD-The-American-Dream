import bpy
import sys

def check_file(filepath, label):
    print(f"\n=== {label} ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    for obj in bpy.data.objects:
        print(f"Object: {obj.name}, Type: {obj.type}")
        if obj.type == 'MESH':
            print(f"  Mesh: {obj.data.name}, Vertices: {len(obj.data.vertices)}, Faces: {len(obj.data.polygons)}")
            # Check for UCX collision objects in children
            for child in obj.children:
                print(f"  Child: {child.name}, Type: {child.type}")
        if obj.name.startswith("UCX"):
            print(f"  COLLISION OBJECT: {obj.name}, Type: {obj.type}")
            if obj.type == 'MESH':
                print(f"    Collision Mesh: {obj.data.name}, Vertices: {len(obj.data.vertices)}, Faces: {len(obj.data.polygons)}")
        # Check children of root empty
        for child in obj.children:
            if child.name.startswith("UCX") and child.type == 'MESH':
                print(f"    COLLISION CHILD: {child.name}, Mesh: {child.data.name}, Vertices: {len(child.data.vertices)}, Faces: {len(child.data.polygons)}")

files = [
    ("Blender/Source/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.blend", "SM_LA_Bldg_Hangar"),
    ("Blender/Source/Environment/LA/SM_LA_PhoneBooth/SM_LA_PhoneBooth.blend", "SM_LA_PhoneBooth"),
    ("Blender/Source/Environment/LA/SM_LA_Awning/SM_LA_Awning.blend", "SM_LA_Awning"),
    ("Blender/Source/Environment/LA/SM_LA_Sign_Wall/SM_LA_Sign_Wall.blend", "SM_LA_Sign_Wall"),
    ("Blender/Source/Environment/LA/SM_LA_Sign_Projecting/SM_LA_Sign_Projecting.blend", "SM_LA_Sign_Projecting"),
    ("Blender/Source/Environment/LA/SM_LA_Hydrant/SM_LA_Hydrant.blend", "SM_LA_Hydrant"),
]

for filepath, label in files:
    check_file(filepath, label)
