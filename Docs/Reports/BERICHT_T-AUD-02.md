# Bericht T-AUD-02 – Audio an die offene Welt angeschlossen

**Stand:** 2026-12-11 · **Branch:** `claude/t-aud-02-world-audio` (setzt auf T-UI-02 auf) · **Status:** WIP / zur Prüfung (Bot 1 merged)

## Zuerst: Was niemand gehört hat

**Kein Mensch hat einen dieser Klänge im laufenden Spiel gehört.** Diese Maschine hat keine Soundkarte,
Godot läuft headless, die Ausgabe ist stumm. Der Test beweist die **Verdrahtung**: welche Stimme wann
angelegt, gewechselt und beendet wird. Er beweist **nicht**, dass Lautstärke, Mischung, Überblendung oder
Sirenen-Wechsel gut klingen. Vor dem Alpha muss die Eigentümerin oder ein Tester mit Kopfhörern
eine Runde spielen: Menü → Welt → Tag/Nacht → Regen → Verfolgung → WASTED. Die Hörliste steht unten.

## Ausgangslage (vorher)

`AudioDirector` konnte Straßen-Atmo, Regen, Sirenen und Verfolgungsmusik schon abspielen, aber **niemand
rief es in der offenen Welt auf**. Geprüft mit `git grep`: `start_ambience`, `set_siren` und `set_music`
wurden außerhalb des Directors nie aufgerufen. Musik startete nur der MissionManager. Die offene Welt LA/NY
hatte also keine Straßen-Atmo, keinen Regen-Klang, keine Sirenen an Streifenwagen und keine Musik im Menü.
Menüs gaben beim Bewegen und Drücken keinen Ton von sich.

## Was jetzt passiert

| Ereignis | Klang | Regel |
|---|---|---|
| Hauptmenü offen | `MUS_Menu_Theme` | Endet beim Verlassen des Menüs und läuft nie ins Spiel hinein. |
| Fokus wandert (Pad, Tastatur, Maus) | `UI_Hover` | Kein Ton beim ersten Fokus nach dem Start. |
| Knopf gedrückt | `UI_Click` | Der Zurück-Knopf spielt stattdessen `UI_Back`. |
| Eine Ebene zurück (B, Esc, Back) | `UI_Back` | Hauptmenü und Pausenmenü |
| Welt geladen | Straßen-Atmo `AMB_<Stadt>_Street_Day/Night` | Folgt der Uhrzeit (`TimeOfDay.darkness`, Hysterese 0,45/0,55) mit Überblendung. NY und LA getrennt. |
| Regen | Darüber `AMB_Rain_Light`, ab Intensität 0,7 `AMB_Rain_Heavy` | Ein Schauer beginnt leise und wird lauter, wie das Wetter selbst (Rampe 25 s). Hört er auf, blendet der Regen-Klang aus. |
| Neuer Fahndungsstern | `UI_Wanted` | Nur beim Anstieg |
| Fahndung > 0 | Verfolgungsmusik `combat` | Nach dem letzten Stern läuft sie noch 9 s (`combat_hold_s`) weiter und endet dann. Die Musik einer Story-Mission wird nie überschrieben. |
| Streifenwagen auf der Jagd | Sirene „Wail“ ab 35 m, „Yelp“ näher | Eine Sirene pro Wagen. Aus, wenn die Jagd endet, der Wagen Schrott ist oder der Spieler ihn fährt. |
| Geld erhalten | `UI_Cash` | Nur bei Zugewinn |
| WASTED / BUSTED | `MUS_Stinger_MissionFailed` | Die Verfolgungsmusik endet vorher. |
| Welt verlassen | Atmo, Regen und Verfolgungsmusik aus | – |

**Technik:**
- `Scripts/world/world_audio.gd` (`WorldAudio`) entscheidet nur, **was** spielt. `WorldRoot` legt es an,
  wie schon `RespawnSystem`. Die gebauten Welt-Szenen müssen dafür nicht neu gebaut werden.
