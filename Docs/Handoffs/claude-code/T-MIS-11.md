# T-MIS-11 - side jobs and the story do not get in each other's way

## What the player gets
- A mission that ends on or beside the marker of a side job no longer starts that job. The marker waits: he presses the
  interact key there (the prompt says so), or he leaves it by 9 m and comes back. Walking into a marker from elsewhere starts the job as before.
- The same holds when a job runs out or its cool-down ends while he stands on its marker. Street races need a car, so there
  he drives away and comes back; there is no prompt for that.
- While a job runs, the red marker of the next mission stays on the street and on both maps, and he can start the
  mission there: a prompt on foot, one interact press, the job is dropped (20 s cool-down, nothing paid, no failure
  message). Walking or driving through it costs him no job. In a car the prompt tells him to get out.

## Cause
- M06 ends at the edge of an area of 5 m around the cab garage; the ring of the taxi shift (2.2 m) lies in its middle. The next
  steps into the ring started the shift. Standing still at the edge started nothing; the report "by itself" is the walk on.
- The marker of M07 was never hidden. `StoryMissions` ignored it for as long as any job ran.
- `test_ny_m06_restart`: not this fault. The walk waited 8 s for the landlord's talk, which lasts 14.3 s with spoken lines
  (T-AUD-04). Camera and controls do come back. The wait is now 25 s at most.

## Proof (headless, no GPU, not played by a human)
`test_story_side_jobs` (new, 44 checks): end of M06 on foot with the stick, then a table of all 9 jobs that start by
themselves and all 16 stations of both cities. The talk of M06 is skipped there; `test_ny_m06_restart` plays M06 whole.

| Run | PASS | FAIL |
|---|---|---|
| old code (test of that moment, 42 checks) | 13 | 29 |
| fixed | 44 | 0 |
| `UW_JOBS_SABOTAGE=self_start` | 29 | 15 |
| `UW_JOBS_SABOTAGE=blocks_story` | 23 | 21 |
| `UW_JOBS_SABOTAGE=1` (old mode: no job starts) | 10 | 30 |

Only two final areas or stops of a mission lie on such a marker: M06 on the taxi shift, M02 (Downtown stop) on "Downtown Envelope".

## Tests changed because the rule changed
- `test_gps`, `test_world_ny`: they expected the shift to start by itself after M06. Now: it does not, and the press starts it.
- `test_mission_checkpoints`: `to_marker` quietly ended the shift that had started by itself. A running job is now a FAIL.

## Open
- `test_garage_jobs` is red here (walk blocked at (91.3, 231.5) on the way to the pickup) and just as red with the old
  `side_job_manager.gd`. Not looked into further.
- `test_bank_escape` (2 FAIL) and `test_story_ny_return` (2 FAIL) are red with the same lines as on the merged state before this task.
- New texts are DRAFT: `story_over_job`, `story_get_out` in `uw_settings.gd` (English and German).
