# Bericht T-WPN-06 – Alle zehn Waffen spielbar, Inventar und Waffenwechsel

**Stand:** 2026-12-13 · **Branch:** `agents/claude-code` (gebaut 2026-12-11 auf T-AUD-02, am 2026-12-13 mit `agents/team-1` zusammengeführt) · **Status:** zur Prüfung (die Regie merged)

## Zuerst: Was nicht geprüft ist

- **Kein Bild geprüft.** Messer, Schläger, Schrotflinte, Gewehre und Granaten werden mit den Pistolen-Clips gehalten und abgefeuert. Eigene Clips für Langwaffen, Nahkampf und Wurf fehlen (Entscheidung E-3, Animationsquelle). Wie ein Wurf oder ein Schlag aussieht, hat niemand gesehen.
- **Nichts gehört.** Wurf, Explosion, Feuer und Treffer im Nahkampf sind nur verdrahtet. Der Rechner ist headless und hat keine Soundkarte.
- **Balance ist DRAFT.** Alle Werte stammen aus `Data/Content/combat.json` und sind dort unverändert. Ein Befund dazu steht unten.
- **Im laufenden Spiel besitzt der Spieler nur die Pistole.** Es gibt noch keine Aufnahme, keinen Waffenladen und keine Waffen von Gegnern. Das System ist fertig, die Quellen kommen mit **T-WPN-07**. Bis dahin ist der Wechsel nur im Test und über Spielstände erreichbar.

## Ausgangslage (vorher)

`combat.json` beschreibt seit T-DATA-01 zehn Waffen, und alle zehn Modelle sind gebaut (T-WPN-01 bis -05). Gespielt werden konnte aber nur eine Waffe.

| Lücke | Folge |
|---|---|
| `PlayerWeaponController` kannte genau eine `Weapon` und hatte weder Inventar noch Wechsel. | Es gab keine Taste und keinen Pad-Knopf für eine andere Waffe. |
| `Weapon._fire()` schoss immer einen Strahl pro Schuss. | `pellets: 8` der Schrotflinte wurde ignoriert. |
| | Messer und Schläger brauchten Munition und luden nach (Magazin 0). |
| | Granate und Molotow schossen wie eine Pistole mit 35 m Reichweite. |
| Felder `pellets`, `blast_radius` und `burn_dps` standen im JSON, aber nicht in `WeaponData`. | `CombatDB` ließ sie stillschweigend fallen. |
| Spielstände sicherten keine Waffen. | |

## Was jetzt passiert

### Inventar und Wechsel (`player_weapon_controller.gd`)

- **Inventar:** `owned` hält pro Waffe `{ammo, reserve}`. Es gibt die Funktionen `give(id, rounds)`, `take(id)` und `has_weapon(id)`.
  - `give` auf eine Waffe, die man schon besitzt, legt nur Munition dazu.
- **Reihenfolge nach Platz:**

  | Platz | Waffen |
  |---|---|
  | 1 | Nahkampf |
  | 2 | Pistolen |
  | 3 | MP |
  | 4 | Schrotflinte |
  | 5 | Gewehr |
  | 6 | Scharfschütze |
  | 7 | Wurfwaffen |

  Innerhalb eines Platzes wird nach id sortiert.
- **Tasten und Knöpfe:**
  - Mausrad / D-Pad rechts = nächste Waffe, Mausrad hoch / D-Pad links = vorige Waffe. Die Reihe läuft rundherum.
  - Die Tasten 1–7 wählen einen Platz. Ein zweiter Druck wechselt innerhalb des Platzes.
  - Alle neun Aktionen sind in den Einstellungen umbelegbar (Kontext „zu Fuß“). Sie werden nur über `setup_input_map.gd` angelegt (TD-010).
