#!/usr/bin/env python3
"""
Create SM_LA_Container.blend - 20ft shipping container for LA harbor zone.
Budget: Environment (10k tris), LODs required, collision required.
Dimensions: 20ft = 6.06m x 2.44m x 2.59m (L x W x H)
Grid: 2m snap (6m x 2.5m x 2.5m approx)
Origin at bottom center (feet level, z=0).
"""
import bpy
import bmesh
import math
from mathutils import Vector

def clear_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    for mesh in bpy.data.meshes:
        bpy.data.meshes.remove(mesh)
    for mat in bpy.data.materials:
        bpy.data.materials.remove(mat)

def create_material(name, base_color, roughness=0.7, metallic=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (*base_color, 1.0)
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Metallic'].default_value = metallic
    
    output = nodes.new('ShaderNodeOutputMaterial')
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def build_container_geometry(bm, length=6.06, width=2.44, height=2.59, wall_thickness=0.03):
    """Build a watertight container mesh using bmesh. Origin at bottom center (z=0)."""
    half_l = length / 2
    half_w = width / 2
    # Origin at bottom, so z goes from 0 to height
    t = wall_thickness
    cp_size = 0.1  # corner post size
    
    # We'll build the container as a hollow box with proper wall thickness
    # Using 8 corner posts + wall panels between them
    
    # Z coordinates: bottom = 0, top = height
    z_bot = 0.0
    z_top = height
    
    # X coordinates
    x_left = -half_l
    x_right = half_l
    x_left_inner = -half_l + cp_size
    x_right_inner = half_l - cp_size
    x_left_wall = -half_l + t
    x_right_wall = half_l - t
    
    # Y coordinates
    y_front = -half_w
    y_back = half_w
    y_front_inner = -half_w + cp_size
    y_back_inner = half_w - cp_size
    y_front_wall = -half_w + t
    y_back_wall = half_w - t
    
    # Door dimensions
    door_w = 2.3
    door_h = 2.3
    door_half_w = door_w / 2
    door_left = -door_half_w
    door_right = door_half_w
    door_top = door_h
    
    # ===== CORNER POSTS (8 corners) =====
    # Each corner post is a box: cp_size x cp_size x height
    corners = []
    for cx, cy in [(x_left, y_front), (x_right, y_front), (x_right, y_back), (x_left, y_back)]:
        # Bottom face
        v1 = bm.verts.new((cx - cp_size/2, cy - cp_size/2, z_bot))
        v2 = bm.verts.new((cx + cp_size/2, cy - cp_size/2, z_bot))
        v3 = bm.verts.new((cx + cp_size/2, cy + cp_size/2, z_bot))
        v4 = bm.verts.new((cx - cp_size/2, cy + cp_size/2, z_bot))
        # Top face
        v5 = bm.verts.new((cx - cp_size/2, cy - cp_size/2, z_top))
        v6 = bm.verts.new((cx + cp_size/2, cy - cp_size/2, z_top))
        v7 = bm.verts.new((cx + cp_size/2, cy + cp_size/2, z_top))
        v8 = bm.verts.new((cx - cp_size/2, cy + cp_size/2, z_top))
        corners.append((v1, v2, v3, v4, v5, v6, v7, v8))
    
    # Corner post faces
    for cp in corners:
        v1, v2, v3, v4, v5, v6, v7, v8 = cp
        # Bottom
        bm.faces.new([v1, v2, v3, v4])
        # Top
        bm.faces.new([v5, v8, v7, v6])
        # Sides (outward facing)
        bm.faces.new([v1, v4, v8, v5])  # -X or -Y side
        bm.faces.new([v2, v1, v5, v6])  # -Y or +X side
        bm.faces.new([v3, v2, v6, v7])  # +X or +Y side
        bm.faces.new([v4, v3, v7, v8])  # +Y or -X side
    
    # ===== FLOOR PANEL (inside corner posts) =====
    floor_verts = [
        bm.verts.new((x_left + cp_size/2, y_front + cp_size/2, z_bot)),
        bm.verts.new((x_right - cp_size/2, y_front + cp_size/2, z_bot)),
        bm.verts.new((x_right - cp_size/2, y_back - cp_size/2, z_bot)),
        bm.verts.new((x_left + cp_size/2, y_back - cp_size/2, z_bot)),
    ]
    bm.faces.new(floor_verts)  # Normal points down (will fix)
    
    # ===== ROOF PANEL (inside corner posts) =====
    roof_verts = [
        bm.verts.new((x_left + cp_size/2, y_front + cp_size/2, z_top)),
        bm.verts.new((x_left + cp_size/2, y_back - cp_size/2, z_top)),
        bm.verts.new((x_right - cp_size/2, y_back - cp_size/2, z_top)),
        bm.verts.new((x_right - cp_size/2, y_front + cp_size/2, z_top)),
    ]
    bm.faces.new(roof_verts)
    
    # ===== FRONT WALL (negative Y) - with door opening =====
    # Left of door
    v1 = bm.verts.new((x_left + cp_size/2, y_front_wall, z_bot))
    v2 = bm.verts.new((door_left, y_front_wall, z_bot))
    v3 = bm.verts.new((door_left, y_front_wall, z_top))
    v4 = bm.verts.new((x_left + cp_size/2, y_front_wall, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # Right of door
    v1 = bm.verts.new((door_right, y_front_wall, z_bot))
    v2 = bm.verts.new((x_right - cp_size/2, y_front_wall, z_bot))
    v3 = bm.verts.new((x_right - cp_size/2, y_front_wall, z_top))
    v4 = bm.verts.new((door_right, y_front_wall, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # Above door
    v1 = bm.verts.new((door_left, y_front_wall, door_top))
    v2 = bm.verts.new((door_right, y_front_wall, door_top))
    v3 = bm.verts.new((door_right, y_front_wall, z_top))
    v4 = bm.verts.new((door_left, y_front_wall, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # ===== BACK WALL (positive Y) - solid =====
    v1 = bm.verts.new((x_left + cp_size/2, y_back_wall, z_bot))
    v2 = bm.verts.new((x_left + cp_size/2, y_back_wall, z_top))
    v3 = bm.verts.new((x_right - cp_size/2, y_back_wall, z_top))
    v4 = bm.verts.new((x_right - cp_size/2, y_back_wall, z_bot))
    bm.faces.new([v1, v2, v3, v4])
    
    # ===== LEFT WALL (negative X) - solid =====
    v1 = bm.verts.new((x_left_wall, y_front + cp_size/2, z_bot))
    v2 = bm.verts.new((x_left_wall, y_front + cp_size/2, z_top))
    v3 = bm.verts.new((x_left_wall, y_back - cp_size/2, z_top))
    v4 = bm.verts.new((x_left_wall, y_back - cp_size/2, z_bot))
    bm.faces.new([v1, v2, v3, v4])
    
    # ===== RIGHT WALL (positive X) - solid =====
    v1 = bm.verts.new((x_right_wall, y_front + cp_size/2, z_bot))
    v2 = bm.verts.new((x_right_wall, y_back - cp_size/2, z_bot))
    v3 = bm.verts.new((x_right_wall, y_back - cp_size/2, z_top))
    v4 = bm.verts.new((x_right_wall, y_front + cp_size/2, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # ===== DOOR FRAME (adds thickness to door opening) =====
    frame_t = 0.05  # frame thickness
    
    # Bottom frame
    v1 = bm.verts.new((door_left, y_front, z_bot))
    v2 = bm.verts.new((door_right, y_front, z_bot))
    v3 = bm.verts.new((door_right, y_front_wall, z_bot))
    v4 = bm.verts.new((door_left, y_front_wall, z_bot))
    bm.faces.new([v1, v2, v3, v4])
    
    # Left frame
    v1 = bm.verts.new((door_left, y_front, z_bot))
    v2 = bm.verts.new((door_left, y_front_wall, z_bot))
    v3 = bm.verts.new((door_left, y_front_wall, z_top))
    v4 = bm.verts.new((door_left, y_front, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # Right frame
    v1 = bm.verts.new((door_right, y_front_wall, z_bot))
    v2 = bm.verts.new((door_right, y_front, z_bot))
    v3 = bm.verts.new((door_right, y_front, z_top))
    v4 = bm.verts.new((door_right, y_front_wall, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # Top frame
    v1 = bm.verts.new((door_left, y_front, z_top))
    v2 = bm.verts.new((door_right, y_front, z_top))
    v3 = bm.verts.new((door_right, y_front_wall, z_top))
    v4 = bm.verts.new((door_left, y_front_wall, z_top))
    bm.faces.new([v1, v2, v3, v4])
    
    # ===== FORKLIFT POCKETS (bottom of side walls) =====
    pocket_w = 0.3
    pocket_h = 0.15
    pocket_d = 0.4
    pocket_spacing = 1.5
    
    for side_mult, side_x, side_x_wall in [(-1, x_left, x_left_wall), (1, x_right, x_right_wall)]:
        for px_mult in [-1, 1]:
            px = px_mult * pocket_spacing / 2
            # Pocket opening on side wall (bottom)
            v1 = bm.verts.new((side_x_wall, px - pocket_w/2, z_bot))
            v2 = bm.verts.new((side_x_wall, px + pocket_w/2, z_bot))
            v3 = bm.verts.new((side_x_wall, px + pocket_w/2, pocket_h))
            v4 = bm.verts.new((side_x_wall, px - pocket_w/2, pocket_h))
            bm.faces.new([v1, v2, v3, v4])
            
            # Pocket depth faces (inside)
            v1 = bm.verts.new((side_x_wall, px - pocket_w/2, z_bot))
            v2 = bm.verts.new((side_x_wall + side_mult * pocket_d, px - pocket_w/2, z_bot))
            v3 = bm.verts.new((side_x_wall + side_mult * pocket_d, px - pocket_w/2, pocket_h))
            v4 = bm.verts.new((side_x_wall, px - pocket_w/2, pocket_h))
            bm.faces.new([v1, v2, v3, v4])
            
            v1 = bm.verts.new((side_x_wall, px + pocket_w/2, pocket_h))
            v2 = bm.verts.new((side_x_wall, px + pocket_w/2, z_bot))
            v3 = bm.verts.new((side_x_wall + side_mult * pocket_d, px + pocket_w/2, z_bot))
            v4 = bm.verts.new((side_x_wall + side_mult * pocket_d, px + pocket_w/2, pocket_h))
            bm.faces.new([v1, v2, v3, v4])
            
            # Pocket bottom
            v1 = bm.verts.new((side_x_wall, px - pocket_w/2, pocket_h))
            v2 = bm.verts.new((side_x_wall + side_mult * pocket_d, px - pocket_w/2, pocket_h))
            v3 = bm.verts.new((side_x_wall + side_mult * pocket_d, px + pocket_w/2, pocket_h))
            v4 = bm.verts.new((side_x_wall, px + pocket_w/2, pocket_h))
            bm.faces.new([v1, v2, v3, v4])

def assign_materials(mesh):
    """Assign material indices to faces based on position."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    
    for f in bm.faces:
        center = f.calc_center_median()
        z = center.z
        
        if z < 0.2:  # Floor (near bottom)
            f.material_index = 3
        else:
            f.material_index = 0  # Paint for walls/roof/corners/frames
    
    bm.to_mesh(mesh)
    bm.free()

def setup_uvs(mesh):
    """Setup basic UV unwrapping for container."""
    obj = bpy.data.objects.new("TempUV", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=66, island_margin=0.02, area_weight=0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    
    bpy.data.objects.remove(obj)

def create_lod_mesh(source_mesh, ratio, name):
    """Create LOD mesh by decimating using bmesh."""
    obj = bpy.data.objects.new(name + "_temp", source_mesh.copy())
    bpy.context.collection.objects.link(obj)
    
    mod = obj.modifiers.new(name="Decimate", type='DECIMATE')
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    eval_mesh = eval_obj.to_mesh()
    
    new_mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bm.from_mesh(eval_mesh)
    # Remove loose geometry
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if len(v.link_edges) == 0], context='VERTS')
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if len(e.link_faces) == 0], context='EDGES')
    bm.to_mesh(new_mesh)
    bm.free()
    
    eval_obj.to_mesh_clear()
    bpy.data.objects.remove(obj)
    return new_mesh

def create_collision_mesh():
    """Create simple convex collision mesh (box)."""
    bm = bmesh.new()
    half_l = 6.06 / 2
    half_w = 2.44 / 2
    half_h = 2.59 / 2
    # Origin at bottom center, so z from 0 to height
    z_bot = 0.0
    z_top = 2.59
    
    verts = [
        bm.verts.new((-half_l, -half_w, z_bot)),
        bm.verts.new((half_l, -half_w, z_bot)),
        bm.verts.new((half_l, half_w, z_bot)),
        bm.verts.new((-half_l, half_w, z_bot)),
        bm.verts.new((-half_l, -half_w, z_top)),
        bm.verts.new((half_l, -half_w, z_top)),
        bm.verts.new((half_l, half_w, z_top)),
        bm.verts.new((-half_l, half_w, z_top)),
    ]
    
    faces = [
        (0, 1, 2, 3),  # bottom
        (4, 7, 6, 5),  # top
        (0, 4, 5, 1),  # front
        (1, 5, 6, 2),  # right
        (2, 6, 7, 3),  # back
        (3, 7, 4, 0),  # left
    ]
    
    for f_indices in faces:
        try:
            bm.faces.new([verts[i] for i in f_indices])
        except ValueError:
            pass
    
    bm.normal_update()
    mesh_coll = bpy.data.meshes.new("UCX_SM_LA_Container_00-convcolonly")
    bm.to_mesh(mesh_coll)
    bm.free()
    return mesh_coll

def main():
    clear_scene()
    
    # Create materials (indices: 0=paint, 1=rust, 2=metal, 3=floor)
    mat_paint = create_material("M_LA_Container_Paint", (0.35, 0.38, 0.42), roughness=0.8, metallic=0.0)
    mat_rust = create_material("M_LA_Container_Rust", (0.45, 0.25, 0.15), roughness=0.9, metallic=0.1)
    mat_metal = create_material("M_LA_Container_Metal", (0.4, 0.4, 0.42), roughness=0.5, metallic=0.8)
    mat_floor = create_material("M_LA_Container_Floor", (0.2, 0.18, 0.15), roughness=0.9, metallic=0.0)
    
    # Create LOD0 mesh
    print("Creating LOD0...")
    mesh_lod0 = bpy.data.meshes.new("SM_LA_Container_Mesh")
    bm = bmesh.new()
    build_container_geometry(bm)
    bm.to_mesh(mesh_lod0)
    bm.free()
    
    # Assign materials
    mesh_lod0.materials.append(mat_paint)
    mesh_lod0.materials.append(mat_rust)
    mesh_lod0.materials.append(mat_metal)
    mesh_lod0.materials.append(mat_floor)
    assign_materials(mesh_lod0)
    
    # Setup UVs
    setup_uvs(mesh_lod0)
    
    # Create LOD1 (50%)
    print("Creating LOD1...")
    mesh_lod1 = create_lod_mesh(mesh_lod0, 0.5, "SM_LA_Container_Mesh_LOD1")
    for m in [mat_paint, mat_rust, mat_metal, mat_floor]:
        mesh_lod1.materials.append(m)
    
    # Create LOD2 (25%)
    print("Creating LOD2...")
    mesh_lod2 = create_lod_mesh(mesh_lod0, 0.25, "SM_LA_Container_Mesh_LOD2")
    for m in [mat_paint, mat_rust, mat_metal, mat_floor]:
        mesh_lod2.materials.append(m)
    
    # Create collision mesh
    print("Creating collision...")
    mesh_coll = create_collision_mesh()
    
    # Create objects and hierarchy
    root = bpy.data.objects.new("SM_LA_Container", None)
    bpy.context.collection.objects.link(root)
    root.empty_display_size = 2
    root.empty_display_type = 'CUBE'
    # Origin at bottom center (ground level) - already at (0,0,0)
    root.location = (0, 0, 0)
    
    # LOD0
    obj_lod0 = bpy.data.objects.new("SM_LA_Container_Mesh", mesh_lod0)
    bpy.context.collection.objects.link(obj_lod0)
    obj_lod0.parent = root
    
    # LOD1
    obj_lod1 = bpy.data.objects.new("SM_LA_Container_Mesh_LOD1", mesh_lod1)
    bpy.context.collection.objects.link(obj_lod1)
    obj_lod1.parent = root
    
    # LOD2
    obj_lod2 = bpy.data.objects.new("SM_LA_Container_Mesh_LOD2", mesh_lod2)
    bpy.context.collection.objects.link(obj_lod2)
    obj_lod2.parent = root
    
    # Collision
    obj_coll = bpy.data.objects.new("UCX_SM_LA_Container_00-convcolonly", mesh_coll)
    bpy.context.collection.objects.link(obj_coll)
    obj_coll.parent = root
    obj_coll.display_type = 'WIRE'
    
    # Save
    output_path = "/tmp/lanes/l9/Blender/Source/Environment/LA/SM_LA_Container/SM_LA_Container.blend"
    bpy.ops.wm.save_as_mainfile(filepath=output_path)
    print(f"Saved to {output_path}")

if __name__ == "__main__":
    main()