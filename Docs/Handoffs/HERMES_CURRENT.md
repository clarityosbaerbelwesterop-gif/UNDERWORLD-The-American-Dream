# HERMES_CURRENT — laufende Arbeit (nicht loeschen)

Der Agent aktualisiert dieses File nach jedem Teilschritt mit: Task-ID, erledigte Schritte, naechster Schritt, angefasste Dateien, offene Fehler.

## Stand 2026-11-29T09:54+01:00 (Supervisor)

- Letzter Task: **T-WPN-02 DONE** (Iteration 19, Commit `c7dbcd6`, Journal `bbb4f49`, `run_all PASS`).
- T-ART-05 v2 (Pistolen-Mesh) bleibt DONE (`1f9f3b7`). Nicht erneut an Mesh/Shading der Pistole arbeiten.
- Erledigt in T-WPN-02: `WPN_Pistol_01.tres` + combat.json zeigen auf den echten glb; rekursive Suche SOCKET_Muzzle/Magazine/Slide/SOCKET_Grip/AnimationPlayer; UCX-Kollision aus; Modell-Clips Fire/Reload/Empty; test_weapon.gd erweitert.
- **Naechster Schritt:** naechsten offenen Task aus `Docs/TASK_BOARD.md` / AGENT_PROMPT §8 waehlen (z.B. T-ART-03 LA-Kit, T-ART-04 Limousine, T-ART-06 NPCs, T-ANIM-01 Teil 2, T-AI-02). Nicht zu T-ART-05 oder T-WPN-02 zurueck, ausser es gibt einen konkreten Gate-Fehler.
- Offene Fehler: keine bekannt aus Iteration 19 (Gate PASS).
- Angefasste Dateien (T-WPN-02): siehe Commit `c7dbcd6`.

Naechste Iteration: genau dort weitermachen, nicht von vorn beginnen. Nur das Modell wechselt; dieser Stand gilt.
