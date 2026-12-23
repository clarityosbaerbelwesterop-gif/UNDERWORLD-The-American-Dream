# T-MIS-08 / T-VEH-07 – film moments, conversations, lamps

**What the player gets**
- Short films at the turning points of the story (`StoryShots`, data `GodotProject/Data/Missions/film_beats.json`): the raid at dusk, the plane at dawn, Brooklyn from above, the guards of the stash, the police in front of the bank, headlights on the farm road and the fire, the rivals at the loading doors, the docks, both cartels at the depot, the two bosses, the way home. 1.5 to 7 s each, cinema bars 2.35 : 1. Any "play" key ends one. Not shown again after a failed attempt. Nobody can hurt Jason meanwhile.
- Cars drive into the picture and brake (`CarArrival`, real vehicle physics) instead of standing there from the start.
- Every car has working lamps (`CarLights`): headlamps after dark while somebody drives, tail lamps that flare up under the brake, the light bar of a police car on a call. Red and blue take turns, each colour twice a second (below the three flashes a second that can hurt).
- Conversations: a tap (interact / jump / accept) goes on to the next line, holding the key leaves the scene (`DialogueSkip`, `MissionManager.skip_lines`). The bar says so for four seconds.
- Remarks of passers-by are subtitles, their mouth moves, no letters float in the air. They wait while somebody of the story speaks and while a scene is filmed.
- The gun is put away in quiet moments and in every scene, the rings of light go out while a scene is filmed.

**Data.** `{"beats": {mission: {objective number: {"hour", "shots", "spawn"}}}}`. A place is `[x, y, z]` or `["Node", dx, dy, dz]` next to a member of the mission set (`"Jason"` = the player). `"drive": [metres, m/s, wait]` = the car comes from that far behind its place. The camera is pulled in front of a wall by itself, but not in front of poles or signs: look at every new shot (`Tests/tools/capture_shots.gd`, first and last picture of every shot).

**Proof.** `test_story_shots` (33 checks), `test_scene_look` (15), `test_world_systems` (21). Negative controls: `UW_SHOTS_SABOTAGE=stuck` 3 FAIL, `=blind` 1 FAIL, `UW_LIGHTS_SABOTAGE=off` 8 FAIL, `UW_SKIP_SABOTAGE=deaf` 4 FAIL.
The test validates the data as well: people that exist, lengths, lenses, no film on an objective that already has a conversation.

**Open / not claimed**
- All shots, their times of day and the extra cars are DRAFT for owner review. No voices (owner decision E-6). Pictures come from a software renderer, nobody has seen them on a real GPU.
- Frame cost of the lamps is unmeasured on a real GPU. Beams have no shadow except on the player's car and end 70 m from the camera.
