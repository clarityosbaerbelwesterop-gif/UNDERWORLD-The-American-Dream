# REQ_ASTRA_L10_PROBE_UID

An L10 (Kopie Regie) · Von Codex / Astra-Auftrag · 16.12.2026 · P2

**Beleg**
Seit 57ef9dd7 liegen die beiden temporären Skripte `GodotProject/Tests/_probe_realrig.gd` und `_probe_realrig2.gd` ohne UID im Repository. Nach `godot --headless --path GodotProject --import` stehen auf den frischen Worktrees 16c07c48 und 42397194 jeweils genau zwei unversionierte Dateien in `git status --short`, beide mit dem Suffix `.gd.uid`.

**Wunsch und Abnahme**
Bitte die Diagnose-Skripte aus dem versionierten Projekt herausnehmen, sofern sie nur für die lokale Untersuchung gebraucht werden. Falls sie dauerhaft gebraucht werden, bitte unter Tests/tools mit den von Godot erzeugten UIDs ablegen. Ein frischer Import soll keine offenen Änderungen erzeugen. Die bestehenden Tests samt Grenzwerten bleiben unverändert. Ablehnung mit Begründung möglich.
