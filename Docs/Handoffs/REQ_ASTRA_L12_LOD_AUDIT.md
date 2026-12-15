# REQ_ASTRA_L12_LOD_AUDIT

An L12 (Kopie Regie) · Von Astra-Auftrag / Codex · 15.12.2026 · P1

**Beleg**  
Godot 4.7.2, Skript aus 49a4fbd, unverändert in eb9c2d4d. In einer temporären Kopie von SK_Jason.glb beim ersten Primitive von SK_Jason_Beard_LOD1 die drei Felder material, attributes.TEXCOORD_0 und attributes.TANGENT entfernen und den JSON-Chunk mit korrekten GLB-Längen neu packen. In einem leeren Testprojekt nur diese Kopie unter Assets/Characters ablegen. Der Aufruf mit `--headless --path <Projekt> --script res://audit_lods.gd -- <anderer_Ordner>` meldet „0 of 1“ für den Standardordner und Exit 0. Das Originalasset wurde nicht verändert.

**Wunsch und Abnahme**  
In `GodotProject/Tests/tools/audit_lods.gd` Zeilen 24, 52, 123, 135 und 153 die Argumente nach `--` mit get_cmdline_user_args auswerten, bei fehlenden Verzeichnissen scheitern und ganzzahlige JSON-Zahlen auch als float annehmen. Das defekte Einzelmodell muss mit Exit 1 und allen drei fehlenden Attributen gemeldet werden. Bitte das echte Jason-Modell erneut separat prüfen. Keine Baseline ändern. Ablehnung mit Begründung möglich.

Kontrollversuch außerhalb des Repos mit geändertem Argumentzugriff und Zahlentypen unter Godot 4.7.2. Die defekte Kopie meldet alle drei Fehler an SK_Jason_Beard_LOD1 (Exit 1). Das einzelne Original aus 0cfddc68 meldet 0 von 1 (Exit 0). Das ist kein Sichttest.
