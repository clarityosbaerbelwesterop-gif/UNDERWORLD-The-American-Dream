# Handover player 4 -> next player
UTC 19:36 (24 Dec 2026). Pod stops 20:21:48. Game PAUSED (pause menu open), inputs released.
Mode: DEAD DROP as SINGLE MISSION (from the title), not the story. Objective "Check the garage." Jason on foot on the sidewalk opposite the garage door, health 100, pistol 12/60. Checkpoint works: death brings him back exactly here.
Story slot 01: $500, Los Angeles, next mission The Route (starts at [-77,12]); its progress is gone (death resets to step 1).
## What happened to The Route
Drove the crate 330 m to about x=84/z=168, then the sedan was dead without any sign (F-4-2) and the crate cannot be taken off again (F-4-3). One police officer then killed Jason in 1-2 s, mission back at step 1 (F-4-4, F-4-5).
## Next steps
1. Dead Drop fight: turn right about 50 deg (rx=1 430 from facing north along the street), sprint 2.6 s = inside the door. Go right behind the pillar/wall and shoot the gunmen when they stop in the door (they come to about 3 m). They kill in 2-3 s: shoot first. Then "Grab the package" [42,6] and deliver to the warehouse [30,78].
2. Or The Route again (needs about 15 min): run to the Harbor, crate, parked sedan at [-256,145], then
   python3 /tmp/claude-0/live/drive.py "90:5" 0.6
   = resumes from the pause menu, holds compass heading 90 (0 N, 90 E, 180 S, 270 W) for 5 s with gas 0.6 by reading the minimap, pauses again. Several legs: "62:1.2,90:3". Then ./p.sh "" 6 3x1 for the picture. One block (84 m) takes about 5 s at 0.7. Never push against anything: contacts kill the car silently (about 1000 points, 40 per m/s of jolt above 3).
   To get off a kerb/pole: START 200 lt=1 lx=1 2000 turns the nose about 40 deg left.
3. Then contact [-175,-222], home, story Dead Drop, The Raid.
## Controls learned
- Foot: rx=1 590 = 90 deg, sprint 6 m/s. While aiming the turn accelerates (170 ms = 9 deg, 690 ms = about 55 deg).
- Car: stick below about 0.2 does nothing.
- p.sh with one frame needs 1x1 and gives a big black sheet; use 3x1.
## C-items
C3 confirmed (F-4-2, F-4-12), C5/C6 confirmed (F-4-3), C8 story bad (F-4-5), single mission good (OK-4-2), C9 F-4-6, C10 combat/sound (F-4-7 to F-4-10). C1 indoors: only the garage tested, no fault seen. Untested: The Raid, crouch cover, reload, weapon change, hits on enemies, buyer scene.
