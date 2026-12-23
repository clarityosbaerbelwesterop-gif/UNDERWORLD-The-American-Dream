"""The score (T-AUD-03): one tune, D minor, that belongs to Jason, and everything else made from it.

THEME climbs from the fifth, reaches for the sixth and falls back home: eight bars, singable, plain. It
opens the game on a piano, stands behind him in the streets of Los Angeles on a muted trumpet and in
Brooklyn over a double bass, drives the chase in the horns and ends the story in the strings.
Orchestra: VSCO 2 CE samples (CC0, orchestra.py). Drums, 808, electric piano and guitar: synthesized
(music.py, radio.py). Nothing here was heard by a person before it was committed; see the handoff.
"""
import math

import numpy as np

from . import dsp as D
from . import music as M
from . import orchestra as O
from . import radio as R

F = M.midi_hz
D4 = 62
# (beat, beats, midi)
THEME = [(0, 1, 57), (1, 2, 62), (3, .5, 64), (3.5, .5, 65), (4, 2, 64), (6, 1, 60), (7, 1, 57),
         (8, 1, 58), (9, 2, 62), (11, .5, 60), (11.5, .5, 58), (12, 3, 57),
         (16, 1, 57), (17, 2, 62), (19, 1, 65), (20, 2, 69), (22, 1, 67), (23, 1, 65),
         (24, 1.5, 64), (25.5, .5, 65), (26, 1, 67), (27, 1, 61), (28, 4, 62)]
SECOND = [(b - 16, l, m) for b, l, m in THEME[12:]]                              # its answer, bars 5-8
CHORDS = ["Dm", "Am", "Bb", "F", "Dm", "Bb", "A7", "Dm"]
SEVENTHS = ["Dm9", "Am7", "Bbmaj7", "Fmaj7", "Dm9", "Bbmaj7", "A7", "Dm9"]          # the same road at street level
BRIDGE = [(0, 1.5, 65), (1.5, .5, 67), (2, 2, 69), (4, 1.5, 72), (5.5, .5, 70), (6, 2, 69), (8, 1, 70), (9, 1, 69), (10, 1, 67), (11, 1, 65),
          (12, 3, 64), (15, 1, 65), (16, 1.5, 65), (17.5, .5, 67), (18, 2, 69), (20, 1.5, 74), (21.5, .5, 72), (22, 2, 70),
          (24, 2, 69), (26, 1, 67), (27, 1, 64), (28, 2, 61), (30, 2, 64)]
BRIDGE_CHORDS = ["Bb", "F", "Gm", "C", "Bb", "Gm", "Asus", "A7"]
HEAD = [(0, 1, 57), (1, 2, 62), (3, .5, 64), (3.5, .5, 65), (4, 4, 64)]          # the call: enough to know him by
NY_TURN = [(0, 1, 70), (1, 2, 74), (3, 1, 72), (4, 2, 70), (6, 2, 67)]
PIANO_TURN = [(0, 1, 58), (1, 2, 62), (3, .5, 60), (3.5, .5, 58), (4, 4, 57)]


def root(sym, lo=36):
    pc = R.chord(sym)[0]
    return lo + (pc - lo) % 12


def clear(notes, at, beats, tunes):
    """Leaves out what would sit a semitone beside a held melody note; tunes: [(melody, its first beat, transposition)]."""
    def free(m):
        for tune, start, up in tunes:
            for b, l, n in tune:
                if min(at + beats, start + b + l) - max(at, start + b) >= 0.9 and abs(n + up - m) in (1, 13):
                    return False
        return True
    return [m for m in notes if free(m)]


def strings(k, prog, bar, bars_each=1, vel=0.45, bus="strings", high=True, low=True, gain=1.0, tunes=()):
    """Four parts that move as little as they can: basses root, celli root and fifth, violas and violins the chord."""
    mid = top = None
    for i, c in enumerate(prog):
        at, beats = (bar + i * bars_each) * 4, bars_each * 4
        r = root(c)
        fifth = r + R.chord(c)[1][2] if len(R.chord(c)[1]) > 2 else r + 7
        if low:
            k.play(bus, "bass", r if r < 41 else r - 12, at, beats, vel, 0.8 * gain, 0.25)
            k.play(bus, "celli", clear([r + 12, fifth if fifth > r + 5 else fifth + 12], at, beats, tunes), at, beats, vel, 0.7 * gain, 0.18)
        mid = R.voiced(c, 58, mid)
        k.play(bus, "violas", clear(mid[:2], at, beats, tunes), at, beats, vel, 0.7 * gain, 0.05)
        if high:
            top = R.voiced(c, 70, top)
            k.play(bus, "violins", clear(top[-2:], at, beats, tunes), at, beats, vel, 0.65 * gain, -0.22)


def ostinato(k, prog, bar, vel=0.5, gain=1.0, pattern=(0, 7, 12, 7, 15, 12, 7, 12), step=0.5, bus="spic", high=False):
    """Bows bouncing on the string: root, fifth, octave, minor third on top (major where the chord is)."""
    for i, c in enumerate(prog):
        r = root(c, 38)
        third = R.chord(c)[1][1] if len(R.chord(c)[1]) > 2 else 7
        for j in range(int(4 / step)):
            iv = pattern[j % len(pattern)]
            iv = 12 + third if iv == 15 else iv
            b = (bar + i) * 4 + j * step
            v = vel + (0.18 if j % (1 / step * 2) == 0 else 0.0)
            k.play(bus, "celli_spic", r + iv, b, step * 0.9, v, gain, 0.15, loose=0.004)
            if high:
                k.play(bus, "violas_spic", r + iv + 12, b, step * 0.9, v, gain * 0.8, -0.05, loose=0.004)
                if j % 2 == 0:
                    k.play(bus, "violins_spic", r + iv + 24, b, step * 0.9, v, gain * 0.6, -0.2, loose=0.004)


