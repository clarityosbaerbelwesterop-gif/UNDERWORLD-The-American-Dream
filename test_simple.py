import sys
print("Test print to stdout", file=sys.stdout, flush=True)
print("Test print to stderr", file=sys.stderr, flush=True)
import bpy
print("Blender version:", bpy.app.version_string, file=sys.stdout, flush=True)
import os
os._exit(0)