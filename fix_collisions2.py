import bpy
import bmesh
import sys

def fix_sign_wall_collision(filepath):
    """Create proper collision for sign wall"""
    print("\n=== Fixing SM_LA_Sign_Wall ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_objs = []
    root_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Wall_Mesh":
            visible_obj = obj
        if obj.name.startswith("UCX_SM_LA_Sign_Wall_"):
            collision_objs.append(obj)
        if obj.name == "SM_LA_Sign_Wall":
            root_obj = obj
    
    if not visible_obj or not root_obj:
        print("ERROR: Could not find objects")
        return False
    
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    print(f"Visible bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
    
    for obj in collision_objs:
        old_data = obj.data
        bpy.data.objects.remove(obj)
        if old_data.users == 1:
            bpy.data.meshes.remove(old_data)
    
    bm = bmesh.new()
    verts = []
    for x in (min_x, max_x):
        for y in (min_y, max_y):
            for z in (min_z, max_z):
                verts.append(bm.verts.new((x, y, z)))
    
    faces = [
        (verts[0], verts[1], verts[3], verts[2]),
        (verts[4], verts[5], verts[7], verts[6]),
        (verts[0], verts[1], verts[5], verts[4]),
        (verts[2], verts[3], verts[7], verts[6]),
        (verts[0], verts[2], verts[6], verts[4]),
        (verts[1], verts[3], verts[7], verts[5]),
    ]
    for f in faces:
        bm.faces.new(f)
    
    bmesh.ops.scale(bm, vec=(1.001, 1.001, 1.001), verts=bm.verts)
    
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_Sign_Wall_00-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    collision_obj = bpy.data.objects.new("UCX_SM_LA_Sign_Wall_00-convcolonly", new_collision_data)
    bpy.context.collection.objects.link(collision_obj)
    collision_obj.parent = root_obj
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices")
    
    bpy.ops.wm.save_mainfile()
    return True

def fix_sign_projecting_collision(filepath):
    """Create proper collision for sign projecting"""
    print("\n=== Fixing SM_LA_Sign_Projecting ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_objs = []
    root_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Projecting_Mesh":
            visible_obj = obj
        if obj.name.startswith("UCX_SM_LA_Sign_Projecting_"):
            collision_objs.append(obj)
        if obj.name == "SM_LA_Sign_Projecting":
            root_obj = obj
    
    if not visible_obj or not root_obj:
        print("ERROR: Could not find objects")
        return False
    
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    print(f"Visible bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
    
    for obj in collision_objs:
        old_data = obj.data
        bpy.data.objects.remove(obj)
        if old_data.users == 1:
            bpy.data.meshes.remove(old_data)
    
    bm = bmesh.new()
    verts = []
    for x in (min_x, max_x):
        for y in (min_y, max_y):
            for z in (min_z, max_z):
                verts.append(bm.verts.new((x, y, z)))
    
    faces = [
        (verts[0], verts[1], verts[3], verts[2]),
        (verts[4], verts[5], verts[7], verts[6]),
        (verts[0], verts[1], verts[5], verts[4]),
        (verts[2], verts[3], verts[7], verts[6]),
        (verts[0], verts[2], verts[6], verts[4]),
        (verts[1], verts[3], verts[7], verts[5]),
    ]
    for f in faces:
        bm.faces.new(f)
    
    bmesh.ops.scale(bm, vec=(1.001, 1.001, 1.001), verts=bm.verts)
    
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_Sign_Projecting_00-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    collision_obj = bpy.data.objects.new("UCX_SM_LA_Sign_Projecting_00-convcolonly", new_collision_data)
    bpy.context.collection.objects.link(collision_obj)
    collision_obj.parent = root_obj
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices")
    
    bpy.ops.wm.save_mainfile()
    return True

def fix_hydrant_collision(filepath):
    """Create proper collision for hydrant"""
    print("\n=== Fixing SM_LA_Hydrant ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Hydrant_Mesh":
            visible_obj = obj
        if obj.name == "UCX_SM_LA_Hydrant_00-convcolonly":
            collision_obj = obj
    
    if not visible_obj or not collision_obj:
        print("ERROR: Could not find objects")
        return False
    
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    print(f"Visible bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
    
    bm = bmesh.new()
    bm.from_mesh(visible_obj.data)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_Hydrant_00-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    old_data = collision_obj.data
    collision_obj.data = new_collision_data
    if old_data.users == 1:
        bpy.data.meshes.remove(old_data)
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices")
    
    bpy.ops.wm.save_mainfile()
    return True

fix_sign_wall_collision("Blender/Source/Environment/LA/SM_LA_Sign_Wall/SM_LA_Sign_Wall.blend")
fix_sign_projecting_collision("Blender/Source/Environment/LA/SM_LA_Sign_Projecting/SM_LA_Sign_Projecting.blend")
fix_hydrant_collision("Blender/Source/Environment/LA/SM_LA_Hydrant/SM_LA_Hydrant.blend")

print("\n=== Remaining fixes applied ===")
