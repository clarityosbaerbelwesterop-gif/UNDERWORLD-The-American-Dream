# Handoff T-PIPE-08 "dutygear": police belt and badge modelled with Marmor (trial candidate, NOT in the game yet)

**What the player gets now: nothing yet.** Two new props exist, pass our export gate and fit the patrol officer. No officer in the game wears
them: that needs a few lines in the combat database (see "To put it on in the game"). Not independently reviewed, not seen on a real GPU,
not played by a human.

## What was built
| Prop | Named parts | Triangles LOD0 / 1 / 2 (budget 5,000) | Texture |
|---|---|---|---|
| `SM_Prop_DutyBelt_Police` (bone Hips) | Belt (57 mm, buckle, 4 keepers), Holster, Pistol, Radio, Flashlight, MagPouch, CuffCase, GlovePouch, KeyHolder | 4,766 / 2,383 / 1,186 | 1024 px |
| `SM_Prop_ChestGear_Police` (bone Chest) | Badge, ShoulderMic (with coiled cord) | 2,396 / 1,198 / 599 | 512 px |

For size: the shipped police vest has 2,240 / 1,042 / 510. The badge is a prop of its own because it hangs on another bone than the belt.
Sources: `Blender/Source/Props/<asset>/<asset>.marmor` (155 and 40 lines) with `<asset>.gear.json` beside it. The raw .glb is not committed.

**PROPOSED for the owner:** the badge carries no text, no city and no department, only a star in a ring and two empty bars. Name, lettering
and number on it are hers to decide. Nothing else carries text or a brand.

## Reference (from general knowledge of the object class; the predecessor left no written list, this one was written after the modelling)
1. Duty belts are 57 mm (2 1/4 in) high and 4 to 6 mm thick, stiffer than the trouser belt below. 2. Four keepers, about 22 mm wide, tie them together.
3. The buckle is a flat polymer block of about 45 x 60 mm with a release at each side. 4. The gear is the silhouette: from the front the hips grow 5 to 7 cm per side.
5. The holster stands off the hip on a paddle and hangs below the belt; the grip stands above it. 6. The grip leans about 15 to 20 degrees back from square to the slide.
7. A retention hood closes over the rear of the slide. 8. Magazine pouches sit in front on the side of the free hand, about 40 x 30 x 105 mm each, lids with a snap.
9. The cuff case is round below, about 95 mm wide. 10. The radio, about 56 x 32 x 120 mm, sits high in an open case held by a strap, short antenna.
11. A coiled cord leads to a microphone at the shoulder. 12. The flashlight hangs in an open ring, 28 to 37 mm thick.
13. Everything black differs in gloss: leather, polymer, blued steel; snaps are bright. 14. A chest badge is domed metal, about 55 x 70 mm.
15. Cheap models give boxes with sharp edges, one black for everything, a belt floating around the waist, gear cutting into the arms.

**The shipped officer, five worst weaknesses:** no belt or badge at all; no weapon, radio or cuffs when his gun is away; the hips are a smooth tube
without scale; the end of his tie sticks out under the vest as a dark wedge; the shirt cuts through the straps and the edge of the vest at the shoulders.
The first three are answered by this trial. The last two are faults of the body and the vest and are still there.

## Round log (render, look, fix; rounds 1 to 7 by the predecessor, reconstructed from files, not from notes)
1. to 3. clay: proportions, belt on the measured waist, outline of the parts (`r1`, `c2`, `c3`). 4. first materials and bake (`r4`).
5. first on the body: fit 0 mm in, 3.6 mm gap at the closest quarter. 6. seams and stitching, calmer leather. 7. chest gear on the vest.
8. Full figure against the shipped one: reads at once as police. Export refused the badge (origin not centred): the finishing step now centres every piece.
9. Measured against all clips: **the right sleeve cut through holster and pistol in idle** (208 crossing faces). Holster moved behind the hip, cuff case to the back,
   grip given its rake, buckle grooves calmer. Idle now has no crossing with the arms. 10. A loose screw had been reduced to a spike: now baked. Round 11 (final pictures) brought no reason for another change.

## Pipeline and tests
`uwp build-marmor` -> new `uwp finish-marmor-gear <raw.glb> --spec <asset>.gear.json` (`Tools/underworld_pipeline/props/marmor_gear.py`) -> `uwp validate` -> `uwp export --profile gate`.
The finishing step joins the raw nodes to the named parts, refuses unknown pieces, measures the belt against the trousers of the real officer (refused when it cuts
in more than 3 mm or stands off more than 12 mm), sets the origin and stores the way from the hips bone as `uw_from_hips_m`.
`uwp finish-marmor-gear --waist <body>` prints the waist line for another body.