def shimmer(k, prog, bar, each, vel=0.25, gain=0.5, centre=76):
    """Violins trembling on two notes of the chord."""
    top = None
    for i, c in enumerate(prog):
        top = R.voiced(c, centre, top)
        k.play("strings", "violins_trem", top[-2:], (bar + i * each) * 4, each * 4 - 0.2, vel, gain, -0.22)


def hit(k, bus, x, beat, gain=1.0, pan=0.0):
    k.put(bus, x, beat * k.beat, gain, pan)


def big_drums(k, bar, bars, hits, bus="drums", gain=1.0):
    """hits: [(beat in the bar, velocity)] on the large skin drum, the bass drum under the first."""
    for b in range(bars):
        for at, v in hits:
            k.play(bus, "drum", 60, (bar + b) * 4 + at, 1.5, v, gain, k.rng.uniform(-0.25, 0.25))
            if at == 0:
                k.play(bus, "bassdrum", 60, (bar + b) * 4, 2.5, v * 0.9, gain * 0.9)


def beat_kit(k, bar, bars, kick, snare, hats=2, swing=0.0, gain=1.0, ghost=0.0, bus="kit"):
    """The street under the orchestra: kick and snare lists in beats, hats per beat."""
    rng = k.rng
    for b in range(bars):
        at = (bar + b) * 4
        for p in kick:
            hit(k, bus, M.kick(rng, 0.85), at + p, 0.62 * gain)
        for p in snare:
            hit(k, bus, M.snare(rng), at + p + 0.02, 0.38 * gain, 0.04)
            k.play(bus, "drum", 60, at + p, 0.5, 0.35, 0.25 * gain)
        for h in range(4 * hats):
            p = h / hats + (swing if h % 2 else 0.0)
            hit(k, bus, D.lp(M.hat(rng), 11000), at + p, gain * (0.10 if h % hats else 0.17) * rng.uniform(0.75, 1.1), 0.28)
        if ghost and rng.random() < ghost:
            hit(k, bus, M.snare(rng), at + 3.75, 0.10 * gain)


def sub(k, prog, bar, pattern, gain=0.5, bars_each=1, glide=False):
    """808: pattern [(beat, beats)] on the root."""
    for i, c in enumerate(prog):
        f = F(root(c, 29))
        for b in range(bars_each):
            for j, (p, l) in enumerate(pattern):
                x = M.sub808(f, l * k.beat, f * 1.5 if glide and j == 0 else None)
                hit(k, "sub", D.lp(D.saturate(x, 1.6), 700), (bar + i * bars_each + b) * 4 + p, gain)


def cymbal(k, bar, vel=0.4, beats=6, bus="cym"):
    k.play(bus, "cymbal", 60, bar * 4, beats, vel)


def rise(k, bar, beats=4, gain=0.5):
    x = M.riser(k.rng, beats * k.beat)
    hit(k, "cym", D.lp(D.to_stereo(x, 0.9), 7000), bar * 4 - beats, gain * 0.5)


def keys(k, prog, bar, pattern, vel=0.6, centre=62, gain=1.0, bus="keys", tunes=()):
    """Electric piano: pattern [(beat, beats)] per bar."""
    prev = None
    for i, c in enumerate(prog):
        prev = R.voiced(c, centre, prev)
        for p, l in pattern:
            now = clear(prev, (bar + i) * 4 + p, l, tunes)
            k.score += [(bus, "epiano", m, (bar + i) * 4 + p, l) for m in now]
            x = sum(R.epiano(k.rng, F(m), l * k.beat + 0.3, vel) for m in now) / len(prev)
            hit(k, bus, D.to_stereo(x, 0.35), (bar + i) * 4 + p, gain)


MIX = {  # bus: (dB, hall, high pass, low pass)
    "strings": (0.0, 0.50, 45, 9000), "tune": (2.5, 0.42, 70, 10500), "piano": (1.0, 0.36, 40, 12000), "spic": (-1.5, 0.30, 70, 10000),
    "brass": (0.0, 0.42, 45, 8500), "drums": (1.0, 0.30, 32, 9000), "timp": (-1.0, 0.36, 40, 6000), "cym": (-10.0, 0.40, 300, 9500),
    "harp": (-3.0, 0.50, 90, 10000), "kit": (0.0, 0.07, 48, 13000), "sub": (-6.0, 0.0, 34, 900), "mute": (1.0, 0.45, 160, 3800), "keys": (-4.0, 0.22, 90, 7000),
    "synth": (-6.0, 0.45, 90, 6500), "guitar": (-7.0, 0.20, 110, 6000), "pizz": (0.0, 0.28, 36, 8000),
}


WRITTEN = []                       # the notes of the last cue (orchestra.rubs reads them)


def levels(**over):
    out = dict(MIX)
    for name, gain in over.items():
        out[name] = (gain,) + MIX[name][1:]
    return out


