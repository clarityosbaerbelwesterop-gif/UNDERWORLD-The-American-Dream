# HERMES_JOURNAL — Gedaechtnis des Hermes-Laufs (hermes/run-1)

Regeln: `$UW_KIT/HERMES_RUN_RULES.md`. Jeder Eintrag <= 15 Zeilen: Datum/Iteration, Task-ID, Status (IN PROGRESS | DONE | BLOCKED), Beweise (Testausgabe, Dateien), naechster Schritt.

## Eintraege
- 2026-11-28, Iteration 5, T-ART-05 v2 (Gate-Nachbesserung nach Bot-1-REJECT `Docs/Reviews/2026-11-28_WPN_Pistol_01_v1_Bot1.md`; letzte Iteration rc=130 ohne Aenderungen), Status: IN PROGRESS.
  Scope (Bot-2-Anteil Defekte 1-6): charcoal Polymer-Frame, Guard/Dust-Cover gerundet (Chaikin+breiterer Bevel), Trigger-Blade/Safety dicker, Rail-Unterseite abgedunkelt, Export 1024^2 mit 2048^2-Bake im .blend (TD-036), BarrelBone + Tilt in Fire/Reload/Empty (TD-036).
  Basis: verworfene Aenderungen aus hermes/rejected-2 uebernommen, dann Build + Gate lokal geprueft und Fehler behoben. Defekte 7-8 (Hand-Fit, echtes glb im Gameplay) bleiben T-WPN-02 (Bot 3).
  Dateien: Config/Weapons/WPN_Pistol_01.json, Tools/underworld_pipeline/weapons/{pistol_hs,hs_materials,build_weapon}.py, ASSET_REGISTRY, TASK_BOARD. Beweis folgt nach Build + RUN_ALL.
