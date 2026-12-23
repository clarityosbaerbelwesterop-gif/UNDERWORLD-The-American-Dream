# Sampled instruments for the score (T-AUD-03)

`vsco2ce/` is cut from **VSCO 2: Community Edition** by Versilian Studios (Sam Gossner), with recordings by
Simon Dalzell and Ivy Audio. Licence: **CC0 1.0** (`LICENSE` of the source repository, read at the commit below).
Attribution is not required; the game's credits page names them anyway.

* Source: `https://github.com/sgossner/VSCO-2-CE`, commit `440300901dfe9275fd84e0b7763af1f8443ae62e`
* One `.ogg` per instrument (48 kHz stereo, all notes in a row) and `bank.json` (where each note starts, its
  measured pitch, dynamic layer and how long it needs to speak).
* Rebuild: `python -m underworld_pipeline.audio.sample_bank --source <clone>` (run in `Tools/`).

These files are build inputs, they are not shipped with the game: the game plays the rendered cues in
`Assets/Audio/Music/`.
