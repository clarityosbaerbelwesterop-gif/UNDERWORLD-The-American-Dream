# T-AUD-04: casting of the voices (DRAFT for the owner)

**Measured, not heard.** No human has listened to any of this. The picks below were made from the character texts, from
the model's own descriptions of its voices and from measured pitch and pace. The owner is the first listener.

## How to listen and choose
Every MP3 with a letter has the same two lines of that character, spoken by three different voices: **A is in the game now**.
Tell us for example "Jason B, Sam A". A change costs only the lines of that character: put the voice from
`candidates` into `voices` in `Tools/voice/casting.json` and run `Tools/voice/build_voices.py`.

| Character | Who he or she is | A (in the game) | B | C | Why A |
|---|---|---|---|---|---|
| Jason | protagonist, dry, few words | `Jason_A.mp3` calm, low middle | `Jason_B.mp3` rougher, a little deeper | `Jason_C.mp3` younger, softer | he has most of the lines; the plainest of the three should carry best |
| Sam | the older boss, friendly and dangerous | `Sam_A.mp3` slow, heavy, a British touch | `Sam_B.mp3` lighter, more British | `Sam_C.mp3` deepest, older | the slowest of the leading people, with the biggest body |
| Marco Ruiz | friend and driver, 30s, talkative | `Marco_A.mp3` quick, light | `Marco_B.mp3` younger, plainer | `Marco_C.mp3` warmer, a Spanish touch | a fifth quicker than Jason, so a talk between the two is easier to follow |
| Dana Whitlock | FBI special agent | `Whitlock_A.mp3` firm, clear | `Whitlock_B.mp3` lower, warmer | `Whitlock_C.mp3` cooler, a British touch | authority without shouting |
| Lieutenant | Jason's partner in the Brooklyn business | `Lieutenant_A.mp3` dry, low | `Lieutenant_B.mp3` lower, livelier | `Lieutenant_C.mp3` very deep | businesslike, not a movie villain |

Not asked for but short enough to hear along: `Partner_game.mp3` (Jason's family, epilogue), `TiaRosa_game.mp3` (bakery,
Los Angeles jobs), `Patron_game.mp3` (La Hermandad), each as it is in the game.

## The whole cast
Every voice is a mix of two voices of the model, so nobody speaks with a stock voice. Pitch is measured on the finished
clips (median, and the range of the middle 80 %), with the pace. Shift = pitch and body size together, in semitones.

| Voice | Mix of | Shift | Measured pitch and pace | Used for |
|---|---|---|---|---|
| Jason | am_michael 65 % + am_adam 35 % | -1.0 | 115 Hz (92-141), 14.3 letters/s | 57 lines: protagonist |
| Sam | am_fenrir 65 % + bm_lewis 35 % | -3.0 | 119 Hz (83-163), 12.4 letters/s | 8 lines: boss, 8 story lines |
| Marco | am_puck 80 % + am_liam 20 % | +0.5 | 118 Hz (97-172), 17.4 letters/s | 3 lines: Dead Drop, Rosa's ledger |
| Whitlock | af_kore 50 % + af_bella 50 % | -0.5 | 175 Hz (145-229), 16.1 letters/s | 5 lines: FBI |
| Lieutenant | am_liam 50 % + am_adam 50 % | -2.0 | 111 Hz (86-160), 16.1 letters/s | 6 lines: Brooklyn |
| Patron | em_alex 60 % + bm_george 40 % | -3.0 | 115 Hz (92-151), 12.5 letters/s | 2 lines: La Hermandad |
| Partner | af_heart 80 % + af_aoede 20 % | +0.0 | 204 Hz (169-261), 17.1 letters/s | 2 lines: epilogue |
| Dre | am_liam 60 % + am_puck 40 % | -0.5 | 117 Hz (91-170), 15.7 letters/s | 2 lines: Brooklyn |
| Ozzie | bm_lewis 50 % + am_puck 50 % | -2.5 | 99 Hz (77-128), 14.8 letters/s | 1 line: cab garage |
| Landlord | bm_george 50 % + bm_lewis 50 % | -1.0 | 126 Hz (95-146), 11.4 letters/s | 1 line: Brooklyn |
| Contact | em_alex 50 % + am_michael 50 % | -2.0 | 113 Hz (92-140), 17.0 letters/s | 1 line: in the hills, Los Angeles |
| Buyer | bm_daniel 50 % + am_eric 50 % | -0.5 | 140 Hz (112-167), 15.1 letters/s | 1 line: Los Angeles |
| Buyer_NY | am_liam 50 % + bm_lewis 50 % | -1.0 | 122 Hz (86-158), 15.8 letters/s | 1 line: another buyer, Brooklyn |
| Crew_A | am_adam 50 % + am_fenrir 50 % | +0.0 | 136 Hz (100-174), 19.0 letters/s | 2 lines: bank job |
| Cuervo | em_santa 50 % + am_fenrir 50 % | -1.5 | 152 Hz (107-174), 15.2 letters/s | 1 line: the farm |
| Guard | em_alex 50 % + am_adam 50 % | -4.0 | 100 Hz (84-126), 13.7 letters/s | 1 line: La Hermandad |
| Tía Rosa | ef_dora 60 % + af_kore 40 % | -1.5 | 150 Hz (119-207), 16.3 letters/s | 6 lines: bakery jobs |
| Mechanic | am_adam 50 % + bm_george 50 % | -2.0 | 119 Hz (94-145), 15.6 letters/s | 6 lines: garage jobs |
| Dealer | am_eric 50 % + am_liam 50 % | -2.5 | 126 Hz (93-174), 17.5 letters/s | 5 lines: dealer jobs |
| Runner | am_puck 50 % + am_eric 50 % | +1.0 | 137 Hz (100-198), 18.7 letters/s | 2 lines: dealer jobs |
| Fare | af_sarah 60 % + af_bella 40 % | +0.5 | 204 Hz (157-269), 18.4 letters/s | 4 lines: cab passengers |
| street_m | am_michael 50 % + am_puck 50 % | -0.5 | 119 Hz (93-144), 16.5 letters/s | 46 lines: every man on the street |
| street_f | af_heart 50 % + af_sarah 50 % | +0.0 | 203 Hz (154-276), 15.9 letters/s | 46 lines: every woman on the street |

Two voices for the whole street (a man, a woman, chosen by the body of the passer-by) is little: two people next to each other can
sound the same. `street_m2` and `street_f2` are prepared in `casting.json`, not spoken yet.

## Listen for this first
- **Jason, Sam and Marco have nearly the same measured pitch** (115, 119 and 118 Hz). They differ in pace, body size and timbre.
  Whether that is enough to tell them apart with closed eyes is exactly what a machine cannot say. If not: `Sam_C` and `Marco_B`.

## Limits of this model
- One temper. It has no shouting, whispering or crying. "FBI! Nobody moves!", "Burn it all!" and "They're down!" are only faster
  and a little higher. These lines need an actor or another take most.
- Accents are borrowed (the Spanish touch of the Patron, Tía Rosa and the Contact comes from Spanish voices of the model).