- **Ziehen dauert 0,3 s.** In dieser Zeit fällt kein Schuss.
- **Munition bleibt pro Waffe erhalten.** Ein Wechsel lädt nicht heimlich nach.
- Im Fahrzeug wird nicht gewechselt.
- Der Waffen-Knoten bleibt derselbe: Nur `data` wird getauscht, das Modell kommt aus der Waffen-Grammatik und sitzt am Hand-Sockel.
- **Spielstand:** `world_root.gd` sichert `weapons = {owned, current}` und lädt es wieder.
  - Beim Laden gewinnt die gesicherte Munition gegen die Munition der aktuell gehaltenen Waffe.
  - Alte Spielstände ohne `weapons` laden unverändert.

### Schrotflinte, Nahkampf, Wurf (`weapon.gd`)

- **Schrot:** `pellets` Strahlen pro Patrone, jeder mit eigener Streuung und eigener Distanz-Abnahme.
  - Effekte entstehen nur für die ersten drei Strahlen.
  - Der Schuss-Datensatz meldet den ersten Treffer und alle Kugeln unter `pellets`.
- **Nahkampf** (`_swing`):
  - Kein Magazin, kein Nachladen, nur die Taktung aus `rpm`.
  - Drei Strahlen aus Brusthöhe (Mitte und ±14°) bis `max_range`: Messer 1,6 m, Schläger 2,0 m.
  - Eine Trefferzone gewinnt gegen eine Wand.
  - Das Geräusch für die KI-Wahrnehmung ist kurz („melee“, 3–5 m).
- **Wurf** (`_throw` → `ThrownExplosive`, neu):
  - Ein Starrkörper mit Kugel von 7 cm und kontinuierlicher Kollision. Er trifft Welt und Fahrzeuge, nicht den Werfer.
  - Wurfgeschwindigkeit `clamp(sqrt(max_range · 9,8), 8, 24)`, 12° über der Blickrichtung.
  - Das Modell in der Hand verschwindet, wenn nichts mehr da ist, und das nächste wird nach 0,8 s gezogen.
  - Die **Granate** springt (Rückprall 0,25) und zündet nach 2,5 s.
  - Der **Molotow** zerbricht beim ersten Kontakt.
  - Nach 8 s wird alles entsorgt, was nicht gezündet hat.
- **Explosion** (`explosion.gd`, neu):
  - Sucht Trefferzonen in der Kugel `blast_radius` (Maske Trefferzonen).
  - Pro Ziel zählt nur die nächste Zone, gemessen an der Mitte ihrer Form, nicht am Ursprung des Knotens. Der liegt bei den Dummys auf Fußhöhe, und der Sichtstrahl lief dort in den Boden.
  - **Sichtlinie gegen die Welt:** Eine Wand schützt.
  - Schaden = `damage · falloff`: voll bis ¼ Radius, dann linear auf 0 am Rand.
  - Fahrzeuge bekommen Schaden über `apply_hit_damage`.
  - Effekt `FX_Explosion_Grenade` / `FX_Molotov` und Geräusch „explosion“ an die KI-Wahrnehmung.
- **Feuer** (Molotow): Eine Feuerzone brennt 6 s mit 0,75 × Radius. Alle 0,5 s nimmt sie `burn_dps · 0,5` von jedem Ziel darin (`FX_Fire`).

### HUD und Ton

- **HUD:** Der Waffenname steht über dem Munitionszähler.
  - Nahkampf zeigt keinen Zähler.
  - Wurfwaffen zeigen „x 4“ (Hand + Vorrat).
  - Feuerwaffen zeigen „Magazin / Vorrat“.
- **Ton:** `AudioDirector` spielt den „hit“-Eintrag einer Nahkampfwaffe bei einem bestätigten Treffer. Wurf- und Explosionsklänge kommen über die FX-Bindungen (T-AUD-01).

## Nachweise

**`Tests/test_weapon_arsenal.gd`: 47/47 PASS.** Ausgewählte Messwerte:

