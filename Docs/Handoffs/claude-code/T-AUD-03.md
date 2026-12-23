# T-AUD-03 – the score · PARTIAL

One tune in D minor belongs to Jason (`THEME` in `Tools/underworld_pipeline/audio/score.py`); all 14 cues are made from it.

| Where | Cue |
|---|---|
| Title | `MUS_Menu_Theme` 133 s: piano alone, strings, bridge, everybody, back to the piano |
| Mission in LA / Brooklyn, day and night | `MUS_SCO_LA_Day`, `_LA_Night`, `_NY_Day`, `_NY_Night` |
| Mission that asks for tension (`"score": "tension"`: M04, M09, M10, M12, M13, M15) and Dead Drop | `MUS_M01_Tension` |
| Gunfight | `MUS_M01_Combat` (LA), `MUS_SCO_Combat_NY` |
| Wanted | `MUS_SCO_Chase_1`; from three stars `MUS_SCO_Chase_2`: same bars, whole orchestra, swapped at the same position |
| Conversation | `MUS_SCO_Talk`, then the mission's cue goes on where it stopped |
| Epilogue (`"score": "finale"`) | `MUS_SCO_Finale`, not cut by the stinger |
| Passed / failed, WASTED, BUSTED | the two stingers |

Free roam has no score: the city and the car radio play. The radio always has priority.

- Orchestra: VSCO 2 Community Edition, CC0 (`audio/samples/README.md`), 25 instruments, 39 MB LFS, build input only. Drums, 808, electric piano, guitar are synthesised.
- Code: `audio_director.gd` (`score_place`, `score_night`, `mission_score`, `talk_music`, `chase_music(on, stars)`), `world_audio.gd`, `story_missions.gd` (`score` field, validated).
- Measured on the rendered files: −15.1 to −23.0 LUFS, peaks ≤ −1.9 dBFS, no loop click, no melody note a semitone beside the harmony.
- **Measured, not heard. No person has listened to any of it.** Whether it is moving, dull or annoying after an hour is open.
- Checks: `test_score` 21 PASS, sabotage `UW_SCORE_SABOTAGE=plain` FAIL (11), `stage` FAIL (1). `test_audio_pipeline.py`: five score checks incl. a planted clash.
- Rebuild: `Tools/uwp build-audio --only 'MUS_[MS]*'` (about 3 minutes on 4 cores).
- Open: a listener; music that follows single beats of a mission; the 30–60 Hz share is 40–50 % of the raw energy in six cues, to be judged on real speakers.
