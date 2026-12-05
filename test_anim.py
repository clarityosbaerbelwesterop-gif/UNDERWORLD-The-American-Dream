import sys
sys.path.insert(0, 'Tools')
from underworld_pipeline.characters import animations as ANIM
import bpy
from mathutils import Matrix

# Quick test - create a simple rig and test the aim_upper function
bpy.ops.wm.read_factory_settings(use_empty=True)
import bpy
from mathutils import Vector

# We need to check if the animations build correctly
print('Testing animations module import...')
print('FPS:', ANIM.FPS)
print('Available functions:', [f for f in dir(ANIM) if not f.startswith('_')])