- `AudioDirector` spielt. Es bekam Überblendung der Atmo, eine eigene Regen-Spur, `chase_music()`, und
  `set_siren()` mit Modus. Die alte Sirene wird umbenannt, bevor sie gelöscht wird, damit nie zwei
  „UW_Siren“ an einem Wagen hängen.
- `Scripts/ui/ui_sounds.gd` (`UISounds.wire()`) hängt die Menütöne an jedes fokussierbare Element.
  Der Director läuft mit `PROCESS_MODE_ALWAYS`, deshalb gibt es die Töne auch im Pausenmenü.

## Nachweis

`GodotProject/Tests/test_world_audio.gd`: **23/23 PASS**. Gegenprobe mit `UW_WORLD_AUDIO_SABOTAGE=1`
(WorldAudio verdrahtet nichts): **13 FAIL**, der Test prüft also das Verhalten. `test_audio.gd` bleibt grün.

Beim Schreiben des Tests gefunden und behoben: Lief eine Story-Mission mit ihrer „explore“-Musik und endete
eine Verfolgung, schaltete der Director auf **Stille** statt zurück auf die Missionsmusik. Jetzt merkt er
sich den Zustand vor der Jagd (`_pre_chase`). Eigene Prüfung im Test.

Nebenbei gefunden, **eigener Auftrag T-OW-10**: Wird ein Verkehrsauto von außen freigegeben, bricht
`TrafficSystem._physics_process` danach in jedem Frame ab (typisierte Zuweisung vor der Gültigkeitsprüfung).
Der gesamte Verkehr fährt und spawnt dann nicht mehr. Fix und Test liegen auf eigenem Branch.

| Prüfung | Ergebnis |
|---|---|
| Menü-Theme an, beim Verlassen aus | ✔ |
| Hover / Klick / Zurück im Menü | ✔ |
| Atmo startet mit der Welt, folgt Tag → Nacht → Mittag | ✔ |
| Schauer: erst leicht, bei Starkregen schwer, zurück zu leicht, aus | ✔ |
| Stern → `UI_Wanted` + Verfolgungsmusik | ✔ |
| Jeder jagende Streifenwagen hat eine Sirene; nah = Yelp; genau eine Sirene pro Wagen | ✔ |
| Jagd vorbei → Sirenen aus; Musik klingt 9 s aus, dann Stille (freies Spiel) bzw. zurück zur Missionsmusik | ✔ |
| Geld → `UI_Cash`; WASTED → Stinger; Welt verlassen → alles aus | ✔ |

## Hörliste für einen Menschen (offen)

1. Menü-Theme: Lautstärke gegenüber Klick und Hover. Ist der Hover-Ton beim schnellen Scrollen lästig?
2. Tag-Nacht-Überblendung (neues Bett in 2 s hoch, altes in 3 s aus): Hört man einen Sprung?
3. Regen über der Straße: Verdeckt Starkregen die Schritte? Die Regel aus dem Audio-Skill verlangt,
   dass Schritte mindestens 6 dB über dem Regen liegen. Das ist nicht gemessen.
4. Sirene Wail/Yelp: Ist der Wechsel bei 35 m hörbar abgehackt?
5. Verfolgungsmusik gegen Schüsse: Der Schuss des Spielers muss oben bleiben. Nicht gemessen.

## Ehrliche Lücken

- **Nichts gehört**, siehe oben. Pegel, Lautheit (LUFS) und Mischung sind in diesem Auftrag nicht gemessen.
  Es gibt noch keinen Master-Bus-Mitschnitt aus dem laufenden Spiel.
- Die Sirene springt hart zwischen Wail und Yelp, ohne Überblendung.
- Kein Doppler und keine Verdeckung durch Gebäude. Die Sirene ist ein positionierter 3D-Klang mit Godot-Abfall.
- Innenräume (`AMB_Interior_Garage`) werden in der offenen Welt noch nicht umgeschaltet. Es gibt dort
  noch keine betretbaren Innenräume.
- Die Klänge selbst sind die vorhandenen Platzhalter-Dateien aus `Data/Content/audio.json`.
  Neue Aufnahmen gehören zu einem eigenen Audio-Auftrag (Lizenz CC0/CC-BY).