# ------------------------------------------------------------------------------------------- cues
def theme(rng=None):
    """Title: piano alone, then the strings, the bridge, everybody; and back to the piano. 72 BPM, 40 bars."""
    k = O.Desk(72, 40, 11)
    WRITTEN[:] = [k.score]
    k.play("strings", "bass", 38, 0, 16, 0.35, 0.8, 0.2)
    k.play("strings", "celli", [50, 57], 0, 16, 0.3, 0.7, 0.15)
    k.play("strings", "violins_trem", 74, 8, 8, 0.2, 0.35, -0.2)
    for b in range(4):
        for i, m in enumerate((62, 69, 74, 76, 74, 69)):
            k.play("harp", "harp", m, b * 4 + i * 0.5, 2.0, 0.4 + 0.02 * b, 0.8, -0.2 + 0.08 * i)
    cymbal(k, 3, 0.15, 5)
    # A: he alone
    k.line("piano", "piano", THEME, 16, 0.42)
    k.line("piano", "piano", THEME, 16, 0.28, up=-12, gain=0.55)
    for i, c in enumerate(CHORDS):
        r = root(c, 38)
        for j, iv in enumerate((0, 7, 12, 7)):
            k.play("piano", "piano", r + iv, 16 + i * 4 + j, min(2.0, 4 - j), 0.26, 0.8)
    strings(k, CHORDS, 4, vel=0.22, high=False, gain=0.8, tunes=[(THEME, 16, 0), (THEME, 16, -12)])
    # A': violas and celli sing
    k.line("tune", "celli", THEME, 48, 0.55, gain=0.9, pan=0.12)
    k.line("tune", "violas", THEME, 48, 0.5, gain=0.7, pan=-0.05)
    strings(k, CHORDS, 12, vel=0.36, tunes=[(THEME, 48, 0)])
    for i, c in enumerate(CHORDS):
        tri = R.voiced(c, 67)
        for j in range(8):
            k.play("harp", "harp", tri[j % len(tri)] + (12 if j % 4 == 3 else 0), 48 + i * 4 + j * 0.5, 1.5, 0.38, 0.7, 0.25 * math.sin(j))
        k.play("pizz", "bass_pizz", root(c, 29), 48 + i * 4, 2, 0.55)
    big_drums(k, 12, 8, [(0, 0.22), (2.5, 0.15)], gain=0.7)
    # B: the way up
    k.line("tune", "violins", BRIDGE, 80, 0.62, gain=0.9, pan=-0.15)
    k.line("brass", "horn", [(0, 4, 58), (4, 4, 57), (8, 4, 58), (12, 4, 60), (16, 4, 62), (20, 4, 62), (24, 4, 62), (28, 4, 61)], 80, 0.4, gain=0.6, pan=0.2)
    strings(k, BRIDGE_CHORDS, 20, vel=0.48, tunes=[(BRIDGE, 80, 0)])
    ostinato(k, BRIDGE_CHORDS, 20, 0.34, 0.65)
    big_drums(k, 20, 4, [(0, 0.4), (1.5, 0.25), (3, 0.3)])
    big_drums(k, 24, 4, [(0, 0.5), (1.5, 0.35), (2.5, 0.3), (3, 0.4), (3.5, 0.45)])
    sub(k, BRIDGE_CHORDS, 20, [(0, 3.5)], 0.3)
    rise(k, 28, 8, 0.7)
    k.play("timp", "timpani", 45, 108, 1, 0.5)
    for i in range(8):
        k.play("timp", "timpani", 45, 110 + i * 0.25, 0.5, 0.3 + 0.07 * i)
    # A'': everybody
    cymbal(k, 28, 0.85, 7)
    k.line("tune", "violins", THEME, 112, 0.85, up=12, gain=1.0, pan=-0.18)
    k.line("tune", "violas", THEME, 112, 0.8, gain=0.7)
    k.line("brass", "horn", THEME, 112, 0.8, gain=1.0, pan=0.2)
    strings(k, CHORDS, 28, vel=0.72, tunes=[(THEME, 112, 0), (THEME, 112, 12)])
    prev = None
    for i, c in enumerate(CHORDS):
        prev = R.voiced(c, 53, prev)
        k.play("brass", "trombone", clear(prev, 112 + i * 4, 3.8, [(THEME, 112, 0)]), 112 + i * 4, 3.8, 0.62, 0.6, 0.3)
        k.play("brass", "tuba", root(c, 29), 112 + i * 4, 3.6, 0.6, 0.6, 0.1)
        k.play("timp", "timpani", root(c, 41), 112 + i * 4, 2, 0.7)
    ostinato(k, CHORDS, 28, 0.5, 0.9, high=True)
    big_drums(k, 28, 7, [(0, 0.8), (1.5, 0.45), (2.5, 0.5), (3, 0.6), (3.5, 0.5)])
    beat_kit(k, 28, 7, (0, 2.5), (1, 3), 2, gain=0.55)
    sub(k, CHORDS, 28, [(0, 1.4), (2.5, 1.2)], 0.42)
    # home
    big_drums(k, 35, 1, [(0, 0.7)])
    strings(k, ["Dm", "Am", "Bb", "A7"], 36, vel=0.28, gain=0.85, tunes=[(HEAD, 144, 0)])
    k.line("piano", "piano", HEAD, 144, 0.36)
    k.line("piano", "piano", [(0, 1, 58), (1, 2, 62), (3, 1, 60), (4, 4, 57)], 152, 0.3)
    return k.mix(levels(tune=3.0), 2.9, -18.0, 1.6)


LA_PROG = ["Dm9", "G9", "Bbmaj7", "A7"]
NY_PROG = ["Dm9", "Bbmaj7", "Gm9", "A7b9"]


