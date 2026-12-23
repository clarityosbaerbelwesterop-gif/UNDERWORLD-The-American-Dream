# T-OW-22 – car radio and city map · PARTIAL

**Radio.** N / B (D-pad right / left in a car) turn the dial: six stations, five per city, and "off".
- 12 songs, 86–117 s, composed and rendered by `Tools/underworld_pipeline/audio/radio.py` (`uwp build-audio --only 'MUS_RAD_*'`). No samples, no outside material.
- `Scripts/audio/car_radio.gd`, child of `AudioDirector`. Stations run on while nobody listens, a car keeps its station, "off" stays off. Police car, motorcycle and plane have none. The score rests while the radio plays.
- Levels: −15.5 dB RMS (jazz −17), decoded peaks −2.3 to −4.9 dBFS. **Measured, not heard: nobody has listened to these songs.**
- `build_audio.write_ogg` writes long files in pieces; one 100 s buffer crashed libsndfile.
- Check: `test_car_radio` 14 PASS; sabotage `restart` FAIL (1), `score` FAIL (2), `city` FAIL (2).

**Map.** M (pad Back) opens the whole city; the world stands still.
- `Scripts/ui/city_map.gd`, created by `WorldRoot`. Zoom, drag, WASD / stick. Click or A sets the route, right click or X clears it. Signs with names: story, jobs, 234 / 40 shops, own car, hospital, police. EN / DE.
- `WorldHUD.waypoint` leads the GPS; a mission objective stays marked. The route ends 14 m from the point. Streets are the minimap's own drawing (`Minimap.paint_city`).
- Check: `test_city_map` 17 PASS through real key and mouse events; sabotage `mirror` FAIL (2), `open` FAIL (1). Seen in Forward+ on lavapipe (CPU), both cities.

- PROPOSED, owner review: station, song and artist names (`Data/Content/radio.json`).
- Open: a real gamepad, a listener, spoken hosts between the songs.
