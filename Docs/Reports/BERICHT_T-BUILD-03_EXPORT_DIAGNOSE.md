# T-BUILD-03 – unabhängige Exportdiagnose (16.12.2026)

Status: IN PROGRESS, Draft. Basis 62c9d35bd071b3eace674e578cfc46d24cc0ab14. Team-1 16c07c48 ist bereits in der Basis enthalten.
- CI 49812589831 (#74) und 49813241515 (#75) scheitern an facade albedo und export-all. Gleiche Fehler auf Team-1 CI 49693730198. Betroffene Modelle: SM_LA_Fence_Chainlink, SM_LA_NewspaperBox, SM_LA_Sign_Wall. Zuständigkeit L9, bestehende REQ_ASTRA_L9_COLLISION_EXPORT und REQ_L9_FACADE_ALBEDO; keine Doppelanforderung.
- Der Linux-Export wurde in beiden Läufen übersprungen; die 54 früheren Ressourcenfehler sind daher nicht erneut gemessen. REQ_ASTRA_L9_MATERIAL_EXPORT bleibt offen.
- #75: vier 1280x720 Forward Plus/lavapipe Frames erzeugt, REVIEW_FRAMES PASS, Artefakt ci-199 (17009767421). Keine Sichtprüfung oder Hardware-GPU-Abnahme.
- Änderung: Export läuft auch nach rotem Gate, sofern Toolchain und Audio erfolgreich sind und der Lauf nicht abgebrochen wurde. Originaler Exitcode bleibt erhalten. Rohlogs und Status separat im Artefakt. Keine Schwelle gelockert, keine fremden Assets geändert.
- Abnahme ausstehend: CI mit rotem Pipeline-Gate muss weiterhin rot sein und Exportstatus/Logs liefern. Danach Fehlerzahl und Ressourcen vergleichen. Kein Merge.

## 18.12.2026 · Nachprüfung auf dem Codex-Zweig

- CI #76, Lauf 49825305110, Job 153518507665. Das Gate blieb rot. Der unabhängige Export lief trotzdem und endete mit Status 6. #77, Lauf 49878962921, bestand den isolierten Test, übersprang aber nach dem Pipelinefehler den echten Export.
- Auf Basis #77 plus Teamstand a3226e3a wurden die Diagnose aus #76 und die fehlenden Prüffälle aus #74 zusammengeführt. Das alte Shell-Double erzeugt keine PCK und scheitert mit Status 5. Die Python-Suite erzeugt die externe PCK und prüft zusätzlich Signalabbruch, fehlende Startmeldungen, Laufzeitfehler und leere Binärdateien. Alle neun Testmethoden bestehen, einschließlich beider Negativkontrollen. Geschützte Gate-Dateien blieben unverändert.
- Echter Export mit Godot 4.7.2 und offiziellem Linux-Template auf 0c281a62. 51 Meldungen zu 17 Materialien, Status 6 vor Spielstart. Die drei früheren NPC-Fehler sind verschwunden. Separater vollständiger Test auf frischem Worktree stoppte beim Godot-Import mit Status 134.
- L9-Versuch in isolierter Kopie. Der Generator muss zusätzlich den Typ ORMMaterial3D ausgeben und die Normal Map aktivieren. Mit numerischen Vector3-Skalierungen, ORM und Normal Map bestanden 17/17 ResourceLoader-Prüfungen einschließlich Texturpfaden und Kachelgröße. Übernahme durch L9 offen.

## 18.12.2026 · Direkte Korrektur im Arbeitszweig

Auf Nutzerauftrag wurden die Fehler direkt im Generator und in allen 17 Materialdateien behoben. Der echte Linux-Export auf diesem Zweig bestand den Starttest mit 300 Frames. Zaun, Wandschild und Zeitungskasten bestehen den strengen Export einzeln. Der vollständige Export aller Blender-Quellen ohne Vorschaubilder bestand ebenfalls. Der CI-Aufruf verwendet für den Fassadentest die NumPy-Installation der Toolchain. Eine neue CI-Ausführung steht aus. Die früheren L9-Anfragen dokumentieren den damaligen Stand.