def la_day(rng=None):
    """Los Angeles by day, on a job: warm, unhurried, something under it. 92 BPM, 32 bars."""
    k = O.Desk(92, 32, 21)
    WRITTEN[:] = [k.score]
    prog = LA_PROG * 2 + SEVENTHS + ["Bbmaj7", "Fmaj7", "Gm9", "C9", "Bbmaj7", "Gm9", "A7", "A7"] + ["Dm9", "Am7", "Bbmaj7", "A7"] + LA_PROG
    keys(k, prog, 0, [(0, 1.4), (1.75, 1.0), (3.5, 0.4)], 0.55, tunes=[(THEME, 32, 12), (BRIDGE, 64, 0), (PIANO_TURN, 104, 12)])
    for i, c in enumerate(prog):
        r = root(c, 29)
        for p, l, up, v in ((0, 0.9, 0, 1.0), (1.5, 0.4, 0, 0.7), (1.75, 0.6, 12, 0.6), (2.75, 0.5, 7, 0.7), (3.5, 0.4, 10 if "7" in c or "9" in c else 12, 0.7)):
            hit(k, "pizz", R.bass_note(k.rng, F(r + up), l * k.beat, "synth"), i * 4 + p, 0.34 * v)
        if i >= 4:                                                  # muted guitar, off the beat
            v3 = R.voiced(c, 64)
            for p in (0.5, 1.5, 2.25, 2.5, 3.5):
                x = sum(R.string(k.rng, F(m), 0.13, 0.5, 0.985) for m in v3) / 3
                hit(k, "guitar", x, i * 4 + p, 0.8 if p != 2.25 else 0.5, -0.45)
    beat_kit(k, 0, 24, (0, 1.75, 2.5), (1, 3), 4, swing=0.03, gain=0.75, ghost=0.4)
    beat_kit(k, 28, 4, (0, 1.75, 2.5), (1, 3), 4, swing=0.03, gain=0.75, ghost=0.4)
    for b in range(24):
        for j in range(8):
            k.play("cym", "shaker", 60, b * 4 + j * 0.5 + (0.03 if j % 2 else 0), 0.3, 0.5 if j % 2 else 0.35, 2.2, -0.35)
    # his tune, thrown away on a muted trumpet, then answered by the strings
    k.line("mute", "trumpet_mute", THEME, 32, 0.56, up=12, gain=0.8, pan=0.22)
    strings(k, prog[16:24], 16, vel=0.36, low=False, gain=0.8, tunes=[(BRIDGE, 64, 0)])
    k.line("tune", "violins", BRIDGE, 64, 0.42, gain=0.6, pan=-0.2)
    strings(k, prog[24:28], 24, vel=0.3, gain=0.8, tunes=[(PIANO_TURN, 104, 12), (HEAD, 96, 12)])
    k.line("piano", "piano", HEAD, 96, 0.4, up=12)
    k.line("piano", "piano", PIANO_TURN, 104, 0.38, up=12)
    rise(k, 28, 4, 0.4)
    return k.mix(levels(strings=-3.0, pizz=1.0, tune=0.5, kit=-1.0), 1.7, -18.5, 1.8)


def la_night(rng=None):
    """Los Angeles at night: sub, cold pads, a cello that knows the tune. 80 BPM, 24 bars."""
    k = O.Desk(80, 24, 22)
    WRITTEN[:] = [k.score]
    prog = (["Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A7", "A7"] + ["Dm", "Dm", "Am", "Am", "Bb", "Bb", "F", "F"]
            + ["Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A7", "A7"])
    for i in range(0, 24, 2):
        fr = [F(m) for m in R.voiced(prog[i], 57)]
        x = M.pad(k.rng, fr, k.beat * 8.4, 900 + 500 * math.sin(i / 24 * math.pi), 1.2)
        hit(k, "synth", D.to_stereo(x, 0.9), i * 4, 1.1)
    sub(k, prog, 0, [(0, 1.3), (1.75, 0.6), (2.5, 1.3)], 0.5)
    for i, c in enumerate(prog):                                    # a clock made of glass
        tri = [m + 12 for m in R.voiced(c, 62)]
        for j in range(8):
            m = tri[(0, 1, 2, 1, 2, 0, 1, 2)[j] % len(tri)]
            x = D.osc(0.22, F(m), "sine") * D.env_exp(0.22, 0.07, 0.002) + D.osc(0.22, F(m) * 2.01, "sine") * D.env_exp(0.22, 0.03) * 0.3
            for e, g in ((0, 1.0), (0.75, 0.4), (1.5, 0.18)):
                hit(k, "synth", x, i * 4 + j * 0.5 + e, 0.20 * g, 0.5 * math.sin(j * 2.1 + e * 3))
    beat_kit(k, 4, 20, (0, 2.75), (2,), 2, gain=0.7)
    for b in range(4, 24):
        if b % 2:
            for j in range(3):
                hit(k, "kit", M.hat(k.rng), b * 4 + 3.5 + j / 6, 0.08, 0.3)
    half = [(b * 2, l * 2, m - 12) for b, l, m in THEME[:12]]
    k.line("tune", "celli", half, 32, 0.45, gain=0.9, pan=0.12)
    k.line("piano", "piano", HEAD, 64, 0.34, up=12)
    k.line("piano", "piano", [(0, 1, 70), (1, 2, 74), (3, 1, 72), (4, 4, 74)], 72, 0.3)
    k.line("piano", "piano", [(0, 1, 70), (1, 2, 74), (3, 1, 79), (8, 2, 76), (10, 2, 73)], 80, 0.34)
    strings(k, prog[16:24], 16, vel=0.25, low=False, gain=0.7, tunes=[(HEAD, 64, 12)])
    k.play("strings", "bass", 38, 0, 16, 0.25, 0.7)
    return k.mix(levels(synth=1.0, sub=-5.0, tune=3.5, piano=2.0, strings=-1.0), 2.6, -19.0, 1.6)


