# T-LOOK-13 – real leaves and clean walls · PARTIAL

- New `props/foliage.py`: every kind of plant gets its own drawn twigs (four per picture, no photo). Cards stand round the crown with outward normals over a dark core, so it is lit as one body. Levels of detail are made from the same crown (40, 100, 450 m).
- Rebuilt with it: `SM_LA_Bush`, both chaparral bushes, `SM_Veg_OakTree_01`, `SM_Veg_PlaneTree_01`, `SM_LA_RaisedBed`. `terrain_tile.gd` joins wood and leaves for the hills.
- Bushes are no longer a 1.6 m box: one brushes through the leaves, only the stems are solid.
- Brooklyn's kerb pits hold London planes (scale 0.76 to 0.85), as asked in `REQ_L9_NY_STREET_TREE.md`.
- Walls: `plaster_white` and `concrete_wall` are own maps now (`own_render`, `own_formwork`). The scan on the Crestmont villas looked mouldy, the concrete was mustard yellow. 13 buildings rebuilt.
- Black corners on every flat roof: parapet, coping and string courses overlapped and shared faces. They are butt-jointed now (`flat_roof`, `band`).
- Checks: export gate PASS 0/0 for every asset; `test_vegetation`, `test_street_tree`, `test_own_surfaces`, `test_facade_albedo` PASS.
- Open: leaves do not move in the wind; large dark ground-floor glazing of the villas; no independent review; pictures only from a software renderer.
