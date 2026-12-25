# T-AUD-04: voices for every spoken line

Status: **draft for the owner.** Everything here is **measured, not heard**: no human has listened to a single clip, and it was not
played on a real GPU or with a sound card. The owner is the first listener.

## What the player gets
- All **209 of 209** lines have a voice (8.4 minutes, 4.3 MB): the 16 stations 73 of 73, side jobs 24 of 24, remarks 112 of 112
  (20 by Jason and the cab passengers, 46 texts for the street spoken by a man and by a woman).
- The voice starts in the frame in which the subtitle appears. The subtitle stays at least until the last word plus 0.35 s, and a timed
  step of a mission waits for its lines. Sam's welcome is therefore 15.6 s instead of 9 s; a tap skips a line, holding leaves the scene.
- Skipping, failing or leaving a mission stops the voice at once. Two lines never overlap: the story takes the word, the street keeps quiet.
- Remarks on the street are 3D and stay with the speaker; story and job lines are 2D. The mouth moves as long as the clip.
- Music is 10.5 dB quieter under a line (measured on the mixer, `Tests/tools/measure_voice_duck.gd`). Pause holds the speech.
  The settings already had a voice volume; it moves the VO bus.
- A line without a clip behaves as before: subtitle, clock of the data, nothing waits.

## How it is made
`Tools/voice/build_voices.py` reads the lines from the data the game reads (`voice_lines.py`), speaks them with the local model Kokoro-82M v1.0
(Apache-2.0, `Docs/ASSET_LICENSES.md`), and writes `Assets/Audio/VO/**.ogg` and the manifest `GodotProject/Data/Content/voice.json`.
The game finds a clip by speaker and text (`Scripts/audio/voice_over.gd`), so a changed line is silent until spoken again, never wrong.
The model is a build tool outside the repository (`/tmp/claude-0/voice-venv`, `/tmp/claude-0/voice-models`, both lost with the machine; the versions
are in the header of the generator and in the licence row).
- Changed a text or a voice: `$VOICE_PY Tools/voice/build_voices.py` speaks only what is missing or stale, then import, then commit the ogg files and `voice.json`.
- `--check` needs no model. Tried with one changed word: `M00_Arrival.1.1: the text changed`, exit 1.
- Compared by licence: Piper (code MIT, but every voice has its own licence and several are trained on data that cannot be used here),
  Chatterbox (MIT, but its distinct voices come from reference recordings of people, which we do not have and do not want). Kokoro was taken.

## Cast
`voice_casting/CASTING.md`: who speaks with which mix, three candidates each for Jason, Sam, Marco, Whitlock and the Lieutenant, plus three
samples of others. `voice_casting/LINES.md`: length, loudness, peak, pace and pause of every line.

## Numbers
- Loudness -19.2 to -18.8 LUFS on every file (target -19), highest true peak -1.4 dBTP (limit -1).
- Shortest: "Hey." 0.57 and 0.58 s, "Evening." 0.70 s. Longest: "Here it's just hot. ..." 8.11 s, "One man drives around ..." 6.77 s, "First run. ..." 6.63 s.
- Slowest 6.8 letters/s ("Hey."), fastest 23.7 ("It's in the drawer, just don't shoot!"). Longest pause inside a clip 0.75 s, at the start 0.03 s.
- A speech recogniser (whisper-base.en, a measuring tool, not shipped) wrote down the story and job clips. ASR_RESULT

## Lines to listen to first
- "How was Bogota?" is written down as "Bo-Guitar"; "La Hermandad's boys" as "Lyarmondad's boys"; "My people cook, your people sell" can sound like "people's cell".
- "FBI! Nobody moves!", "They're down!" and "Burn it all!" should be shouted; the model cannot shout.
- Jason, Sam and Marco have almost the same measured pitch (see CASTING.md).

## Tests
`GodotProject/Tests/test_voice_over.gd`: 44 checks, PASS. Before the clips existed it failed on them (`red_before_clips.log`).
| `UW_VO_SABOTAGE` | what it does | exit | FAIL |
|---|---|---|---|
| mute | no voice is requested | 1 | 21 |
| overlap | the line before is not stopped | 1 | 3 |
| deaf | skipping does not stop the voice | 1 | 4 |
| short | the subtitle does not wait for the clip | 1 | 1 |
| lost | no file is found | 1 | 30 |

Existing checks changed, because a call now lasts as long as it is spoken: `test_hud`, `test_mission`, `test_story_world` (patience 14 to 20 s) and
`test_world_ny` (12 to 18 s) wait longer for the end of a conversation. No threshold on behaviour was weakened.

Green on the final code: SUITES

Red, and not from this task:
- `test_score` (2): "shaken off: the mission's cue is back", "a gunfight without police plays the fight". The same two fail on the untouched base commit.
- `test_la_story_raid` (1): the Raid now opens with a film shot in which Jason cannot be hurt, and the test expects him to be vulnerable at once.
  It fails the same way with `UW_VO_SABOTAGE=lost` and in another working copy without voices. Test or opening needs a decision by the mission strand.

## Open
- Nobody has listened. Casting, pronunciation and acting are the owner's decision.
- One man's and one woman's voice for the whole street; `street_m2` and `street_f2` are prepared, not spoken.
- The model's card asks for credit for two CC BY data sets (Koniwa, SIWIS). It stands in `ASSET_LICENSES.md`, not yet on the credits page of the game.
- The card also names speech of commercial services in the training data; see the note in the licence row.
- The radio has no spoken lines. The game's texts stay English only, also with German menus.
