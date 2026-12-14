"""L9 Convex-Collision-Vertex-Check.

Prueft jedes *convcolonly-Objekt in den exportierten LA-GLBs auf
<= convex_max_vertices (Default 64, siehe Config/asset_budgets.json).

Dieses Skript wurde im Rahmen der L9-Audit-Nacharbeit (Runde 61/62)
erstellt und behebt den offenen Punkt CONVEX-VERTS: Bisher wurde die
Vertex-Anzahl der authored Convex-Hulls nur manuell in Blender geprüft.

Aufruf (headless Blender, aus Repo-Root):
    $BLENDER -b -P Tools/underworld_pipeline/tests/check_convex_verts.py

Exit-Code: 0 = alle Hulls im Budget, 1 = mindestens ein Hull ueber Budget.
"""

import json
import os
import sys

import bpy


def repo_root():
    """Absoluter Pfad zum Repo-Root (unabhaengig vom CWD)."""
    here = os.path.dirname(os.path.abspath(__file__))
    # .../Tools/underworld_pipeline/tests -> drei Ebenen hoch = Repo-Root
    return os.path.abspath(os.path.join(here, "..", "..", ".."))


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for block in list(bpy.data.meshes):
        bpy.data.meshes.remove(block)
    for block in list(bpy.data.materials):
        bpy.data.materials.remove(block)
    for block in list(bpy.data.images):
        bpy.data.images.remove(block)


def load_budget(repo_root):
    path = os.path.join(repo_root, "Config", "asset_budgets.json")
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return int(data["collision_budget"]["convex_max_vertices"])
    except Exception:
        return 64  # sicherer Fallback


def find_glbs(repo_root):
    root = os.path.join(repo_root, "Assets", "Environment", "LA")
    glbs = []
    for dirpath, _dirs, files in os.walk(root):
        for name in files:
            if name.endswith(".glb"):
                glbs.append(os.path.join(dirpath, name))
    glbs.sort()
    return glbs


def main():
    root = repo_root()
    max_v = load_budget(root)
    glbs = find_glbs(root)

    results = []   # (file, object, verts)
    failures = []

    for path in glbs:
        clear_scene()
        bpy.ops.import_scene.gltf(filepath=path)
        for obj in bpy.data.objects:
            if obj.type == "MESH" and "convcolonly" in obj.name:
                nv = len(obj.data.vertices)
                results.append((os.path.basename(path), obj.name, nv))
                if nv > max_v:
                    failures.append((os.path.basename(path), obj.name, nv))

    print(f"CONVEX-VERTS-CHECK (LA-Kit, branch agents/lane-9-docs)")
    print(f"Budget: max {max_v} Vertices pro convcolonly-Objekt")
    print(f"GLB-Dateien geprueft: {len(glbs)}")
    print(f"convcolonly-Objekte insgesamt: {len(results)}")
    print()

    for name, oname, nv in sorted(results):
        mark = "!! UEBER BUDGET" if nv > max_v else "ok"
        print(f"  {mark:16} {name:40} {oname:45} {nv} Vertices")

    print()
    if failures:
        print(f"ERGEBNIS: FAIL - {len(failures)} Objekt(e) ueber Budget (> {max_v} Vertices):")
        for name, oname, nv in sorted(failures):
            print(f"  {name}: {oname} = {nv} Vertices")
        sys.exit(1)
    else:
        print(f"ERGEBNIS: PASS - alle {len(results)} convcolonly-Objekte innerhalb des Budgets (<= {max_v} Vertices).")
        sys.exit(0)


if __name__ == "__main__":
    main()
