"""Plays the sampled orchestra (samples/vsco2ce, CC0) for the score: one sampler, one circular mixing desk.

Every buffer of the desk is exactly one loop long and everything is written modulo that length (the
attack that starts before bar 1, the release and the hall after the last bar), so a cue has no seam.
"""
import json
import os

import numpy as np
import soundfile as sf
from scipy import ndimage
from scipy import signal as sps

from . import dsp as D

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "samples", "vsco2ce")
RELEASE = {"sus": 0.42, "short": 0.22, "hit": 0.6}


class Orchestra:
    def __init__(self, seed=1):
        self.index = json.load(open(os.path.join(HERE, "bank.json")))["instruments"]
        self.audio, self.cache, self.turn = {}, {}, {}
        self.rng = np.random.default_rng(seed)

    def _raw(self, inst, row, midi):
        key = (inst, row["at"], midi)
        if key not in self.cache:
            if inst not in self.audio:
                self.audio[inst] = sf.read(os.path.join(HERE, inst + ".ogg"), dtype="float32", always_2d=True)[0]
            x = self.audio[inst][row["at"]:row["at"] + row["n"]].astype(float)
            ratio = 2 ** ((midi - row["midi"] - row["cents"] / 100) / 12)
            if abs(ratio - 1) > 1e-4:
                pos = np.arange(0, len(x) - 1, ratio)
                x = np.stack([ndimage.map_coordinates(x[:, c], [pos], order=3, mode="nearest") for c in (0, 1)], axis=1)
            if len(self.cache) > 260:
                self.cache.clear()
            self.cache[key] = x.astype(np.float32)
        return self.cache[key]

    def _pick(self, inst, midi, vel):
        rows = self.index[inst]["notes"]
        layers = sorted({r["layer"] for r in rows})
        want = layers[min(int(vel * len(layers)), len(layers) - 1)]
        kind = self.index[inst]["kind"]
        cost = [(abs(r["midi"] - midi) if kind != "hit" else 0) + 2.5 * abs(layers.index(r["layer"]) - layers.index(want)) for r in rows]
        best = min(cost)
        same = [r for r, c in zip(rows, cost) if c <= best + 0.01]
        k = (inst, midi, want)
        self.turn[k] = self.turn.get(k, int(self.rng.integers(0, 7))) + 1
        return same[self.turn[k] % len(same)]

    def note(self, inst, midi, dur, vel=0.7, rel=None):
        """(stereo signal, seconds it needs to speak)."""
        row = self._pick(inst, midi, vel)
        kind = self.index[inst]["kind"]
        x = self._raw(inst, row, midi)
        lead = row["lead"] if kind == "sus" else min(row["lead"], 0.03)
        rel = RELEASE[kind] if rel is None else rel
        need = D.n_of(dur + lead + rel)
        if kind == "sus" and need > len(x):            # go round in the held part, 0.6 s blend
            a, b, f = int(len(x) * 0.35), int(len(x) * 0.92), min(D.n_of(0.6), len(x) // 5)
            up = np.sin(np.linspace(0, np.pi / 2, f))[:, None]
            out = x[:b].copy()
            while len(out) < need:
                piece = x[a:b].copy()
                out[-f:] = out[-f:] * up[::-1] + piece[:f] * up
                out = np.concatenate([out, piece[f:]])
            x = out
        x = x[:need].copy()
        r = min(D.n_of(rel), len(x))
        if len(x) == need:
            x[-r:] *= np.linspace(1, 0, r)[:, None] ** 1.6
        return x * D.db(-17 * (1 - vel)), lead


def hall(rng, rt=2.6, bright=5200):
    """Decaying, slowly darkening stereo noise with a few early walls: a scoring stage, not a cathedral."""
    n = D.n_of(rt * 1.15)
    t = np.arange(n) / D.SR
    out = np.zeros((n, 2))
    for lo, hi, k in ((90, 500, 1.15), (500, 2000, 1.0), (2000, bright, 0.72), (bright, 11000, 0.42)):
        for c in (0, 1):
            out[:, c] += D.bp(rng.standard_normal(n), lo, hi) * np.exp(-6.9 * t / (rt * k)) * (1 if hi <= 2000 else 0.7)
    out *= np.minimum(t / 0.035, 1.0)[:, None] ** 1.5
    for ms, g in ((17, 5), (29, 4), (41, 3.2), (58, 2.4)):
        for c in (0, 1):
            out[D.n_of((ms + c * 3.1) / 1000), c] += g
    return out / np.sqrt(np.sum(out ** 2, axis=0, keepdims=True)).max()


SHEET_ONLY = False                     # tests: write the notes down, play nothing


class Desk:
    """bpm x bars; named buses; everything wraps at the loop length."""

    def __init__(self, bpm, bars, seed, loop=True, tail=4.0):
        self.beat, self.bars, self.loop = 60.0 / bpm, bars, loop
        self.n = D.n_of(bars * 4 * self.beat) + (0 if loop else D.n_of(tail))
        self.bus = {}
        self.score = []                    # (bus, instrument, midi, beat, beats): what is written, for the checks
        self.o = Orchestra(seed)
        self.rng = np.random.default_rng(seed + 5)

    def put(self, bus, x, seconds, gain=1.0, pan=0.0):
        if SHEET_ONLY:
            return
        b = self.bus.setdefault(bus, np.zeros((self.n, 2)))
        if x.ndim == 1:
            x = np.stack([x, x], axis=1)
        x = x * gain * np.array([[min(1.0, 1 - pan), min(1.0, 1 + pan)]])
        s = int(round(seconds * D.SR))
        if not self.loop:
            if s < 0:
                x, s = x[-s:], 0
            x = x[:max(0, self.n - s)]
            b[s:s + len(x)] += x
            return
        while len(x):                                  # round and round
            s %= self.n
            m = min(len(x), self.n - s)
            b[s:s + m] += x[:m]
            x, s = x[m:], s + m

    def play(self, bus, inst, midi, beat, beats, vel=0.7, gain=1.0, pan=0.0, rel=None, loose=0.007):
        for m in (midi if isinstance(midi, (list, tuple)) else [midi]):
            self.score.append((bus, inst, int(m), float(beat), float(beats)))
            if SHEET_ONLY:
                continue
            v = float(np.clip(vel + self.rng.normal(0, 0.03), 0.05, 1.0))
            x, lead = self.o.note(inst, int(m), beats * self.beat, v, rel)
            self.put(bus, x, beat * self.beat - lead + self.rng.normal(0, loose), gain, pan)

    def line(self, bus, inst, notes, at, vel=0.7, up=0, gain=1.0, pan=0.0, rel=None, stretch=1.0):
        """A melody [(beat, beats, midi)] from beat `at`; the peak of the phrase is played out."""
        top = max(n[2] for n in notes)
        low = min(n[2] for n in notes)
        for b, l, m in notes:
            v = vel + 0.10 * ((m - low) / max(1, top - low) - 0.5)
            self.play(bus, inst, m + up, at + b * stretch, l * stretch * 0.98, v, gain, pan, rel)

    def swell(self, bus, points):
        """Gain ride on a bus: [(bar, dB)] with straight lines between."""
        if bus in self.bus:
            t = np.arange(self.n) / D.SR / self.beat / 4
            self.bus[bus] *= D.db(np.interp(t, [p[0] for p in points], [p[1] for p in points]))[:, None]

    def mix(self, levels, rt=2.6, lufs=-18.0, glue=2.0):
        """levels: bus -> (dB, hall send 0..1, high pass Hz, low pass Hz)."""
        if SHEET_ONLY:
            return np.zeros((self.n, 2))
        ir = hall(np.random.default_rng(77), rt)
        dry, wet = np.zeros((self.n, 2)), np.zeros((self.n, 2))
        for name, x in self.bus.items():
            gain, send, lo, hi = levels[name]
            y = self._ring(x, lambda s: D.lp(D.hp(s, lo), hi)) * D.db(gain)
            dry += y
            wet += y * send
        pre = D.hp(np.concatenate([wet[-D.n_of(0.5):], wet]) if self.loop else wet, 140)
        pre = pre[D.n_of(0.5):] if self.loop else pre
        rev = np.stack([sps.fftconvolve(pre[:, c], ir[:, c]) for c in (0, 1)], axis=1)
        if self.loop:
            out = np.zeros((self.n, 2))
            for i in range(0, len(rev), self.n):
                out[:len(rev[i:i + self.n])] += rev[i:i + self.n]
        else:
            out = rev[:self.n]
        return master(dry + out, lufs, glue, self.loop)

    def _ring(self, x, f):
        """Filter with the end of the loop as run-in."""
        if not self.loop:
            return f(x)
        k = min(D.n_of(1.0), self.n)
        return f(np.concatenate([x[-k:], x]))[k:]


def rubs(score, least=0.9, tunes=("tune", "mute", "brass", "piano"), beds=("strings", "brass", "piano", "keys", "tune", "mute")):
    """Semitone clashes (minor second, minor ninth) a melody note holds against the harmony for `least` beats or more."""
    held = {"violins", "violas", "celli", "bass", "horn", "trombone", "tuba", "piano", "trumpet", "trumpet_mute", "epiano"}
    notes = [n for n in score if n[1] in held and n[4] >= least]
    out = []
    for i, a in enumerate(notes):
        if a[0] not in tunes:
            continue
        for b in notes:
            if b is a or b[0] not in beds or (b[0] == a[0] and b[1] == a[1]):
                continue
            over = min(a[3] + a[4], b[3] + b[4]) - max(a[3], b[3])
            if over >= least and abs(a[2] - b[2]) in (1, 13):
                out.append((a[3], a[1], a[2], b[1], b[2], round(over, 1)))
    return out


def k_weight(x):
    b1, a1 = [1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]
    b2, a2 = [1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621]
    return sps.lfilter(b2, a2, sps.lfilter(b1, a1, x, axis=0), axis=0)


def loudness(x):
    """Integrated loudness (BS.1770, gated), LUFS."""
    x = x[:, None] if x.ndim == 1 else x
    y = k_weight(x) ** 2
    w, h = D.n_of(0.4), D.n_of(0.1)
    c = np.cumsum(np.concatenate([np.zeros((1, y.shape[1])), y]), axis=0)
    p = np.sum((c[w::h] - c[:-w:h][:len(c[w::h])]) / w, axis=1)
    p = p[p > 10 ** ((-70 + 0.691) / 10)]
    if not len(p):
        return -99.0
    g = p[p > np.mean(p) * 0.1]
    return -0.691 + 10 * np.log10(np.mean(g))


def master(x, lufs, glue, loop):
    x = D.hp(np.concatenate([x[-D.n_of(0.5):], x]), 28)[D.n_of(0.5):] if loop else D.hp(x, 28)
    x = x * D.db(lufs - loudness(x))
    # glue: slow levelling of the loud parts only
    k = D.n_of(0.12)
    p = np.mean(x ** 2, axis=1)
    e = ndimage.uniform_filter1d(p, k, mode="wrap" if loop else "nearest")
    over = np.maximum(0.0, 10 * np.log10(e + 1e-12) - (lufs + 3))
    x = x * D.db(-over * (1 - 1 / glue))[:, None]
    for _ in range(3):                                 # look-ahead limiter, then back to the target
        x = x * D.db(lufs - loudness(x))
        pk = ndimage.maximum_filter1d(np.max(np.abs(x), axis=1), D.n_of(0.006), mode="wrap" if loop else "nearest")
        g = np.minimum(1.0, 0.79 / np.maximum(pk, 1e-9))
        x = x * ndimage.uniform_filter1d(g, D.n_of(0.006), mode="wrap" if loop else "nearest")[:, None]
    return x