| Prüfung | Messwert |
|---|---|
| Alle zehn Waffen aus `combat.json` | bauen mit Modell und Klasse |
| Plätze 1–7 | korrekt |
| Pellets / Radius / Brand | 8 / 6,0 / 15,0 |
| Pistole → MP | MP gezogen mit vollem Magazin (30), Modell `WPN_SMG_01.glb` in der Hand |
| Während der 0,3 s Ziehzeit | kein Schuss |
| Zurück zur Pistole | 9 / 60 Schuss erhalten |
| Tasten 1 / 7 | Messer / Granate gezogen |
| Wechsel-Reihe | läuft rundherum |
| Im Auto | kein Wechsel |
| Schrotflinte auf 10 m | 8 Kugeln pro Patrone, 3 davon treffen; der Dummy verliert genau die Summe |
| Messer auf 1,1 m | 40 Schaden |
| Messer auf 4 m | Schwung ohne Treffer |
| Schläger auf 1,6 m | 35 Schaden |
| Granate | fliegt 9,0 m in 0,5 s, zündet nach 2,5 s, nächste Granate gezogen (1 + 3) |
| Granaten-Explosion | Dummy auf 1,5 m tot; Dummy auf 26 m unberührt; Dummy hinter einer Wand auf 4,6 m behält 100 HP |
| Molotow | zerbricht beim ersten Kontakt (40 Frames Flug), landet 1,6 m neben dem Ziel |
| Molotow-Feuer | Dummy im Feuer 53 → 23 HP; Feuer aus nach 6 s |
| Speichern / Laden | Messer, Pistole und Gewehr zurück; Gewehr mit 17 / 41; gesicherte Pistolenmunition gewinnt |

**Sabotage:** Mit `UW_ARSENAL_SABOTAGE=1` gilt:
- der Wechsel setzt die Munition nicht;
- eine Patrone feuert nur eine Kugel.

Ergebnis: **FAIL (4)**, wie gewollt:
- Pistole 12/60 statt 9/60;
- 1 Kugel statt 8;
- 1 Treffer;
- Gewehr 30/180 statt 17/41.

**Bestehende Tests gegen den neuen Code:** alle PASS.
- test_weapon, test_hud, test_settings, test_combat_db, test_ai, test_save, test_player_controller;
- test_audio, test_world_audio, test_mission, test_playthrough, test_respawn.

NPCs mit Schrotflinte feuern jetzt ebenfalls 8 Kugeln. test_ai und test_mission bleiben grün.

`Tests/run_all.sh` auf frischem Worktree: siehe `Docs/Handoffs/claude-code/T-WPN-06.md`.

## Befunde und Grenzen

1. **Schrotflinte auf 10 m schwach (Balance, DRAFT).**
   - Gemessen: 3 von 8 Kugeln treffen, zusammen 15,6 Schaden.
   - Ursachen in `combat.json`: Abnahme ab 5 m bis 18 m auf 0,15 und Streuung 4–5°.
   - Auf 3–5 m treffen fast alle Kugeln (rund 96 Schaden).
   - Vorschlag für `/balance-check`: `falloff_end` 25 m und `spread_aim` 3°. Nicht geändert, das ist Design.
2. **Keine Waffenquellen im Spiel.** Aufnahmen, Waffenladen, Waffen fallen lassen und Gegner, die Waffen verlieren: **T-WPN-07**.
3. **Waffenverlust bei Tod oder Festnahme** ist nicht umgesetzt. Bei GTA verliert man sie. Das ist eine Entscheidung der Eigentümerin, siehe unten.
4. **Kein Waffenrad.** Der Wechsel ist linear. Ein Rad mit Zeitlupe (gedrückt halten) ist eine UX-Aufgabe für später.
5. **Feuer breitet sich nicht aus** und entzündet keine Fahrzeuge. Die Brennzone ist ein fester Kreis.
6. **Explosion trifft keine Requisiten** und schiebt keine Körper weg (kein Impuls, keine Ragdoll).
7. **Mausrad im Umbelegen-Dialog:** Die Beschriftung „Mausrad“ ist nicht mit einem Menschen geprüft.

## Entscheidungen für die Eigentümerin

- **Waffenverlust bei Tod oder Festnahme:** ja wie GTA, oder behalten?
- **Startwaffen:** nur die Pistole wie jetzt, oder Pistole plus Messer?
- **Schrotflinten-Balance:** Vorschlag oben übernehmen?