def ny_day(rng=None):
    """Brooklyn by day: double bass, dusty piano, a snare with sand in it. 90 BPM, 32 bars."""
    k = O.Desk(90, 32, 31)
    WRITTEN[:] = [k.score]
    prog = NY_PROG * 2 + SEVENTHS + NY_PROG + ["Dm9", "Bbmaj7", "A7", "Dm9"] + ["Dm9", "Am7", "Bbmaj7", "A7b9"] + NY_PROG
    for i, c in enumerate(prog):
        r = root(c, 29)
        w = R.chord(c)[1][:4]
        for p, iv, v in ((0, w[0], 0.8), (0.75, w[0], 0.5), (1.5, w[1], 0.6), (2.5, w[2], 0.7), (3.25, w[3], 0.55)):
            k.play("pizz", "bass_pizz", r + iv, i * 4 + p + 0.02, 0.7, v, 1.0, 0.05)
    prev = None
    for i, c in enumerate(prog):
        prev = R.voiced(c, 60, prev)
        if 24 <= i < 28:
            continue
        for p, l, v in ((0, 1.2, 0.42), (2.75, 0.9, 0.34)):
            k.play("piano", "piano", clear(prev, i * 4 + p, l, [(THEME, 32, 12), (SECOND, 80, 0)]), i * 4 + p + 0.03, l, v, 0.62, -0.12)
    beat_kit(k, 0, 24, (0, 0.75, 2.5), (1, 3), 2, swing=0.07, gain=0.85, ghost=0.5)
    beat_kit(k, 28, 4, (0, 0.75, 2.5), (1, 3), 2, swing=0.07, gain=0.85, ghost=0.5)
    k.line("mute", "trumpet_mute", THEME, 32, 0.6, up=12, gain=0.85, pan=0.2)
    for i in range(16, 24):                                         # strings cut from an old record
        v = R.voiced(prog[i], 69)
        for p in (0, 1.5, 3):
            k.play("spic", "violins_spic", v[-2:], i * 4 + p, 0.4, 0.5, 0.7, -0.25)
            k.play("spic", "violas_spic", v[:1], i * 4 + p, 0.4, 0.5, 0.7, 0.1)
    k.line("tune", "celli", SECOND, 80, 0.55, gain=0.8, pan=0.1)
    strings(k, prog[24:28], 24, vel=0.32, gain=0.8, tunes=[(HEAD, 96, 12), (NY_TURN, 104, 0)])
    k.line("piano", "piano", HEAD, 96, 0.45, up=12)
    k.line("piano", "piano", NY_TURN, 104, 0.42)
    # dust
    n = D.n_of(k.bars * 4 * k.beat)
    dust = D.bp(D.crackle(k.rng, n / D.SR + 0.01, 9.0, 0.001, 1500, 7000)[:n], 900, 7000)
    k.put("synth", dust * 0.10, 0.0)
    return k.mix(levels(strings=-3.0, piano=0.0, pizz=3.0, tune=0.5, synth=-10.0), 1.5, -18.5, 1.8)


def ny_night(rng=None):
    """Brooklyn at night: rain on iron stairs. Few notes. 66 BPM, 20 bars."""
    k = O.Desk(66, 20, 32)
    WRITTEN[:] = [k.score]
    prog = ["Dm", "Bb", "Gm", "A7"] * 3 + CHORDS
    for i, c in enumerate(prog):
        r = root(c, 29)
        k.play("strings", "bass", r, i * 4, 3.9, 0.32, 0.9, 0.15)
        k.play("strings", "celli", r + 19 if R.chord(c)[1][2] == 7 else r + 12, i * 4, 3.9, 0.25, 0.6, 0.15)
        if i % 2 == 0:
            k.play("pizz", "bass_pizz", r + 12, i * 4 + 2.5, 1.0, 0.4)
        k.play("drums", "drum", 60, i * 4, 1.5, 0.12, 0.6)
    shimmer(k, prog[:8], 0, 1, 0.16, 0.35)
    shimmer(k, prog[12:], 12, 1, 0.16, 0.3)
    for b, m in ((1, 69), (2.5, 74), (4.5, 70), (6, 74), (9, 67), (10.5, 67), (13, 69), (14.5, 73), (33, 69), (34.5, 77), (37, 74), (41, 67), (42.5, 74), (45, 73), (46.5, 76)):
        k.play("piano", "piano", m, b, 4.0, 0.3, 0.9, -0.1)
        k.play("piano", "piano", m - 24, b, 4.0, 0.2, 0.6, -0.1)
    k.line("mute", "trumpet_mute", THEME, 48, 0.42, up=12, gain=0.8, pan=0.2)
    for i in range(12, 20):
        tri = R.voiced(prog[i], 74)
        for j in range(3):
            k.play("harp", "harp", tri[j % len(tri)], i * 4 + 1 + j * 0.5, 2.0, 0.3, 0.6, 0.2)
    return k.mix(levels(tune=1.0, drums=0.0), 3.2, -20.0, 1.5)


