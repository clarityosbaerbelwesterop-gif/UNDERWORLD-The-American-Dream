import bpy
import bmesh
import sys

def fix_hangar_collision(filepath):
    """Create detailed collision for hangar matching visible geometry"""
    print("\n=== Fixing SM_LA_Bldg_Hangar ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    # Get visible mesh
    visible_obj = None
    collision_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Bldg_Hangar_Mesh":
            visible_obj = obj
        if obj.name == "UCX_SM_LA_Bldg_Hangar_00-convcolonly":
            collision_obj = obj
    
    if not visible_obj or not collision_obj:
        print("ERROR: Could not find objects")
        return False
    
    # Create a new collision mesh from the visible mesh (simplified)
    # Use convex hull of the visible mesh for better fit
    bm = bmesh.new()
    bm.from_mesh(visible_obj.data)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    
    # Create new collision mesh
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_Bldg_Hangar_00-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    # Update collision object
    old_data = collision_obj.data
    collision_obj.data = new_collision_data
    if old_data.users == 1:
        bpy.data.meshes.remove(old_data)
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices, {len(new_collision_data.polygons)} faces")
    
    # Save
    bpy.ops.wm.save_mainfile()
    return True

def fix_phonebooth_collision(filepath):
    """Fix phonebooth collision Y bounds"""
    print("\n=== Fixing SM_LA_PhoneBooth ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_PhoneBooth_Mesh":
            visible_obj = obj
        if obj.name == "UCX_SM_LA_PhoneBooth_00-convcolonly":
            collision_obj = obj
    
    if not visible_obj or not collision_obj:
        print("ERROR: Could not find objects")
        return False
    
    # Get visible bounds
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    
    # Recreate collision as box matching visible bounds exactly
    bm = bmesh.new()
    # Create box matching visible bounds
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    # Add 8 corners
    verts = []
    for x in (min_x, max_x):
        for y in (min_y, max_y):
            for z in (min_z, max_z):
                verts.append(bm.verts.new((x, y, z)))
    
    # Create faces
    faces = [
        (verts[0], verts[1], verts[3], verts[2]),  # -X
        (verts[4], verts[5], verts[7], verts[6]),  # +X
        (verts[0], verts[1], verts[5], verts[4]),  # -Y
        (verts[2], verts[3], verts[7], verts[6]),  # +Y
        (verts[0], verts[2], verts[6], verts[4]),  # -Z
        (verts[1], verts[3], verts[7], verts[5]),  # +Z
    ]
    for f in faces:
        bm.faces.new(f)
    
    bmesh.ops.scale(bm, vec=(1.001, 1.001, 1.001), verts=bm.verts)  # Slightly larger
    
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_PhoneBooth_00-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    old_data = collision_obj.data
    collision_obj.data = new_collision_data
    if old_data.users == 1:
        bpy.data.meshes.remove(old_data)
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices, bounds Y({min_y:.3f}, {max_y:.3f})")
    
    bpy.ops.wm.save_mainfile()
    return True

def fix_awning_collision(filepath):
    """Fix awning collision Z position"""
    print("\n=== Fixing SM_LA_Awning ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Awning_Mesh":
            visible_obj = obj
        if obj.name == "UCX_SM_LA_Awning-convcolonly":
            collision_obj = obj
    
    if not visible_obj or not collision_obj:
        print("ERROR: Could not find objects")
        return False
    
    # Get visible bounds
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    print(f"Visible bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
    
    # Recreate collision as box matching visible bounds exactly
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
    
    new_collision_data = bpy.data.meshes.new("UCX_SM_LA_Awning-convcolonly")
    bm.to_mesh(new_collision_data)
    bm.free()
    
    old_data = collision_obj.data
    collision_obj.data = new_collision_data
    if old_data.users == 1:
        bpy.data.meshes.remove(old_data)
    
    print(f"New collision: {len(new_collision_data.vertices)} vertices, bounds Z({min_z:.3f}, {max_z:.3f})")
    
    bpy.ops.wm.save_mainfile()
    return True

def fix_sign_wall_collision(filepath):
    """Create proper collision for sign wall"""
    print("\n=== Fixing SM_LA_Sign_Wall ===")
    bpy.ops.wm.open_mainfile(filepath=filepath)
    
    visible_obj = None
    collision_objs = []
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Wall_Mesh":
            visible_obj = obj
        if obj.name.startswith("UCX_SM_LA_Sign_Wall_"):
            collision_objs.append(obj)
    
    if not visible_obj:
        print("ERROR: Could not find visible mesh")
        return False
    
    # Get visible bounds
    coords = [visible_obj.matrix_world @ v.co for v in visible_obj.data.vertices]
    min_x = min(c.x for c in coords)
    max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords)
    max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords)
    max_z = max(c.z for c in coords)
    
    print(f"Visible bounds: X({min_x:.2f}, {max_x:.2f}) Y({min_y:.2f}, {max_y:.2f}) Z({min_z:.2f}, {max_z:.2f})")
    
    # Remove old collision objects
    for obj in collision_objs:
        old_data = obj.data
        bpy.data.objects.remove(obj)
        if old_data.users == 1:
            bpy.data.meshes.remove(old_data)
    
    # Create single collision box matching visible bounds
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
    
    # Create new collision object as child of root
    root_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Wall":
            root_obj = obj
            break
    
    collision_obj = bpy.data.objects.new("UCX_SM_LA_Sign_Wall_00-convcolonly", new_collision_data)
    root_obj.collection.objects.link(collision_obj)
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
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Projecting_Mesh":
            visible_obj = obj
        if obj.name.startswith("UCX_SM_LA_Sign_Projecting_"):
            collision_objs.append(obj)
    
    if not visible_obj:
        print("ERROR: Could not find visible mesh")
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
    
    root_obj = None
    for obj in bpy.data.objects:
        if obj.name == "SM_LA_Sign_Projecting":
            root_obj = obj
            break
    
    collision_obj = bpy.data.objects.new("UCX_SM_LA_Sign_Projecting_00-convcolonly", new_collision_data)
    root_obj.collection.objects.link(collision_obj)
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
    
    # Create convex hull from visible mesh for better fit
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

# Run all fixes
fix_hangar_collision("Blender/Source/Environment/LA/SM_LA_Bldg_Hangar/SM_LA_Bldg_Hangar.blend")
fix_phonebooth_collision("Blender/Source/Environment/LA/SM_LA_PhoneBooth/SM_LA_PhoneBooth.blend")
fix_awning_collision("Blender/Source/Environment/LA/SM_LA_Awning/SM_LA_Awning.blend")
fix_sign_wall_collision("Blender/Source/Environment/LA/SM_LA_Sign_Wall/SM_LA_Sign_Wall.blend")
fix_sign_projecting_collision("Blender/Source/Environment/LA/SM_LA_Sign_Projecting/SM_LA_Sign_Projecting.blend")
fix_hydrant_collision("Blender/Source/Environment/LA/SM_LA_Hydrant/SM_LA_Hydrant.blend")

print("\n=== All fixes applied ===")
