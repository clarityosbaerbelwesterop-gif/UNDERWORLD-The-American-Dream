# T-AI-05 – people can cross between the city cells · PARTIAL

- **Found by the gate** on 9acb1605: `test_respawn` logged a navigation engine error. An officer left at the hospital looked for a way to the police station and there was none.
- **Cause:** each of the 16 cells baked its walkable map from its own ground only. The bake keeps 0.5 m from an edge, so in the middle of every second street a 1 m gap was left. No pedestrian, officer or gunman could cross it. This was so since the first city (T-OW-01), in both cities.
- **Fix** (`build_world_la.gd`): the bake sees 3 m of the neighbour's street and is cut at the cell line (`border_size`), so neighbours meet edge to edge. Both cities rebuilt.
- `NPCController.SEARCH_POLYGONS` = 8192: the default 4096 ended a 300 m walk early. 4–6 ms for hospital → police here.
- Check: `test_nav_seams`: 96 of 96 crossings per city, both directions, and the 303 m walk. On the old cells FAIL (4), sabotage `gap` FAIL (4).
- Open: frame time of longer chases on a real machine.