def tension(rng=None):
    """Going in without being seen: plucked celli, a tick, something breathing behind it. 92 BPM, 24 bars."""
    k = O.Desk(92, 24, 41)
    WRITTEN[:] = [k.score]
    prog = ["Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A7", "A7"] * 3
    for i, c in enumerate(prog):
        r = root(c, 38)
        third = R.chord(c)[1][1]
        for p, iv, v in ((0, 0, 0.7), (0.75, 0, 0.45), (1.5, 7, 0.5), (2.25, 12, 0.45), (3, 12 + third, 0.5), (3.5, 7, 0.4)):
            k.play("pizz", "celli_pizz", r + iv, i * 4 + p, 0.8, v, 0.8, 0.12, loose=0.004)
        for j in range(8):
            k.play("pizz", "bass_spic", root(c, 29), i * 4 + j * 0.5, 0.35, 0.42 if j % 4 == 0 else 0.26, 0.8, loose=0.004)
        for j in range(16):
            if j % 4 == 0 or k.rng.random() < 0.6:
                k.play("cym", "shaker", 60, i * 4 + j * 0.25, 0.2, 0.3 + 0.25 * (j % 4 == 2), 2.0, 0.35, loose=0.003)
        if i % 2 == 0:
            k.play("drums", "drum", 60, i * 4, 1.5, 0.35, 0.9)
            k.play("timp", "timpani", 45 if c == "A7" else 50, i * 4 + 6.5, 1.0, 0.3)
    for b, t in ((0, (62, 63)), (32, (65, 69)), (48, (62, 67)), (56, (61, 67)), (64, (74, 75)), (80, (74, 79)), (88, (73, 79))):
        k.play("strings", "violins_trem", t, b, 8 if b > 40 else 14, 0.25, 0.55, -0.2)
    k.play("strings", "bass", 38, 0, 32, 0.3, 0.6, 0.2)
    k.play("strings", "bass", 38, 64, 24, 0.34, 0.6, 0.2)
    k.line("tune", "horn", HEAD, 32, 0.38, gain=0.8, pan=0.25)
    k.line("tune", "horn", [(0, 1, 58), (1, 2, 62), (3, 1, 60), (4, 4, 57)], 48, 0.36, gain=0.8, pan=0.25)
    k.line("piano", "piano", HEAD, 64, 0.35, up=12)
    for b in (0, 32, 64):
        k.play("piano", "piano", [26, 38], b, 7, 0.5, 0.9)
    beat_kit(k, 16, 8, (0, 2.5), (), 2, gain=0.55)
    rise(k, 24, 4, 0.5)
    return k.mix(levels(strings=-3.0, tune=1.0, pizz=2.0), 2.4, -19.0, 1.6)


def combat_la(rng=None):
    """Shoot-out, Los Angeles: 808, power chords, bows and low brass. 108 BPM, 24 bars."""
    k = O.Desk(108, 24, 51)
    WRITTEN[:] = [k.score]
    prog = ["Dm", "Dm", "Bb", "A7"] * 5 + ["Dm", "Bb", "A7", "Dm"]
    ostinato(k, prog, 0, 0.6, 0.9, high=True)
    beat_kit(k, 0, 24, (0, 0.75, 2, 2.5), (1, 3), 4, gain=1.0, ghost=0.5)
    sub(k, prog, 0, [(0, 0.7), (0.75, 0.6), (2.5, 1.2)], 0.5, glide=True)
    big_drums(k, 0, 24, [(0, 0.75), (1.75, 0.45), (3.5, 0.55)])
    for i, c in enumerate(prog):
        r = root(c, 38)
        if 8 <= i < 16 or i >= 20:
            for p, l, mute in ((0, 0.9, False), (1.5, 0.22, True), (1.75, 0.22, True), (2.5, 0.7, False), (3.5, 0.22, True)):
                x = R.power(k.rng, r, l * k.beat, mute)
                hit(k, "guitar", D.to_stereo(x, 0.5), i * 4 + p, 1.0)
        for p in (0, 1.5, 2.5) if i % 2 == 0 else (0, 2.5, 3, 3.5):
            k.play("brass", "trombone_stac", [r, r + 7], i * 4 + p, 0.4, 0.8, 0.8, 0.25, loose=0.004)
        k.play("timp", "timpani", root(c, 41), i * 4, 1.0, 0.7)
    k.line("brass", "horn", HEAD[:-1] + [(4, 3.5, 64)], 32, 0.85, gain=1.1, pan=-0.2)
    k.line("brass", "horn", [(0, 1, 58), (1, 2, 62), (3, .5, 64), (3.5, .5, 65), (4, 2, 64), (6, 2, 61)], 40, 0.85, gain=1.1, pan=-0.2)
    k.line("tune", "violins", SECOND, 80, 0.85, up=12, gain=0.9, pan=-0.2)
    k.line("brass", "horn", SECOND, 80, 0.85, gain=1.0, pan=0.2)
    for b in (0, 8, 16, 20):
        cymbal(k, b, 0.7, 4)
    for b in (8, 16, 24):
        rise(k, b, 4, 0.7)
        for j in range(8):
            k.play("drums", "drum", 60, b * 4 - 2 + j * 0.25, 0.4, 0.4 + 0.06 * j)
    return k.mix(levels(spic=-1.0, brass=1.0, guitar=-9.0, kit=0.0), 1.6, -16.0, 2.2)


def combat_ny(rng=None):
    """Shoot-out, New York: slower, heavier, half time. 96 BPM, 24 bars."""
    k = O.Desk(96, 24, 52)
    WRITTEN[:] = [k.score]
    prog = ["Dm", "Bb", "Gm", "A7"] * 2 + CHORDS + ["Dm", "Bb", "Gm", "A7"] + ["Dm", "Am", "Bb", "A7"]
    ostinato(k, prog, 0, 0.62, 1.0, pattern=(0, 0, 12, 0, 15, 0, 12, 7), step=0.25)
    beat_kit(k, 0, 24, (0, 0.75, 1.5, 3.25), (2,), 2, swing=0.04, gain=1.1, ghost=0.6)
    sub(k, prog, 0, [(0, 1.3), (1.5, 0.4), (3.25, 0.7)], 0.5)
    big_drums(k, 0, 24, [(0, 0.85), (0.75, 0.5), (2, 0.75), (3.5, 0.5)])
    for i, c in enumerate(prog):
        r = root(c, 29)
        k.play("piano", "piano", [r, r + 12], i * 4, 2.0, 0.85, 0.8)
        k.play("piano", "piano", [r, r + 12], i * 4 + 2, 1.0, 0.7, 0.7)
        k.play("brass", "tuba", r, i * 4, 1.8, 0.75, 0.8, 0.1)
        k.play("brass", "trombone", [r + 12, r + 19 if R.chord(c)[1][2] == 7 else r + 16], i * 4, 1.6 if i % 2 else 3.2, 0.75, 0.6, 0.25)
        k.play("timp", "timpani", root(c, 41), i * 4 + 2, 1.0, 0.75)
        if 8 <= i < 16:
            for j in range(8):
                k.play("spic", "violins_spic", root(c, 62) + (12 if j % 4 == 3 else 0), i * 4 + j * 0.5, 0.4, 0.6, 0.7, -0.25)
    k.line("brass", "horn", THEME, 32, 0.85, gain=1.1, pan=-0.2)
    shimmer(k, prog[16:20], 16, 1, 0.8, 0.9)
    k.line("tune", "trumpet", HEAD, 80, 0.8, up=12, gain=0.8, pan=0.15)
    k.line("tune", "trumpet", [(0, 1, 70), (1, 2, 74), (3, 1, 77), (4, 2, 76), (6, 2, 73)], 88, 0.85, gain=0.8, pan=0.15)
    for b in (0, 8, 16, 20):
        cymbal(k, b, 0.75, 5)
    for b in (8, 16, 24):
        rise(k, b, 4, 0.7)
    return k.mix(levels(spic=-1.0, brass=1.0, piano=0.0), 1.9, -16.0, 2.2)