| Run | Result |
|---|---|
| both props: validate, export --profile gate | PASS, 0 errors, 0 warnings (LODs, authored collision, round trip) |
| Godot import and probe (`Tests/tools/capture_duty_gear.gd` without views, headless) | 3 of 3 PASS, both sit where they were drawn |
| `test_marmor_gear.py` | PASS |
| `UW_MARMOR_GEAR_SABOTAGE=fit` / `origin` / `parts` | 2 / 2 / 1 checks fail, as wanted |
| `test_own_surfaces.py` (no black materials), `test_wardrobe.py` | PASS |
| `uwp catalog check` | **FAIL, 2 errors:** the two props are not in `Config/Content/catalog.json` yet (file of the coordinator, rows in the final report) |

`test_marmor_gear.py` and its three modes are part of `Tools/underworld_pipeline/tests/run_tests.sh`; that script as a whole, `test_cloth_fit.py` and the full gate were not run here.

## Pictures: `marmor_trial/dutygear/`
01 candidate from four angles, 02 the shipped officer from the same angles, 03 and 04 side by side, 05 the belt close, 06 badge and microphone,
07 the belt alone (Marmor's own renderer). 01 to 06 are Blender Cycles renders of the officer in his idle pose, not the game.
08 and 09 are Godot 4.7.2, Forward+, software renderer lavapipe (no graphics card), the game's midday light: left as shipped, right with the gear, hung on by the capture tool.
There the badge, keys, snaps and the outline at the hip read well; the belt itself nearly drowns in the shade, black on almost black trousers.

## Own judgement
Clearly better than what ships, because there is nothing there today. As a model on its own: silhouette and proportions 4 of 5, form 3 to 4, materials 3, fit 4 standing and 2 to 3 moving.
Weak: from a few metres on, and in the engine in the shade already close up, belt and pouches are one dark mass on dark trousers; the four-sided keys and snaps show their triangles close up; the badge looks printed rather than struck; the leather has little life.
The gear is rigid. **In walk, run and crouch the trousers push through the magazine and glove pouches and the key strap** (up to about 125 crossing faces per piece), and in the sprint the
right hand brushes the holster. The vests have the same limit.

## What Marmor was good and bad at
**Good:** hard gear with real numbers: an outline, a thickness, a bevel, a cut, and it is a holster. A cord as a formula, 18 turns, in one line. Smart materials with edge wear and a bake of
16,770 to 4,770 triangles with 99 % matching outline, in about a minute. One text file per asset; the same script gives the same parts. Its own checks name parts that cross.
**Bad:** it knows no body: the waist line had to be measured in Blender and pasted in, and every pouch placed with a small helper program. Its reduction turns small screws into spikes unless they are baked.
The checks print 39 warnings, most of them intended contacts (a stud in its lid), so a real one is easy to miss. Colours look darker and flatter in its preview than in Blender. Text height is not a design: every form still had to be thought out by hand.

**Of a character, Marmor can:** hard things worn on one bone (holster, radio, badge, buckle, flashlight). **It can, with help:** straps that bend round one body, as a drawn outline (the belt); it is right for this
man only and stays stiff. **It cannot, or was not a sensible way here:** cloth that folds, pouches of soft fabric, skinning to bones, faces, hands, hair. The bodies stay MakeHuman. This side was not tried, only judged from its commands.

## To put it on in the game (not done: these are not this task's files)
1. `combat.json`, role `police_patrol`: `"gear": ["SM_Prop_DutyBelt_Police", "SM_Prop_ChestGear_Police"]`.
2. `combat_db.gd`, beside `attach_armor_visuals`: a bone attachment on the prop's `uw_bone`, placed at the hips' rest position plus `uw_from_hips_m`, only on the body named in `uw_body`.
   `wear()` in `capture_duty_gear.gd` does exactly this. The vest code cannot be reused as it is: it knows only Chest and Head and pulls the mesh to the torso.
3. Hide the part `..._Pistol` while the officer has his gun in his hand, otherwise he has two.
4. A test for it with a sabotage mode, next to the vest check in `test_combat_db.gd`.
Officers with another body need their own waist line: today the role has one body, `SK_NPC_Cop_LA`.

## Open
Wiring (above); catalogue rows; independent review; real GPU; gear that gives way when he walks; tie end and shoulder of the shipped officer; badge text (owner).
