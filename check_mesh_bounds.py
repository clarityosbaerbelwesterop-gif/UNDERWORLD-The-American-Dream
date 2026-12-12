import bpy
import sys

def check_file(filepath, label):
    print(f"\n=== {label} ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    for obj in bpy.data.objects:
        if obj.type == 'MESH' and not obj.name.startswith("UCX"):
            print(f"Visible Mesh: {obj.name}")
            print(f"  Vertices: {len(obj.data.vertices)}")
            print(f"  Faces: {len(obj.data.polygons)}")
            # Calculate bounds
            coords = [obj.matrix_world @ v.co for v in obj.data.vertices]
            min_x = min(c.x for c in coords)
            max_x = max(c.x for c in coords)
            min_y = min(c.y for c in coords)
            max_y = max(c.y for c in coords)
            min_z = min(c.z for c in coords)
            max_z = max(c.z for c in coords)
            print(f"  Bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
            print(f"  Size: {max_x-min_x:.2f} x {max_y-min_y:.2f} x {max_z-min_z:.2f}")
        
        if obj.name.startswith("UCX") and obj.type == 'MESH':
            print(f"Collision Mesh: {obj.name}")
            print(f"  Vertices: {len(obj.data.vertices)}")
            print(f"  Faces: {len(obj.data.polygons)}")
            coords = [obj.matrix_world @ v.co for v in obj.data.vertices]
            min_x = min(c.x for c in coords)
            max_x = max(c.x for c in coords)
            min_y = min(c.y for c in coords)
            max_y = max(c.y for c in coords)
            min_z = min(c.z for c in coords)
            max_z = max(c.z for c in coords)
            print(f"  Bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
            print(f"  Size: {max_x-min_x:.2f} x {max_y-min_y:.2f} x {max_z-min_z:.2f}")

files = [
    ("Blender/Source/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.blend", "SM_LA_Bldg_Hangar"),
    ("Blender/Source/Environment/LA/SM_LA_PhoneBooth/SM_LA_PhoneBooth.blend", "SM_LA_PhoneBooth"),
    ("Blender/Source/Environment/LA/SM_LA_Awning/SM_LA_Awning.blend", "SM_LA_Awning"),
]

for filepath, label in files:
    check_file(filepath, label)
