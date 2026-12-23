"""Orchestra bank for the score (T-AUD-03): VSCO 2 Community Edition (Versilian Studios, CC0 1.0).

    python -m underworld_pipeline.audio.sample_bank --source <clone of sgossner/VSCO-2-CE>

Takes the notes the score needs, checks the pitch of every one by ear of the FFT, cuts the silence in
front, levels them and writes one .ogg per instrument plus bank.json into audio/samples/vsco2ce/.
The build of the music only reads that folder; the clone is needed for this step alone.
"""
import argparse
import glob
import json
import math
import os
import re

import numpy as np
import soundfile as sf
from scipy import signal as sps

from . import dsp as D

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "samples", "vsco2ce")
COMMIT = "440300901dfe9275fd84e0b7763af1f8443ae62e"
NOTE = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}
# name: (folder, octave offset of the file names, seconds kept, kind)
INSTRUMENTS = {
    "violins": ("Strings/Violin Section/susVib", 12, 6.5, "sus"),
    "violins_spic": ("Strings/Violin Section/Spic", 12, 0.9, "short"),
    "violins_trem": ("Strings/Violin Section/Trem", 12, 5.0, "sus"),
    "violas": ("Strings/Viola Section/susvib", 12, 6.5, "sus"),
    "violas_spic": ("Strings/Viola Section/spic", 12, 0.9, "short"),
    "celli": ("Strings/Cello Section/susvib", 12, 6.5, "sus"),
    "celli_spic": ("Strings/Cello Section/spic", 12, 1.0, "short"),
    "celli_pizz": ("Strings/Cello Section/pizzT", 12, 1.6, "short"),
    "bass": ("Strings/Solo Contrabass/SusVib", 12, 6.5, "sus"),
    "bass_pizz": ("Strings/Solo Contrabass/Pizz", 12, 2.2, "short"),
    "bass_spic": ("Strings/Solo Contrabass/Spic", 12, 1.0, "short"),
    "harp": ("Strings/Harp", 0, 5.0, "short"),
    "horn": ("Brass/F Horn/sus", 12, 5.0, "sus"),
    "horn_stac": ("Brass/F Horn/stac", 12, 0.9, "short"),
    "trombone": ("Brass/Tenor Trombone/sus", 12, 5.0, "sus"),
    "trombone_stac": ("Brass/Tenor Trombone/stac", 12, 0.9, "short"),
    "tuba": ("Brass/Tuba/sus", 12, 4.0, "sus"),
    "trumpet_mute": ("Brass/Trumpet/harmonM-sus", 12, 5.0, "sus"),
    "trumpet": ("Brass/Trumpet/sus", 12, 5.0, "sus"),
    "piano": ("Keys/Upright Nr1", 0, 9.0, "short"),
    "timpani": ("Percussion/Timpani", None, 3.5, "short"),
    "drum": ("VSCO 1 Percussion/drums/other/ethnic/giant", None, 3.0, "hit"),
    "bassdrum": ("VSCO 1 Percussion/drums/bass", None, 3.5, "hit"),
    "cymbal": ("VSCO 1 Percussion/varMetal/Cymbals/susp", None, 7.0, "hit"),
    "shaker": ("VSCO 1 Percussion/varWood/Camo's Shaker", None, 0.8, "hit"),
}
LOUD = {"ppp": 0, "pp": 1, "p": 2, "mp": 3, "mf": 4, "f": 5, "ff": 6, "fff": 7}
SKIP = re.compile(r"scrape|special|metal_1|FX|_fx|quiet|short|temp", re.I)


def pitch_cents(x, sr, midi):
    """Offset in cents of the sounding note from `midi`, and whether the octave of the name is right."""
    s = int(sr * 0.12) if len(x) > sr * 0.5 else 0
    y = x[s:s + int(sr * 1.2)]
    spec = np.abs(np.fft.rfft(y * np.hanning(len(y)), 1 << 19))
    step = sr / (1 << 19)

    def score(m):
        f0 = 440 * 2 ** ((m - 69) / 12)
        e = 0.0
        for h in range(1, 9):
            i, j = int(round(f0 * h / step)), int(round(f0 * (h - 0.5) / step))
            if i + 4 < len(spec):
                e += (np.max(spec[i - 3:i + 4]) - 0.8 * np.max(spec[max(0, j - 3):j + 4])) / h ** 0.3
        return e
    best = max((score(midi + oc + c / 100), oc, c) for oc in (-12, 0, 12) for c in range(-60, 61, 2))
    return best[2], best[1] == 0


