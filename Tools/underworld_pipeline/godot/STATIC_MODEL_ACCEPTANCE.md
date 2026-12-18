# Static GLB acceptance in Godot

After exporting a textured, collidable static model, use the repository-pinned
Godot 4.7.2 editor binary and an isolated checkout of the target Godot project.
Keep the model's shipping import settings and post-import script in place.
Run from the repository root (put the actual asset path and material names
in the last line):

```bash
project="$PWD/GodotProject"
godot --headless --path "$project" --import
godot --headless --path "$project" \
  --script "$PWD/Tools/underworld_pipeline/godot/accept_static_model.gd" -- \
  res://path/to/model.glb M_PrimarySurface M_SecondarySurface
```

Check the import log for engine errors before accepting the model. The acceptance
command prints `[MODEL][PASS]` and exits zero only after checking visible
geometry, enabled static collision with usable mesh/box data, and each named
surface's effective imported material: albedo, enabled normals, and packed ORM
(AO in R, roughness in G, metallic in B). A missing or misconfigured requirement
prints `[MODEL][FAIL]` and exits nonzero. List exact imported material names for
surfaces designed to use full PBR maps. Do not list intentional unlit decals,
emissive-only accents or other non-PBR surfaces. The command does not mutate
the asset or importer and is not automatically run by the merge gate.

This is an import integrity check, not visual or gameplay approval. It does not
assess LOD transitions, shape fit or micro-lips, art direction, texel density,
frame rate, custom shader materials, or animation. The independent reviews and
other checks in `Docs/QUALITY_GATE.md` still apply.
