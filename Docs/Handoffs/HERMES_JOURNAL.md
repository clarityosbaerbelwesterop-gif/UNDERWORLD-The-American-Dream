# HERMES_JOURNAL — Gedaechtnis des Hermes-Laufs (hermes/run-1)

Regeln: `$UW_KIT/HERMES_RUN_RULES.md`. Jeder Eintrag <= 15 Zeilen: Datum/Iteration, Task-ID, Status (IN PROGRESS | DONE | BLOCKED), Beweise (Testausgabe, Dateien), naechster Schritt.

## Eintraege
- 2026-11-29, Iteration 15, T-WPN-02 (echtes WPN_Pistol_01.glb im Gameplay), Status: IN PROGRESS.
  Plan: WPN_Pistol_01.tres + combat.json zeigen auf res://Assets/Weapons/WPN_Pistol_01/WPN_Pistol_01.glb; Weapon findet Magazine/Slide/SOCKET_Muzzle rekursiv, deaktiviert die importierte UCX-Kollision (layer 1!) und spielt die Modell-Clips A_WPN_Pistol_01_Fire/Reload/Empty; test_weapon.gd assertet rekursive Suche, UCX aus, Clips, Grip im Handballen (SOCKET_Grip vs RightHand-Bone). Hand-Fit/Finger-Wrap visuell ohne GPU nicht pruefbar.
- 2026-11-28, Iteration 5, T-ART-05 v2 (Gate-Nachbesserung nach Bot-1-REJECT `Docs/Reviews/2026-11-28_WPN_Pistol_01_v1_Bot1.md`; letzte Iteration rc=130 ohne Aenderungen), Status: DONE.
  Ergebnis: WPN_Pistol_01 v2 – charcoal Polymer-Frame, Guard/Dust-Cover gerundet (Chaikin + Bevel 0.0016 HP @30°), Trigger-Blade/Safety dicker, Rail-Unterseite via dark_zone abgedunkelt, Export 1024² (glb 2.08 MB) mit 2048²-Bake im .blend, BarrelBone + Tilt −5° in Fire/Reload/Empty (TD-036). Ursache des verworfenen Versuchs (hermes/rejected-2) behoben: chaikin/boolean-Sliver (~1e-5 m) erzeugten DEGENERATE_FACES 122 im Gate -> `hardsurface.finish()` LP dissolve_degenerate dist 5e-5.
  Beweise: `uwp export --profile gate` RESULT: PASS errors=0 warnings=0, round-trip OK (14 objects, 3 actions), LP 5270/8000 tris, maps 1024²; `UWP_PYTHON=/workspace/tools/audio-venv/bin/python ./Tests/run_all.sh` -> RUN_ALL: PASS (RC=0). Commit 1f9f3b7 [T-ART-05] (glb/blend als LFS-Pointer gestaged). Self-Scorecard v2: `Docs/Reviews/2026-11-28_WPN_Pistol_01_v2.md`; Asset bleibt WIP (Engine-Integration 2).
  Naechster Schritt: Defekte 7-8 (Hand-Fit, echtes glb im Gameplay mit rekursiver Magazine/Slide-Suche) = T-WPN-02 (Bot 3); danach erneutes Bot-1-Gate v2.
