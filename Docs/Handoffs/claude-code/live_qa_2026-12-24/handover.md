# Handover player 2 -> player 3
UTC 18:33 (24 Dec 2026). Pod stops 20:21:48. Game PAUSED, inputs released.
Story: Arrival is DONE (saved, $500). The Route was started, crate picked up, then soft lock (F-2-15), quit + continue: mission must be started again at its red marker.
Jason stands ON FOOT on the street at the junction x=-252 / z=84 (Los Angeles), $500, health 100, pistol 11/60, no star, game time about 18:00, NO objective text.
## READ FIRST: picture delay
`look`, `last`, `strip` can lag more than 10 s behind when the machine is loaded (measured; status does not show it). Use the undelayed raw stream instead:
  /tmp/claude-0/live/see.sh "<sequence>" <seconds back> <cols x rows> [tile width]   -> sends it, prints a clip and a picture sheet (true time)
  e.g. see.sh "+L3 ly=-1 8000" 9 4x2 480  ; see.sh "" 3 1x1 1100 = current full picture. If it prints "No such file", clip failed (deque error): try again.
## Way
World [x,z], x east, z south; streets run at x and z = -252,-168,-84,0,84,168. Start marker of The Route [-77,12] (sidewalk by the safehouse): from here north to z=0, east to x=-84, then 12 m south. Your own blue car may stand again at [-80,24] (facing north). Crate [-297,175] south sidewalk of the harbor street, buyer [245,-64], contact [-175,-222].
## Controls learned
- L3 sprint about 6 m/s, walk 4 m/s; with the crate no sprint. rx=1 590 ms = about 90 degrees. Run on the yellow middle line, not on the sidewalk (palms, poles stop you dead).
- Y gets in at the doors of a standing car. NEVER press Y next to a car that is driving: you get in but can neither drive nor get out (F-2-15). Take PARKED cars or your own.
- Car: 90 degree left = rt=0.7 lx=-0.9 1900. Stop with lt=0.8 600 lt=0 +RB 1200 -RB. Sam's car dies silently from bumps.
- Mission areas accept Jason on foot, except the delivery: the crate must be ON a car you drive (it loads itself when you get in).
## C-items
C1 not retested. C2 again (van interior). C3: soft lock F-2-15; F-2-3 withdrawn (picture delay). C4 confirmed (F-2-2, 2-4, 2-8, 2-11). C5 confirmed for the first two steps; buyer still open. C6 confirmed clearly. C7 F-2-7. C8 F-2-16 bad inside a mission, OK between missions. C9 sudden night/morning.
## Next three things
1. Start The Route again, take your own parked car at [-80,24] to the crate (drive slowly) and load it: does a normal car accept gas with the crate?
2. Drive to the buyer [245,-64]; test on foot without the car there (does anything explain what is missing?), then deliver, contact, home.
3. Repeat F-2-15 once with another moving traffic car (separately, after a save) to see if it is every car; then Dead Drop.
