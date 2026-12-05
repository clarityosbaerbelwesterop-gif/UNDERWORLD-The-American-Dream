# Kapitel 1 in der offenen Welt – Missionsdesigns · **DRAFT – owner review**

Kanon: Master-Prompt §4.2 (Stationen 1–5). Alles Weitere sind **Vorschläge**: Orte im generierten Bezirk, Dialogzeilen, Belohnungen, Anzahl der Gegner. Daten: `GodotProject/Data/Missions/CH1_World_LA.json`; Code: `Scripts/world/story_missions.gd` auf dem bestehenden `MissionManager`.

## Ablauf
- **Station 1, M00 Arrival** (Hangar im Harbor District)
  1. Sam treffen.
  2. Begrüßung (Dialog).
  3. Sams Auto nehmen.
  4. Zur Bleibe in East Hollow fahren.
  - 500 $.
- **Station 2, M02 The Route**
  1. Stash vor dem Lagerhaus im Hafen holen (Kiste aufnehmen).
  2. Mit einem beliebigen Auto zum Käufer nach Downtown fahren; das Paket wird beim Einsteigen eingeladen.
  3. Übergabe (Dialog).
  4. Kontakt in Crestmont Hills treffen.
  5. Heimfahrt.
  - 1.500 $.
  - **Offen:** Das „Emerald Triangle“ im ländlichen Norden ist noch nicht gebaut. Der Kontakt erwähnt nur „up north“.
- **Station 3, M01 Dead Drop**
  - Bleibt das bestehende Level (Calloway Ave).
  - Der Story-Marker wechselt in die Szene. Nach MISSION PASSED schreibt `GameBoot` die Mission in den Welt-Speicherstand und kehrt in die Welt zurück.
- **Station 4, M04 The Raid** (Lagerhaus-Hof, Harbor)
  - Jason startet verwundet (65 % Gesundheit).
  - 5 FBI-Agenten; Special Agent Dana Whitlock ruft per Megafon (nur Untertitel).
  - Danach zum Fluchtauto, 3 Sterne, die Feds abhängen.
  - Die Polizei sucht an der letzten bekannten Position.
- **Station 5, M05 Wings: nicht gebaut.** Es braucht ein Flugmodell für `VH_Plane_Small_01`. Das ist der nächste Schritt.

## Offen für die Eigentümerin
- Missions-IDs und Nummerierung (§4.5); „M00/M02/M04“ sind Arbeitsnummern.
- Was mit Marco passiert. In M04 kommt er nicht vor, das ist eine bewusst offene Lücke.
- Dialogtexte (Ton, USK/PEGI), Belohnungen, Schwierigkeit der Razzia.
