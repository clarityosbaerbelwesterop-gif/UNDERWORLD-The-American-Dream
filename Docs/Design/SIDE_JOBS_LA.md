# Side jobs – Los Angeles (open world) · **DRAFT – owner review**

Working titles and givers are proposals (B-004); story canon is untouched. Data: `side_jobs` in `GodotProject/Data/World/LA_EastHollow.json` (written by `build_world_la.gd`). Code: `Scripts/world/side_job_manager.gd`.

| ID | Type | Title | Giver (proposal) | Flow | Reward |
|---|---|---|---|---|---|
| SJ_Courier_01 | courier | Hot Parcel | Tía Rosa (bodega) | Marker, then the pickup, then the drop-off in Harbor within 95 s | $600 |
| SJ_Bounty_01 | bounty | Crows on the Corner | Marco (phone) | 4 Los Cuervos lookouts on a Harbor corner; take them down | $1,200 |
| SJ_Repo_01 | repo | Repo: The Blue Coupe | Eddie's Auto Recovery | Find the muscle car in Crestmont, take it, bring it to the yard with ≥ 55 % health | $900 |
| SJ_Courier_02 | courier | Downtown Envelope | Sam's office | Downtown to Crestmont within 120 s | $750 |

Rules:
- Start by walking or driving into the yellow marker.
- A job fails on timeout, on the player's death, or when the repo car is wrecked or too damaged.
- Each job can be replayed after a cool-down: 45 s after success, 20 s after a fail.
- Rewards go to the world cash, which is saved.

Open for the owner:
- How many side activities per chapter, and their types (taxi is canon for NY, §4.3).
- Whether side jobs feed the story economy (the money for New York).
- Names of the givers.
