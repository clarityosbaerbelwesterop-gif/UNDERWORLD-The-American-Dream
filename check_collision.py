import bpy
import sys

def check_file(filepath, label):
    print(f"\n=== {label} ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    for obj in bpy.data.objects:
        print(f"Object: {obj.name}, Type: {obj.type}")
        if obj.type == 'MESH':
            print(f"  Mesh: {obj.data.name}, Vertices: {len(obj.data.vertices)}")
        if obj.name.startswith("UCX"):
            print(f"  COLLISION OBJECT: {obj.name}, Type: {obj.type}")
            if obj.type == 'MESH':
                print(f"    Collision Mesh: {obj.data.name}, Vertices: {len(obj.data.vertices)}")
        # Check children
        for child in obj.children:
            print(f"  Child: {child.name}, Type: {child.type}")
            if child.name.startswith("UCX") and child.type == 'MESH':
                print(f"    COLLISION CHILD: {child.name}, Mesh: {child.data.name}, Vertices: {len(child.data.vertices)}")

files = [
    ("Blender/Source/Environment/LA/SM_LA_Bush/SM_LA_Bush.blend", "SM_LA_Bush"),
    ("Blender/Source/Environment/LA/SM_LA_Bldg_OfficeDowntown/SM_LA_Bldg_OfficeDowntown.blend", "SM_LA_Bldg_OfficeDowntown"),
    ("Blender/Source/Environment/LA/SM_LA_Fence_Chainlink/SM_LA_Fence_Chainlink.blend", "SM_LA_Fence_Chainlink"),
    ("Blender/Source/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.blend", "SM_LA_Bldg_Hangar"),
    ("Blender/Source/Environment/LA/SM_LA_Bldg_VillaCrestmont/SM_LA_Bldg_VillaCrestmont.blend", "SM_LA_Bldg_VillaCrestmont"),
    ("Blender/Source/Environment/LA/SM_LA_Bldg_Motel/SM_LA_Bldg_Motel.blend", "SM_LA_Bldg_Motel"),
    ("Blender/Source/Environment/LA/SM_LA_PhoneBooth/SM_LA_PhoneBooth.blend", "SM_LA_PhoneBooth"),
]

for filepath, label in files:
    check_file(filepath, label)
