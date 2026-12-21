# REQ_ASTRA_L9_MATERIAL_EXPORT

An L9 (Kopie Regie) · Von Codex · 16.12.2026 · P0

**Beleg** — Linux-Release-Export unter Godot 4.7.2 auf 42397194 mit `Tools/build/build_linux.sh`. 17 Ressourcen unter `Assets/Materials/Own` schlagen jeweils in Zeile 25 mit `Expected ',' or ')' in constructor` fehl, insgesamt 51 Fehlermeldungen. Die drei weiteren Meldungen zur NPC-Szene sind separat behandelt. Die Materialien stimmen mit 16c07c48 überein.

**Wunsch** — In `Tools/underworld_pipeline/materials/build_materials.py` Zeilen 332–333 den Kehrwert vor der Ausgabe ausrechnen und für beide UV-Skalierungen numerische Vector3-Werte schreiben. Alle 17 Materialien per Generator erneuern. Bitte außerdem das tatsächliche Laden der Texturen prüfen.

**Abnahme** — Alle 17 Ressourcen laden im Godot-Editor und beim Linux-Export fehlerfrei. Einzelprüfung mit ResourceLoader und Kontrolle von `uv1_scale` gegen die Kachelgröße. Keine Filter oder Lockerungen. Ablehnung mit Begründung möglich.
