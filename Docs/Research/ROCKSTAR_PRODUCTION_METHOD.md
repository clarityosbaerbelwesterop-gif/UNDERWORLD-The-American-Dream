# How Rockstar builds an open world, and what UNDERWORLD adopts (research 2026-11-30)

Sources are public interviews and articles, linked below. Where a source is a fan wiki or an aggregator it is marked as such.

| Rockstar practice | Evidence | Adopted in UNDERWORLD |
|---|---|---|
| **Pre-production starts from a map, not a design document.** The art director's map sets the tone, and the world is filled with "as many interesting locations as possible". | Aaron Garbut interview (MCV) | `WorldLayout` grid and zones first (`TD-038`); missions and side jobs are anchored to map locations (`Data/World/LA_EastHollow.json`). |
| **Real-world reference, then fictionalised.** Location scouts photograph specific places found on Street View. Art direction leans on period research. | MCV / Kotaku; RDR2 art director on research books | Reference boards per asset (Quality Gate phase 0). LA zones are fictionalised: East Hollow, Crestmont, Harbor, San Ardo. Every name stays a working name (B-004). |
| **Crafted world over procedural.** RDR2 moved away from procedural missions to a hand-crafted, very large world. | Rob Nelson (wccftech) | Generators give us scale. Hand passes (landmarks, interiors, mission sets) go on top. Procedural output is treated as a **blockout**, never as the end state. |
| **Systemic ambient life.** Scenario points: pedestrians and vehicles spawn and play partly scripted behaviours tied to places. Ped dialogue is written by a dedicated team (GTA VI). | GTA wiki (fan source); gamedev.net on the LA NPC writing team | `PedestrianSystem` (sidewalk loops, fleeing), `BarkSystem` (reactions, small talk, Jason's remarks), `TrafficSystem` (signals, braking). Next: scenario points (smokers, phone calls, street vendors). |
| **Procedural animation for physical reactions.** Euphoria drives hit reactions, falls, balance and car impacts. | GTA wiki / Wikipedia-derived | Not yet. Candidate: active-ragdoll hit reactions in Godot (T-GP-02b). |
| **Iteration for years on core feel.** Horses in RDR2 were iterated on for years; every system was overhauled for intimacy and grounding. | wccftech (RDR2 art lead) | Tests with negative controls per system, plus review captures every pass. Feel is tuned on GPU captures, not guessed. |
| **Distributed studios, art talks to code.** Props, level design and code coordinate constantly. | MCV (Andy Semple) | Bot 1/2/3 + Claude Code: one task per PR, shared TASK_BOARD, the Quality Gate as the contract. |
| **Density over size.** NPC animation counts: 55k (GTA V), 300k (RDR2), 600k+ (GTA VI). | GamesRadar | Honest gap: we have about 21 shared clips plus the generated ones. Animation breadth (E-3: mocap or CC0 source) is the biggest quality lever after characters. |

**Consequence for our order of work:**
1. Map and systems first; this is done in T-OW-01.
2. Then mission anchors.
3. Then hero assets at the places the player sees most: street level in East Hollow, the cars, Jason.
4. Then scenario life.
5. Polish passes come last (owner guidance 2026-11-30).

Sources:
- https://mcvuk.com/?p=80936 – Aaron Garbut on crafting the world of GTA
- https://www.kotaku.com/rockstar-explains-how-it-actually-makes-a-game-like-gta-6
- https://wccftech.com/rockstar-iterated-rdr2-horses-for-years/
- https://wccftech.com/red-dead-redemption-2-procedural-limits/
- https://mcvuk.com/?p=80975 – Andy Semple / Leslie Benzies on how the studio operates
- https://gamedev.net/news/5402-rockstar-formed-a-new-la-based-team-to-develop-more-realistic-npcs-for-grand/
- https://www.gamesradar.com/games/grand-theft-auto/gta-6s-hand-crafted-npcs-have-over-600-000-animations-compared-to-only-55-000-animations-in-gta-5/
- https://gta.wiki/w/Euphoria (fan wiki) · https://gta.fandom.com/wiki/Vehicles_in_GTA_V/Scenarios (fan wiki)