def chase(rng=None, full=False):
    """Two stages, bar for bar the same length, so the game can change over in the middle of a bar. 126 BPM, 32 bars."""
    k = O.Desk(126, 32, 61)
    WRITTEN[:] = [k.score]
    prog = [c for c in CHORDS for _ in (0, 1)] * 2
    ostinato(k, prog, 0, 0.6 if full else 0.45, 1.0, pattern=(0, 12, 7, 12, 15, 12, 7, 12), step=0.25, high=full)
    for i, c in enumerate(prog):
        r = root(c, 29)
        for j in range(8):
            hit(k, "sub", D.lp(D.saturate(M.sub808(F(r), 0.42 * k.beat), 1.8), 800), i * 4 + j * 0.5, 0.42 if j % 2 == 0 else 0.3)
        k.play("pizz", "bass_spic", r + (12 if r < 33 else 0), [i * 4, i * 4 + 1.5, i * 4 + 3][i % 3], 0.4, 0.7, 0.9)
    beat_kit(k, 0, 32, (0, 1, 2, 3) if full else (0, 2), (1, 3) if full else (3,), 4, gain=1.0 if full else 0.7, ghost=0.4)
    big_drums(k, 0, 32, [(0, 0.8), (0.75, 0.5), (1.5, 0.55), (2.5, 0.6), (3.25, 0.5)] if full else [(0, 0.5), (2.5, 0.35)])
    long = [(b * 2, l * 2, m) for b, l, m in THEME]
    if full:
        k.line("brass", "horn", long, 0, 0.8, gain=1.1, pan=-0.15)
        k.line("tune", "violins", long, 64, 0.85, up=12, gain=1.0, pan=-0.2)
        k.line("brass", "horn", long, 64, 0.85, gain=1.0, pan=0.2)
        prev = None
        for i, c in enumerate(prog):
            prev = R.voiced(c, 50, prev)
            for p in (0, 1.5, 3) if i % 2 == 0 else (0, 0.75, 1.5, 2.5, 3.25):
                k.play("brass", "trombone_stac", prev, i * 4 + p, 0.35, 0.8, 0.6, 0.3, loose=0.004)
            k.play("timp", "timpani", root(c, 41), i * 4, 1.0, 0.75)
        for b in (0, 8, 16, 24):
            cymbal(k, b, 0.75, 6)
    else:
        shimmer(k, CHORDS, 0, 2, 0.3, 0.5, 69)
        shimmer(k, CHORDS, 16, 2, 0.4, 0.6)
        k.line("tune", "horn", [(b * 2, l * 2, m) for b, l, m in HEAD], 64, 0.5, gain=0.8, pan=0.2)
    for b in (8, 16, 24, 32):
        rise(k, b, 4, 0.7 if full else 0.4)
    return k.mix(levels(spic=0.0, brass=0.5), 1.6, -16.0 if full else -17.5, 2.0)


def talk(rng=None):
    """Under the words: never above them. 60 BPM, 16 bars."""
    k = O.Desk(60, 16, 71)
    WRITTEN[:] = [k.score]
    prog = ["Dm", "Bb", "Gm", "A7", "Dm", "F", "Bb", "A7"]
    strings(k, prog, 0, 2, vel=0.22, high=False)
    for b, m in ((2, 69), (5, 65), (10, 70), (13, 65), (18, 67), (21, 62), (26, 69), (29, 64), (34, 69), (37, 74), (42, 72), (45, 69), (50, 67), (53, 65), (58, 73), (61, 69)):
        k.play("piano", "piano", m, b, min(5.0, 8.4 - b % 8), 0.24, 0.8, -0.1)      # the pedal comes up with the chord
    k.line("tune", "celli", HEAD, 32, 0.28, gain=0.6, pan=0.1)
    return k.mix(levels(strings=-1.0, tune=-1.0, piano=0.0), 3.0, -23.0, 1.4)


