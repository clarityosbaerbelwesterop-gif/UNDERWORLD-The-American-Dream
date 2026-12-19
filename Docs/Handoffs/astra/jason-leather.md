# T-ART-01b · 19.12.2026, 15:19 MEZ · WIP

RTX wheel30 und CA_Jason_Turnaround_v01 verglichen. Eigene 1K-Karten, matte dunkelbraune Narbung, Abrieb an Kanten und Ellbogen. In `Tools/underworld_pipeline/characters/build_character.py:318` für `name == 'SK_Jason' and part_key == 'Jacket'` aus `underworld_pipeline.characters.jason_leather` die Funktion `build_jacket_material(gob, mspec, bnrm, bao)` statt `PBR.build_garment_material` aufrufen. Gemeinsamer Generator unverändert, bisher `bomber_nylon`.

Direkt auf vorhandener Quelle, Ausgabe in neue Kopie ab Repo-Wurzel:
```bash
source /opt/uw/kit/env.sh
out=$(mktemp -d /tmp/opencode/jason.XXXXXX)
UWP_CYCLES_DEVICE=OPTIX taskset -c 0,1 "$BLENDER" -b --factory-startup --python-exit-code 1 -t 2 --disable-autoexec "$PWD/Blender/Source/Characters/SK_Jason/SK_Jason.blend" --python "$PWD/Tools/underworld_pipeline/characters/jason_leather.py" -- "$out/SK_Jason.blend"
```
Cycles CPU Kopie erfolgreich. `Tools/underworld_pipeline/tests/test_jason_leather.py`: 6/6, Exit 0; `UW_JASON_LEATHER_SABOTAGE=1` Exit 1, 1 FAIL (Rauheit). OptiX, Export, Ingame und Freigabe offen.
