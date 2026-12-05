# Bericht T-WPN-04 – Langwaffen neu modelliert (Karabiner, MP, Pump-Schrotflinte, Repetierer)

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW (große Verbesserung, kein GTA-VI-Niveau) · **Basiert auf:** #53

## Vorher → nachher
- **Vorher:** Blockouts mit 508–932 Dreiecken (Kisten und Röhren). Siehe `renders_wpn04/before_blockouts.jpg`.
- **Nachher:** Detailbibliothek in `props/weapons.py`, eigene Designs, keine realen Hersteller:
  - `_rail`: Picatinny mit echten Zähnen im 10-mm-Raster.
  - `_slotted_handguard`: Paneele mit Schlitzen, ohne Boolesche Operationen.
  - `_flash_hider`: vier Zinken.
  - `_curved_mag`: gekrümmtes Magazin mit durchgehenden Rippen.
  - `_pistol_grip`: geneigter Griff mit Fingermulde.
  - `_red_dot`: Rotpunkt mit Klemmmontage und Türmen.
  - `_knob`: Knöpfe und Türme.
- **Neue Finishes im Kit:** hart eloxiert, Cerakote FDE, Cerakote OD, brüniert, parkerisiert, gestippeltes Griffpolymer.

| Waffe | Dreiecke | Inhalt |
|---|---|---|
| WPN_Rifle_01 (Karabiner) | 7.420 | Ober-/Unterteil eloxiert, Vorderschaftsbolzen-Knopf (Forward Assist), Auswurffenster mit Staubdeckel, Hülsenabweiser, durchgehende Schiene, Handschutz FDE geschlitzt, freiliegender Gasblock mit Stiften, Mündungsfeuerdämpfer, Rotpunkt, Skelettschaft FDE mit Gummikappe, 30er-Magazin |
| WPN_SMG_01 | 3.788 | Oberteil mit Schiene, Polymer-Unterteil, kurzer Handschutz, Kompensator mit Ports, Klappvisiere, seitlicher Spannhebel, Klappschaft |
| WPN_Shotgun_01 | 2.764 | Brüniertes Gehäuse mit Auswurf- und Ladeöffnung, Laufschiene mit 18 Stegen und Perlkorn, Röhrenmagazin mit Kappe, gerillter Walnuss-Vorderschaft auf Aktionsstangen, Walnussschaft mit Hals und Fischhaut-Paneel |
| WPN_Sniper_01 | 6.012 | OD-Skelett-Chassis, Wangenriser auf Stiften, Monopod, Rundverschluss mit Schiene, Zielfernrohr 5–25× (Sonnenblende, 3 Türme, Hebel, Ringe), kannelierter schwerer Lauf, Bremse mit Ports, Bipod |

- Alle vier laufen durch den Hero-Bake aus T-WPN-03: ein Material D/N/ORM, Kantenabnutzung.
- **Rig-Vertrag unverändert:** Teile, Bones, Sockets und Clips; die Nachladezeit kommt aus `combat.json`.

## Tests
- Release-Gate: 4/4 PASS.
- `test_weapon` 68, `test_combat_db` 76 und `test_fx` 22 Checks: alle PASS, 0 Fehler.

## Ehrlich: Abstand zu GTA VI
- Es fehlen Sculpt-Details (Schrauben, Gravuren, Markierungen, Seriennummern als Decals), echte Hohlräume (Boolesche Ausschnitte) und handgemalte Abnutzung.
- Die Proportionen stimmen; die Schrotflinte ist noch eher schlicht.
- Messer, Baseballschläger, Granate und Molotow sind weiter einfache Formen (P2).
- Nur auf lavapipe und in Cycles geprüft; eine Aufnahme in der Hand auf einer GPU fehlt.
