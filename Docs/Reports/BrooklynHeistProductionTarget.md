# The Bank Job: Brooklyn production target

This is a target and review plan, not a feature-completion claim. The production M09 scene, its Fulton Street entry, the crew, and the gameplay HUD were observed in the actual Godot project from a prepared QA save. A complete M09 playthrough, shipping lighting and performance remain unverified.

## Direction

Use M09 as the first fully reviewed New York slice. Underworld should feel like a grounded, original 1998 Brooklyn crime drama. Use Rockstar’s staging and finish as a quality reference, not as a template for plot, assets or shots. Give the player time to absorb small moments; don't pad mission length. Establish timing from player runs, including retries, before setting campaign-hours targets.

- **Arrival:** Keep ordinary player control as Fulton Street establishes the place: recognizable storefronts, street sound and the crew distinct from passersby. Framing should read from gameplay distance without a cinematic insert.
- **Crew beat:** A short, motivated cut to a crew member, with enough time to read the line and a clear cut or blend back to Jason. Use the existing story beat, not new dialogue or a compulsory long sequence. Test normal completion, retry, and any skip path independently.
- **Escalation and aftermath:** Give each playable phase a distinct sound and visual cue. Cinematics should reveal consequences or change the player's objective, not interrupt every beat. A retry should return control with consistent camera, HUD and objective state.

## Acceptance

- **Level and gameplay:** Play the mission from its real marker to the next campaign state with normal controls. Exercise failure, checkpoint reload and retry; measure uninterrupted duration separately from retries.
- **Model and animation:** Inspect Jason’s face, clothing and movement at gameplay distance and during the short insert. Confirm predictable camera handoff, no idle pose pop and working animation fallbacks. Automated import, materials, rig and collision checks do not replace independent visual approval.
- **Effects and polish:** Capture the same camera setup in daylight and after dark on the shipping renderer, then in at least one adverse-weather preset. Check exposure, legibility, rain/material response, and transitions. Use GPU performance evidence for frame-time decisions; software captures are useful for framing, not performance.
- **Physics and water:** Establish separate gameplay acceptance cases for vehicle/character contact and for authored water interactions (surface entry/exit, motion response, splash and audio). A water shader or screenshot alone does not demonstrate physical behavior. Only introduce these where the level benefits.
- **Build:** Keep the existing required regression and export gates. Never count prototypes, staged footage, test harnesses or isolated green checks as campaign or release acceptance.
