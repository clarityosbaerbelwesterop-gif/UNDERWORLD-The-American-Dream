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
| Sam | the older boss, friendly and dangerous | `Sam_A.mp3` slow, deep, a British touch | `Sam_B.mp3` lighter, more British | `Sam_C.mp3` deepest, older | slow and warm, far from Jason |
| Marco Ruiz | friend and driver, 30s, talkative | `Marco_A.mp3` bright, quick | `Marco_B.mp3` younger, plainer | `Marco_C.mp3` warmer, a Spanish touch | the brightest of the leading men, so a talk with Jason is easy to follow |
| Dana Whitlock | FBI special agent | `Whitlock_A.mp3` firm, clear | `Whitlock_B.mp3` lower, warmer | `Whitlock_C.mp3` cooler, a British touch | authority without shouting |
| Lieutenant | Jason's partner in the Brooklyn business | `Lieutenant_A.mp3` dry, low | `Lieutenant_B.mp3` lower, livelier | `Lieutenant_C.mp3` very deep | businesslike, not a movie villain |

Not asked for but short enough to hear along: `Partner_game.mp3` (Jason's family, epilogue), `TiaRosa_game.mp3` (bakery,
Los Angeles jobs), `Patron_game.mp3` (La Hermandad), each as it is in the game.

## The whole cast
Every voice is a mix of two voices of the model, so nobody speaks with a stock voice. Pitch is measured on the finished
clips of the story (median, and the range of the middle 80 %).

| Voice | Mix | Shift | Pitch | Used for |
|---|---|---|---|---|
CAST_ROWS

Two voices for the whole street (a man, a woman, chosen by the body of the passer-by) is little: two people next to each other can
sound the same. `street_m2` and `street_f2` are prepared in `casting.json`, not spoken yet.

## Limits of this model
- One temper. It has no shouting, whispering or crying. "FBI! Nobody moves!", "Burn it all!" and "They're down!" are only faster
  and a little higher. These lines need an actor or another take most.
- Accents are borrowed (the Spanish touch of the Patron, Tía Rosa and the Contact comes from Spanish voices of the model).
