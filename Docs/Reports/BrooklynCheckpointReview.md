# Brooklyn transition QA — 2026-12-18

Tested gameplay revision: `55e3e346b80c1c11f33ab21dac85c27c34eb2ea2`; Godot 4.7.2, headless using cached project assets. The runner was staged once, at the three-star in-car checkpoint of The Raid with the post–Dead Drop fixture. No teleport, save injection, direct vehicle control, or mission completion callback was used after that checkpoint.

- In one game process, mapped inputs completed the chase (195.68 m; wanted stars reached zero), left the car, walked about 302 m to the Wings marker, boarded the plane, and flew to Brooklyn.
- Verified on arrival: M06 marker active; on-foot camera and movement working; $4,500 and all five L.A. story flags saved. Process exited 0 with no Godot engine or script errors.
- Not verified: finishing the first fight and reaching the car without staging, completing M06, visual quality, or a full shipping build. In separate mortal-driver fight probes, normal aiming and firing worked and defeated one NPC, but the scripted driver died before clearing the fight. That is a driver limitation in those runs, not proof the mission cannot be completed.
- The later facade runner change `348548335c5719224b23495ab3f8353ef059d5e6` only changes Python interpreter selection for the facade test. Its 33 assertions passed locally with the Blender shim fallback. The three Blender prop exports and shared CI remain open; this report is not a merge approval.
