# T-BUILD-03 – unabhängige Exportdiagnose (16.12.2026)

Status: IN PROGRESS, Draft. Basis 62c9d35bd071b3eace674e578cfc46d24cc0ab14. Team-1 16c07c48 ist bereits in der Basis enthalten.
- CI 49812589831 (#74) und 49813241515 (#75) scheitern an facade albedo und export-all. Gleiche Fehler auf Team-1 CI 49693730198. Betroffene Modelle: SM_LA_Fence_Chainlink, SM_LA_NewspaperBox, SM_LA_Sign_Wall. Zuständigkeit L9, bestehende REQ_ASTRA_L9_COLLISION_EXPORT und REQ_L9_FACADE_ALBEDO; keine Doppelanforderung.
- Der Linux-Export wurde in beiden Läufen übersprungen; die 54 früheren Ressourcenfehler sind daher nicht erneut gemessen. REQ_ASTRA_L9_MATERIAL_EXPORT bleibt offen.
- #75: vier 1280x720 Forward Plus/lavapipe Frames erzeugt, REVIEW_FRAMES PASS, Artefakt ci-199 (17009767421). Keine Sichtprüfung oder Hardware-GPU-Abnahme.
- Änderung: Export läuft auch nach rotem Gate, sofern Toolchain und Audio erfolgreich sind und der Lauf nicht abgebrochen wurde. Originaler Exitcode bleibt erhalten. Rohlogs und Status separat im Artefakt. Keine Schwelle gelockert, keine fremden Assets geändert.
- Abnahme ausstehend: CI mit rotem Pipeline-Gate muss weiterhin rot sein und Exportstatus/Logs liefern. Danach Fehlerzahl und Ressourcen vergleichen. Kein Merge.