def finale(rng=None):
    """The end of the road: the tune at half speed in the strings, then the horn, then one piano. 58 BPM, 28 bars."""
    k = O.Desk(58, 28, 81)
    WRITTEN[:] = [k.score]
    k.play("strings", "bass", 38, 0, 16, 0.3, 0.8, 0.2)
    k.play("strings", "violas", [57, 62], 4, 12, 0.25, 0.6)
    k.line("piano", "piano", HEAD, 8, 0.3, up=12)
    strings(k, CHORDS, 4, vel=0.38, tunes=[(THEME, 16, 0), (THEME, 16, -12)])
    k.line("tune", "violins", THEME, 16, 0.55, gain=0.9, pan=-0.18)
    k.line("tune", "celli", THEME, 16, 0.45, up=-12, gain=0.6, pan=0.15)
    strings(k, BRIDGE_CHORDS, 12, vel=0.52, tunes=[(BRIDGE, 48, 0), (BRIDGE, 48, -12)])
    k.line("tune", "violins", BRIDGE, 48, 0.68, gain=0.9, pan=-0.18)
    k.line("brass", "horn", BRIDGE[:17], 48, 0.5, up=-12, gain=0.5, pan=0.2)
    big_drums(k, 12, 8, [(0, 0.3), (2, 0.2)])
    strings(k, CHORDS, 20, vel=0.66, tunes=[(THEME, 80, 0), (THEME, 80, 12)])
    k.line("tune", "violins", THEME, 80, 0.82, up=12, gain=0.95, pan=-0.18)
    k.line("brass", "horn", THEME, 80, 0.7, gain=0.9, pan=0.2)
    prev = None
    for i, c in enumerate(CHORDS[:7]):
        prev = R.voiced(c, 53, prev)
        k.play("brass", "trombone", clear(prev, 80 + i * 4, 3.8, [(THEME, 80, 0)]), 80 + i * 4, 3.8, 0.5, 0.5, 0.3)
        k.play("timp", "timpani", root(c, 41), 80 + i * 4, 2, 0.5)
    big_drums(k, 20, 7, [(0, 0.55), (2, 0.35), (3, 0.3)])
    cymbal(k, 20, 0.6, 7)
    k.swell("strings", [(0, 0), (26, 0), (28, -8)])
    k.line("piano", "piano", [(0, 1, 69), (1, 3, 74)], 108, 0.35)
    return k.mix(levels(tune=2.5), 3.2, -18.0, 1.5)


def passed(rng=None):
    """The call in D major, one breath, one chord. About 6 s."""
    k = O.Desk(100, 2, 91, loop=False, tail=3.0)
    WRITTEN[:] = [k.score]
    call = [(0, .5, 69), (.5, 1, 74), (1.5, .25, 76), (1.75, .25, 78), (2, 4, 81)]
    k.line("tune", "violins", call, 0, 0.9, gain=1.0, pan=-0.15)
    k.line("brass", "horn", call, 0, 0.9, up=-12, gain=1.2, pan=0.15)
    k.line("tune", "trumpet", call, 0, 0.7, gain=0.6)
    k.play("strings", "celli", [50, 57], 0, 1.9, 0.7)
    for inst, notes in (("bass", 38), ("celli", [50, 57]), ("violas", [62, 66]), ("violins", [69, 74])):
        k.play("strings", inst, notes, 2, 4.5, 0.85, 0.9, rel=1.5)
    k.play("brass", "trombone", [50, 57, 62], 2, 4, 0.8, 0.8, 0.2, rel=1.2)
    k.play("brass", "tuba", 38, 2, 3.5, 0.8, 0.8, rel=1.0)
    for b, v in ((0, 0.5), (1, 0.4), (1.5, 0.55), (1.75, 0.6), (2, 0.95)):
        k.play("drums", "drum", 60, b, 1.5, v)
        k.play("timp", "timpani", 50, b, 1.5, v)
    k.play("drums", "bassdrum", 60, 2, 3, 0.9)
    k.play("cym", "cymbal", 60, 2, 8, 0.8)
    hit(k, "sub", D.lp(M.sub808(F(26), 3.0), 200), 2, 0.6)
    return D.fade(k.mix(levels(cym=-7.0), 2.4, -15.0, 1.5), 0.002, 1.2)


def failed(rng=None):
    """The call, broken off, and the floor goes. About 7 s."""
    k = O.Desk(70, 1, 92, loop=False, tail=4.5)
    WRITTEN[:] = [k.score]
    k.line("brass", "horn", [(0, .5, 57), (.5, 1, 62), (1.5, 3.5, 61)], 0, 0.7, gain=1.1, pan=0.15)
    k.play("piano", "piano", [25, 37], 1.5, 5, 0.9, 1.0)
    for inst, notes in (("bass", 37), ("celli", [49, 55]), ("violas", [61, 64])):
        k.play("strings", inst, notes, 1.5, 3.5, 0.6, 0.9, rel=1.8)
    k.play("strings", "violins_trem", [73, 74], 1.5, 3.5, 0.35, 0.5, rel=1.8)
    k.play("brass", "trombone", [37, 49], 1.5, 3, 0.75, 0.8, rel=1.5)
    for b, v in ((0, 0.4), (1.5, 0.95)):
        k.play("drums", "drum", 60, b, 2, v)
    k.play("drums", "bassdrum", 60, 1.5, 3, 0.9)
    k.play("timp", "timpani", 49, 1.5, 3, 0.8)
    n = D.n_of(3.0)
    drop = np.sin(2 * np.pi * np.cumsum(np.geomspace(74, 31, n)) / D.SR) * D.env_adsr(3.0, 0.01, 0.4, 0.7, 1.6)
    hit(k, "sub", drop, 1.5, 0.6)
    return D.fade(k.mix(levels(), 3.0, -16.0, 1.5), 0.002, 1.5)


CUES = {"MUS_Menu_Theme": theme, "MUS_M01_Tension": tension, "MUS_M01_Combat": combat_la, "MUS_SCO_LA_Day": la_day, "MUS_SCO_LA_Night": la_night,
        "MUS_SCO_NY_Day": ny_day, "MUS_SCO_NY_Night": ny_night, "MUS_SCO_Combat_NY": combat_ny, "MUS_SCO_Chase_1": chase,
        "MUS_SCO_Chase_2": lambda rng=None: chase(full=True), "MUS_SCO_Talk": talk, "MUS_SCO_Finale": finale,
        "MUS_Stinger_MissionPassed": passed, "MUS_Stinger_MissionFailed": failed}