def drum_pitch(x, sr):
    """Fundamental of a kettle drum as a MIDI number (between D2 and C4)."""
    y = x[int(sr * 0.1):int(sr * 1.6)]
    spec = np.abs(np.fft.rfft(y * np.hanning(len(y)), 1 << 19))
    f = np.fft.rfftfreq(1 << 19, 1 / sr)
    w = (f > 60) & (f < 270)
    return 69 + 12 * math.log2(f[w][np.argmax(spec[w])] / 440)


def env_db(x, ms=10):
    k = max(1, int(D.SR * ms / 1000))
    p = np.convolve(np.mean(x ** 2, axis=1), np.ones(k) / k, mode="same")
    return 10 * np.log10(p + 1e-12)


def cut(x, seconds, kind):
    """Trim to where the note starts, level it, and say how long it needs to speak."""
    e = env_db(x)
    ref = np.max(e[:D.n_of(2.5)]) if kind != "sus" else np.percentile(e[:D.n_of(3.0)], 75)
    st = max(0, int(np.argmax(e > ref - (22 if kind == "sus" else 30))) - D.n_of(0.004))
    x, e = x[st:st + D.n_of(seconds)], e[st:]
    lead = int(np.argmax(e > ref - 5)) / D.SR
    if kind == "sus":
        lvl = 10 * math.log10(np.mean(x[D.n_of(min(0.4, len(x) / D.SR * 0.3)):D.n_of(2.5)] ** 2) + 1e-12)
        x = x * D.db(-20 - lvl)
    else:
        x = x * D.db(-12 - np.max(env_db(x, 30)))
    return D.fade(x, 0.003, 0.25 if kind != "sus" else 0.1), min(lead, 0.35)


def layer(name):
    m = re.search(r"_v(\d)", name)
    if m:
        return int(m[1])
    m = re.search(r"_(ppp|pp|p|mp|mf|fff|ff|f)(_|\.)", name)
    return LOUD[m[1]] if m else 3


def build(source, only=None):
    from .build_audio import write_ogg
    os.makedirs(HERE, exist_ok=True)
    index = {"source": "https://github.com/sgossner/VSCO-2-CE", "commit": COMMIT, "licence": "CC0-1.0", "sr": D.SR, "instruments": {}}
    p = os.path.join(HERE, "bank.json")
    if only and os.path.isfile(p):
        index = json.load(open(p))
    for name, (folder, octave, seconds, kind) in INSTRUMENTS.items():
        if only and name not in only:
            continue
        rows, parts, at = [], [], 0
        for path in sorted(glob.glob(os.path.join(source, folder, "**", "*.wav"), recursive=True)):
            base = os.path.basename(path)
            if (kind == "hit" and SKIP.search(base)) or "Roll" in base:
                continue
            x, sr = sf.read(path, always_2d=True)
            if x.shape[1] == 1:
                x = np.repeat(x, 2, axis=1)
            midi, cents = 60, 0
            if octave is not None:
                m = re.search(r"_([A-G]#?)(\d)(_|\.)", base)
                midi = NOTE[m[1]] + 12 * (int(m[2]) + 1) + octave
                cents, right = pitch_cents(x.mean(axis=1), sr, midi)
                if not right and layer(base) > 1:
                    print("  octave?", base)
                if abs(cents) > 45 or (not right and layer(base) <= 1 and kind == "short"):
                    print("  dropped", base, cents, right)
                    continue
            elif name == "timpani":
                m = drum_pitch(x.mean(axis=1), sr)
                midi, cents = int(round(m)), int(round((m - round(m)) * 100))
            x = sps.resample_poly(x, D.SR // 300, sr // 300, axis=0) if sr != D.SR else x
            x, lead = cut(x, seconds, kind)
            rows.append({"midi": midi, "cents": int(cents), "layer": layer(base), "at": at, "n": len(x), "lead": round(lead, 3), "file": base})
            parts.append(x)
            gap = np.zeros((D.n_of(0.05), 2))
            parts.append(gap)
            at += len(x) + len(gap)
        write_ogg(os.path.join(HERE, name + ".ogg"), np.concatenate(parts))
        index["instruments"][name] = {"kind": kind, "notes": rows}
        print(f"{name:14s} {len(rows):3d} notes, {at / D.SR:6.0f} s, {os.path.getsize(os.path.join(HERE, name + '.ogg')) / 1e6:.1f} MB, "
              f"midi {min(r['midi'] for r in rows)}-{max(r['midi'] for r in rows)}")
    with open(p, "w") as f:
        json.dump(index, f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("--source", required=True)
    a.add_argument("--only", nargs="*")
    o = a.parse_args()
    build(o.source, o.only)
