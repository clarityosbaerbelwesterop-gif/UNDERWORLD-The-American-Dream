"""Car radio (T-OW-22): twelve original songs for six stations, all sequenced and synthesized here.

A song is a tempo, a swing, a chord row in scale-free chord symbols and a list of sections. The band
(drums, bass, chords, lead, colour) is per station; the lead line is a short motif that comes back
changed, so there is a tune and not only a loop. Nothing is sampled. Station, song and artist names
are PROPOSED (GodotProject/Data/Content/radio.json).
"""
import math

import numpy as np
from scipy import signal as sps

from . import dsp as D
from . import music as M

QUAL = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11), "m9": (0, 3, 7, 10, 14),
        "9": (0, 4, 7, 10, 14), "maj9": (0, 4, 7, 11, 14), "13": (0, 4, 10, 14, 21), "m7b5": (0, 3, 6, 10), "7b9": (0, 4, 7, 10, 13),
        "5": (0, 7, 12), "sus": (0, 5, 7)}
F = M.midi_hz


def chord(sym):
    """"Am7" -> (pitch class, intervals)."""
    n = 2 if len(sym) > 1 and sym[1] in "#b" else 1
    return M.NOTE[sym[:n]], QUAL[sym[n:]]


def voiced(sym, centre=60, prev=None):
    """Chord notes folded round `centre`; with `prev`, every voice moves as little as it can."""
    root, q = chord(sym)
    out = []
    for iv in q[1:] if len(q) > 3 else q:      # the bass has the root
        p = root + iv
        out.append(p + 12 * round((centre - p) / 12))
    if prev:
        mid = sum(prev) / len(prev)
        out = [p + 12 * round((mid - p) / 12) for p in out]
    return sorted(set(out))


# ------------------------------------------------------------------------------------ instruments
def string(rng, f, dur, bright=0.5, damp=0.996):
    """Plucked string: a noise burst in a tuned, damped comb (Karplus-Strong, as a filter)."""
    n = D.n_of(dur)
    p = max(2, int(round(D.SR / f)))
    x = np.zeros(n)
    m = min(p, n)
    x[:m] = D.lp(rng.uniform(-1, 1, p), 1500 + 9000 * bright)[:m]
    a = np.zeros(p + 2)
    a[0] = 1.0
    a[p] -= damp * 0.5
    a[p + 1] -= damp * 0.5
    y = sps.lfilter([1.0], a, x)
    return y / (np.max(np.abs(y)) + 1e-9) * D.env_adsr(dur, 0.001, 0.05, 0.9, min(0.08, dur * 0.3))


def epiano(rng, f, dur, vel=0.8):
    t = D.t_axis(dur)
    tine = np.sin(2 * math.pi * f * 14 * t) * np.exp(-t / 0.05) * 0.35 * vel
    body = np.sin(2 * math.pi * f * t + 1.1 * vel * np.exp(-t / 0.6) * np.sin(2 * math.pi * f * t) + tine)
    trem = 1 + 0.12 * np.sin(2 * math.pi * 4.6 * t)
    return body * trem * np.exp(-t / (1.6 * (220 / f) ** 0.3)) * D.env_adsr(dur, 0.004, 0.1, 0.9, min(0.15, dur * 0.3)) * vel


def organ(rng, f, dur):
    t = D.t_axis(dur)
    x = sum(a * np.sin(2 * math.pi * f * k * t + k) for k, a in ((0.5, 0.5), (1, 1), (1.5, 0.35), (2, 0.6), (3, 0.3), (4, 0.2)))
    return D.saturate(x * 0.4 * (1 + 0.08 * np.sin(2 * math.pi * 6.2 * t)), 1.4) * D.env_adsr(dur, 0.008, 0.02, 0.95, min(0.08, dur * 0.3))


def glide_line(notes, beat, wave="saw", glide=0.05, vib=0.012, lo=300, hi=3200):
    """One voice that slides from note to note: [(beat, length, midi)] -> signal from beat 0."""
    end = max(b + l for b, l, _ in notes) * beat + 0.4
    n = D.n_of(end)
    freq = np.full(n, F(notes[0][2]))
    amp = np.zeros(n)
    for b, l, m in notes:
        s, e = D.n_of(b * beat) if b else 0, min(n, D.n_of((b + l) * beat))
        freq[s:] = F(m)
        amp[s:e] = 1.0
    k = math.exp(-1 / (glide * D.SR))
    lf = sps.lfilter([1 - k], [1, -k], np.log(freq), zi=[k * math.log(freq[0])])[0]
    t = np.arange(n) / D.SR
    ph = 2 * math.pi * np.cumsum(np.exp(lf) * (1 + vib * np.sin(2 * math.pi * 5.3 * t))) / D.SR
    if wave == "sine":
        x = np.sin(ph) + 0.18 * np.sin(2 * ph)
    else:                                      # a few harmonics: bright, no aliasing
        x = sum(np.sin(h * ph) / h * (np.exp(lf) * h < 9000) for h in range(1, 15)) * 0.6
        if wave == "square":
            x = sum(np.sin(h * ph) / h * (np.exp(lf) * h < 9000) for h in range(1, 16, 2)) * 0.8
    k2 = math.exp(-1 / (0.012 * D.SR))
    amp = sps.lfilter([1 - k2], [1, -k2], amp)
    return D.lp(D.hp(x, lo), hi) * amp


def bass_note(rng, f, dur, kind="synth"):
    if kind == "upright":
        t = D.t_axis(dur)
        x = string(rng, f, dur, 0.12, 0.994) * 0.8 + np.sin(2 * math.pi * f * t) * np.exp(-t / 0.5) * 0.7
        return D.lp(x, 1400) * D.env_adsr(dur, 0.004, 0.1, 0.8, min(0.09, dur * 0.4))
    if kind == "pick":
        return D.saturate(D.lp(string(rng, f, dur, 0.55, 0.997), 1800) * 1.4, 1.8)
    x = D.osc(dur, f, "saw") * 0.6 + D.osc(dur, f * 0.5, "square") * 0.25 + D.osc(dur, f, "sine") * 0.5
    x = D.sweep_lp(x, 1500, 260, 0.35)
    return D.saturate(x * D.env_adsr(dur, 0.004, 0.12, 0.7, min(0.06, dur * 0.4)), 1.6)


def power(rng, root, dur, mute=False):
    """Distorted power chord through a speaker cabinet."""
    x = sum(string(rng, F(root + i) * d, dur, 0.8, 0.9985 if not mute else 0.985) for i in (0, 7, 12) for d in (1.0, 1.003))
    x = D.saturate(D.hp(x, 90) * 1.2, 7.0)
    x = D.lp(D.hp(x, 110), 4200, 4)
    return D.peak_eq(D.peak_eq(x, 900, -4, 0.8), 2600, 4, 1.0) * D.env_adsr(dur, 0.002, 0.05, 0.9, min(0.05, dur * 0.3))


def accordion(rng, f, dur):
    x = sum(D.osc(dur, f * d, "square", pw=0.36) for d in (0.996, 1.004)) * 0.3 + D.osc(dur, f * 2, "saw") * 0.12
    return D.lp(D.hp(x, 220), 3800) * D.env_adsr(dur, 0.02, 0.05, 0.85, min(0.07, dur * 0.3))


def brass(rng, notes, dur):
    x = sum(D.supersaw(dur, F(m), 4, 0.006, rng) for m in notes) / len(notes)
    return D.sweep_lp(x, 900, 4200, 0.5) * D.env_adsr(dur, 0.025, 0.08, 0.7, min(0.12, dur * 0.4))


def conga(rng, f, slap=False):
    b = D.sine_sweep(0.28, f * 1.25, f, 12) * D.env_exp(0.28, 0.03 if slap else 0.09, 0.001)
    return D.mix(b, D.bp(D.white(rng, 0.03), 900, 5000) * D.env_exp(0.03, 0.005) * (0.7 if slap else 0.25))


def scrape(rng, dur=0.16):
    n = D.bp(D.white(rng, dur), 2500, 8000)
    return n * (np.sin(2 * math.pi * 62 * D.t_axis(dur)) > 0) * D.env_exp(dur, dur * 0.6, 0.01) * 0.5


def cowbell(rng):
    return (D.osc(0.22, 562, "square") + D.osc(0.22, 845, "square")) * 0.25 * D.env_exp(0.22, 0.05)


def ride(rng):
    x = sum(D.osc(0.9, f, "square") for f in (3170, 4210, 5230, 6890, 8110)) / 5
    return D.hp(x * 0.4 + D.white(rng, 0.9) * 0.25, 4500) * D.env_exp(0.9, 0.22, 0.0004) * 0.5


def brush(rng):
    return D.bp(D.white(rng, 0.26), 800, 7000) * D.env_adsr(0.26, 0.03, 0.08, 0.4, 0.12) * 0.35


def crash(rng):
    return D.hp(D.white(rng, 2.2), 3500) * D.env_exp(2.2, 0.55, 0.001) * 0.5


def kick_dry(rng, deep=1.0):
    return D.saturate(D.mix(D.sine_sweep(0.32, 130, 48 * deep, 11) * D.env_exp(0.32, 0.1, 0.0005), D.hp(D.white(rng, 0.008), 2000) * 0.25), 1.6)


# ------------------------------------------------------------------------------------ the band
class Song(M.Track):
    """Buses instead of one buffer, swing, and a mix at the end."""
    def __init__(self, bpm, bars, swing=0.0, human=0.004):
        super().__init__(bpm, bars)
        self.swing, self.human = swing, human
        self.bus = {}

    def at(self, bus, sig, bar, beat, gain=1.0, pan=0.0, width=0.0, rng=None):
        eighth = beat * 2
        if self.swing and abs(eighth - round(eighth)) < 1e-6 and round(eighth) % 2 == 1:
            beat += self.swing * 0.5
        elif self.swing and abs(eighth * 2 - round(eighth * 2)) < 1e-6 and round(eighth * 2) % 2 == 1:
            beat += self.swing * 0.25
        if rng is not None:
            beat += rng.normal(0, self.human) / self.beat
            gain *= 1 + rng.normal(0, 0.06)
        buf = self.bus.setdefault(bus, np.zeros_like(self.buf))
        st = D.to_stereo(sig, width, pan=pan) if sig.ndim == 1 else sig
        s = max(0, int(round((bar * 4 + beat) * self.beat * D.SR)))
        m = min(len(st), len(buf) - s)
        if m > 0:
            buf[s:s + m] += st[:m] * gain

    def finish(self, rng, levels, room=1.2, target=-15.5):
        """levels: bus -> (RMS in dB relative to the mix, reverb send, duck by the kick)."""
        mix = np.zeros_like(self.buf)
        send = np.zeros_like(self.buf)
        k = self.bus.get("kick")
        env = None
        if k is not None:
            a = math.exp(-1 / (0.09 * D.SR))
            env = sps.lfilter([1 - a], [1, -a], np.abs(k).sum(axis=1))
            env = np.clip(env / (np.percentile(env, 99.5) + 1e-9), 0, 1)
        for name, x in self.bus.items():
            lv, wet, duck = levels[name]
            on = np.abs(x).sum(axis=1) > 1e-4
            r = math.sqrt(float(np.mean(np.square(x[on])))) + 1e-9
            x = x * (D.db(lv) / r)
            if duck and env is not None:
                x = x * (1 - duck * env)[:, None]
            mix += x
            send += x * wet
        ir = D.make_ir(room * 1.2, room, rng, early=[(0.011, 0.3), (0.019, 0.24), (0.031, 0.18)], damping=6500, predelay=0.015)
        mix += D.convolve(send, ir, wet=1.0, dry=0.0)[:len(mix)]
        mix = D.hp(mix, 32)
        n = D.n_of(self.length + 2.0)
        mix = D.fade(mix[:n], 0.004, 1.9)
        mix = D.saturate(mix * 1.1 / (np.percentile(np.abs(mix), 99.9) + 1e-9), 1.15)    # glue
        return D.normalize_rms(mix, target, -1.2)


def melody(rng, prog, bars, scale, centre, motif, density=1.0):
    """A motif of (beat, length, scale step) set on every chord, varied on repeats: [(bar, beat, length, midi)]."""
    out = []
    for bar in range(bars):
        root, q = chord(prog[bar % len(prog)])
        tones = [root + i for i in q]
        cell = motif[bar % len(motif)]
        for i, (b, l, step) in enumerate(cell):
            if density < 1 and i and rng.random() > density:
                continue
            idx = len(scale) * 5 + step
            m = scale[idx % len(scale)] + 12 * (idx // len(scale))
            m += 12 * round((centre + 1.7 * (step - 3) - m) / 12)
            if out and abs(m - out[-1][3]) > 7 and centre - 9 <= m + 12 * round((out[-1][3] - m) / 12) <= centre + 10:
                m += 12 * round((out[-1][3] - m) / 12)                     # no leaps nobody could sing
            if b == int(b) and l >= 0.75:      # long notes on the beat rest on a chord tone
                m = min((t + 12 * k for t in tones for k in range(2, 9)), key=lambda c: (abs(c - m), c))
            if bar >= len(motif) * 2 and i == len(cell) - 1 and rng.random() < 0.5:
                m += rng.choice([-2, 2, 3])
                m = min((s + 12 * k for s in scale for k in range(2, 9)), key=lambda c: abs(c - m))
            if l >= 0.5 and any((m - t) % 12 == 1 for t in tones) and (m - root) % 12 not in [q_ % 12 for q_ in q]:
                m -= 1                         # a semitone over a chord note only passes, it never stays
            out.append((bar, b, l, int(m)))
    return out


def scale_of(root, kind):
    st = {"minor": (0, 2, 3, 5, 7, 8, 10), "dorian": (0, 2, 3, 5, 7, 9, 10), "major": (0, 2, 4, 5, 7, 9, 11),
          "penta": (0, 3, 5, 7, 10), "blues": (0, 3, 5, 6, 7, 10), "harm": (0, 2, 3, 5, 7, 8, 11)}[kind]
    return sorted((M.NOTE[root] + s) % 12 for s in st)


def form(*parts):
    """("intro", 4), ("a", 8) ... -> [(name, first bar, bars)], total."""
    out, at = [], 0
    for name, n in parts:
        out.append((name, at, n))
        at += n
    return out, at


FORM = (("intro", 4), ("a", 8), ("b", 8), ("a2", 8), ("break", 4), ("b2", 8), ("outro", 2))


def _drums(S, rng, bar, last, kick, snare, hats, kit, kg=0.9):
    for b in kick:
        S.at("kick", kit["kick"](rng), bar, b, kg, rng=rng)
    for b in snare:
        S.at("drums", kit["snare"](rng), bar, b, 0.75, width=0.25, rng=rng)
    for i, b in enumerate(hats):
        S.at("hats", kit["hat"](rng), bar, b, 0.55 if b == int(b) else 0.35, pan=0.22, rng=rng)
    if last:                                  # a fill into the next part
        for b, g in ((3.25, 0.4), (3.5, 0.5), (3.75, 0.65)):
            S.at("drums", kit["snare"](rng), bar, b, g, rng=rng)


def funk(rng, bpm, prog_a, prog_b, root, motif, motif_b):
    """West-coast cruise: synth bass, clean keys, a thin whistling lead."""
    parts, bars = form(*FORM)
    S = Song(bpm, bars, swing=0.12)
    kit = {"kick": M.kick, "snare": lambda r: D.mix(M.snare(r), M.clap(r) * 0.7), "hat": M.hat}
    sc = scale_of(root, "minor")
    for name, first, n in parts:
        prog = prog_b if name.startswith("b") and name != "break" else prog_a
        prev = None
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            r, _q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            if name != "break":
                _drums(S, rng, bar, i == n - 1 and name != "outro", (0, 1.75, 2.5) if i % 2 else (0, 0.75, 2.5), (1, 3), [k * 0.5 for k in range(8)], kit)
                S.at("perc", M.hat(rng, True), bar, 3.5, 0.3, pan=0.3)
                S.at("perc", cowbell(rng), bar, 2.0, 0.12, pan=-0.4)
            for b, l, up in ((0, 0.7, 0), (0.75, 0.3, 0), (1.5, 0.4, 12), (2.5, 0.6, 0), (3.25, 0.3, 7), (3.5, 0.4, 10)):
                if name != "break" or b == 0:
                    S.at("bass", bass_note(rng, F(low + up), l * S.beat * (1 if name != "break" else 3)), bar, b, 0.9)
            v = voiced(sym, 62, prev)
            prev = v
            for b, l in ((0, 1.4), (2.0, 0.4), (2.75, 0.9)) if name != "intro" else ((0, 3.6),):
                for m in v:
                    S.at("keys", epiano(rng, F(m), l * S.beat, 0.8), bar, b, 0.5, pan=-0.2, width=0.4)
            if name in ("b", "b2") and i % 2 == 1:
                S.at("brass", brass(rng, [m + 12 for m in v[-3:]], 0.4), bar, 3.0, 0.5, pan=0.3, width=0.5)
        if name in ("a", "a2", "b2", "break"):
            line = melody(rng, prog, n, sc, 81 if name != "b2" else 84, motif if name[0] == "a" else motif_b)
            notes = [(b * 4 + p, l, m) for b, p, l, m in line]
            S.at("lead", glide_line(notes, S.beat, "sine", 0.07, 0.011, 400, 5200), first, 0, 0.8, width=0.3)
    return S.finish(rng, {"kick": (-13, 0, 0), "drums": (-16, 0.12, 0), "hats": (-27, 0.03, 0), "perc": (-28, 0.1, 0), "bass": (-15, 0, 0.35),
                          "keys": (-21, 0.16, 0.15), "brass": (-23, 0.25, 0), "lead": (-22, 0.28, 0)}, 1.3)


def synthwave(rng, bpm, prog_a, prog_b, root, motif, motif_b):
    parts, bars = form(*FORM)
    S = Song(bpm, bars, human=0.0)
    big = lambda r: D.mix(M.snare(r), D.bp(D.white(r, 0.35), 700, 7000) * D.env_adsr(0.35, 0.001, 0.1, 0.6, 0.03) * 0.6)
    kit = {"kick": lambda r: M.kick(r, 1.0), "snare": big, "hat": M.hat}
    sc = scale_of(root, "minor")
    for name, first, n in parts:
        prog = prog_b if name in ("b", "b2") else prog_a
        prev = None
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            r, q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            if name not in ("intro", "break"):
                _drums(S, rng, bar, i == n - 1 and name != "outro", (0, 1, 2, 3) if name in ("b", "b2") else (0, 2), (1, 3), [0.5, 1.5, 2.5, 3.5], kit)
            for k in range(8):
                S.at("bass", bass_note(rng, F(low + (12 if k % 2 else 0)), S.beat * 0.42), bar, k * 0.5, 0.8 if k % 2 == 0 else 0.6)
            v = voiced(sym, 60, prev)
            prev = v
            S.at("pad", M.pad(rng, [F(m) for m in v], S.beat * 4.3, 1500 + 900 * (name == "b2"), 0.25), bar, 0, 0.6, width=0.9)
            if name != "intro" or i >= 2:
                seq = (v + [v[0] + 12, v[1] + 12])[:5]
                for k in range(16):
                    m = seq[(0, 2, 4, 2, 1, 3, 4, 3)[k % 8] % len(seq)] + 12
                    x = D.osc(0.16, F(m), "saw") * D.env_exp(0.16, 0.05, 0.002)
                    S.at("arp", D.lp(x, 2600), bar, k * 0.25, 0.4, pan=0.45 * math.sin(k * 0.8), width=0.3)
            if i == 0 and name in ("a", "b", "b2", "a2"):
                S.at("perc", crash(rng), bar, 0, 0.5, width=0.8)
        if name in ("a2", "b", "b2", "break"):
            line = melody(rng, prog, n, sc, 74 if name != "b2" else 79, motif if name in ("a2", "break") else motif_b)
            S.at("lead", glide_line([(b * 4 + p, l, m) for b, p, l, m in line], S.beat, "saw", 0.03, 0.007, 350, 3600), first, 0, 0.8, width=0.5)
        if name == "break":
            S.at("perc", M.riser(rng, S.beat * 8), first + n - 2, 0, 0.9, width=1.0)
    return S.finish(rng, {"kick": (-13, 0, 0), "drums": (-16, 0.25, 0), "hats": (-29, 0.05, 0), "perc": (-26, 0.3, 0), "bass": (-16, 0, 0.5),
                          "pad": (-21, 0.3, 0.45), "arp": (-25, 0.3, 0.3), "lead": (-20, 0.3, 0.1)}, 2.4)


def cumbia(rng, bpm, prog_a, prog_b, root, motif, motif_b):
    parts, bars = form(*FORM)
    S = Song(bpm, bars, human=0.005)
    sc = scale_of(root, "harm")
    for name, first, n in parts:
        prog = prog_b if name in ("b", "b2") else prog_a
        prev = None
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            r, q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            for b in (0, 1, 2, 3):
                S.at("perc", scrape(rng, 0.2), bar, b, 0.5, pan=0.4, rng=rng)
                S.at("perc", scrape(rng, 0.09), bar, b + 0.5, 0.4, pan=0.4, rng=rng)
                S.at("perc", scrape(rng, 0.09), bar, b + 0.75, 0.35, pan=0.4, rng=rng)
            if name != "break":
                for b in (0, 2):
                    S.at("kick", kick_dry(rng), bar, b, 0.8, rng=rng)
                for b in (1, 3):
                    S.at("drums", M.rim(rng), bar, b, 0.7, pan=-0.1, rng=rng)
            for b, f, sl in ((0.5, 210, False), (1.0, 330, True), (1.5, 210, False), (2.5, 250, False), (2.75, 250, False), (3.0, 330, True), (3.5, 200, False)):
                S.at("conga", conga(rng, f, sl), bar, b, 0.6, pan=-0.35, rng=rng)
            for b, m, l in ((0, 0, 0.9), (1, q[2] - 12 if low > 30 else q[2], 0.45), (1.5, 0, 0.4), (2, 0, 0.9), (3, q[1], 0.45), (3.5, q[2], 0.4)):
                S.at("bass", bass_note(rng, F(low + m), l * S.beat, "upright"), bar, b, 0.9, rng=rng)
            v = voiced(sym, 62, prev)
            prev = v
            for b in (0.5, 1.5, 2.5, 3.5):
                for m in v[:3]:
                    S.at("keys", string(rng, F(m), 0.22, 0.7), bar, b, 0.45, pan=0.3, rng=rng)
            if name in ("b", "b2") and i % 4 == 3:
                for b in (2, 2.5, 3):
                    S.at("brass", brass(rng, [m + 12 for m in v[-3:]], 0.2), bar, b, 0.6, width=0.5)
        if name != "outro":
            line = melody(rng, prog, n, sc, 74, motif if name not in ("b", "b2") else motif_b)
            for b, p, l, m in line:
                S.at("lead", accordion(rng, F(m), l * S.beat * 0.95), first + b, p, 0.6, pan=-0.1, width=0.3, rng=rng)
                if name in ("b2", "a2"):
                    third = min((s + 12 * k for s in sc for k in range(3, 8) if s + 12 * k <= m - 3), key=lambda c: abs(c - (m - 3.5)))
                    S.at("lead", accordion(rng, F(third), l * S.beat * 0.95), first + b, p, 0.4, pan=0.15, width=0.3, rng=rng)
    return S.finish(rng, {"kick": (-16, 0.03, 0), "drums": (-25, 0.12, 0), "perc": (-29, 0.06, 0), "conga": (-21, 0.12, 0), "bass": (-15, 0.02, 0.2),
                          "keys": (-24, 0.1, 0), "brass": (-22, 0.2, 0), "lead": (-20, 0.16, 0)}, 0.9)


def late_jazz(rng, bpm, prog_a, prog_b, root, motif, motif_b, kind="major", vinyl=True):
    parts, bars = form(("intro", 4), ("a", 8), ("b", 8), ("a2", 8), ("outro", 4))
    S = Song(bpm, bars, swing=0.3, human=0.007)
    sc = scale_of(root, kind)
    for name, first, n in parts:
        prog = prog_b if name == "b" else prog_a
        prev = None
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            nxt = chord(prog[(i + 1) % len(prog)])[0]
            r, q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            if name != "intro":
                for b in (0, 1, 1.5, 2, 3, 3.5):
                    S.at("hats", ride(rng), bar, b, 0.5 if b == int(b) else 0.3, pan=0.35, rng=rng)
                for b in (1, 3):
                    S.at("drums", brush(rng), bar, b, 0.8, pan=-0.1, width=0.3, rng=rng)
                S.at("kick", kick_dry(rng, 0.9), bar, 0, 0.6, rng=rng)
                if rng.random() < 0.5:
                    S.at("kick", kick_dry(rng, 0.9), bar, 2.5, 0.4, rng=rng)
                walk = [low, low + q[1], low + q[2], None]
                tgt = nxt + 24 + (12 if nxt < 4 else 0)
                walk[3] = tgt + (1 if rng.random() < 0.5 else -1)          # leads into the next root
                for k, m in enumerate(walk):
                    S.at("bass", bass_note(rng, F(m), S.beat * 0.92, "upright"), bar, k, 0.9, rng=rng)
            v = voiced(sym, 60, prev)
            prev = v
            hits = ((0, 3.4),) if name in ("intro", "outro") else (((0, 1.3), (2.5, 1.2)) if i % 2 == 0 else ((0.5, 1.6), (3.0, 0.7)))
            for b, l in hits:
                for j, m in enumerate(v):
                    S.at("keys", epiano(rng, F(m), l * S.beat, 0.65), bar, b + j * 0.012, 0.5, pan=-0.25, width=0.5, rng=rng)
        if name != "intro":
            line = melody(rng, prog, n, sc, 74 if name != "b" else 77, motif if name != "b" else motif_b, 0.9)
            if name == "b":
                for b, p, l, m in line:       # guitar takes the bridge
                    S.at("lead", D.lp(string(rng, F(m), min(1.8, l * S.beat + 0.3), 0.3), 2400), first + b, p, 0.8, pan=0.2, rng=rng)
            else:                             # a muted horn
                S.at("lead", D.bp(glide_line([(b * 4 + p + 0.03, l * 0.92, m) for b, p, l, m in line], S.beat, "saw", 0.02, 0.006, 300, 2600), 350, 2100), first, 0, 0.8, width=0.15)
    if vinyl:
        dust = D.crackle(rng, S.length, 9, 0.0012, 900, 7000) * 0.5 + D.lp(D.pink(rng, S.length), 3000) * 0.03
        S.at("dust", dust, 0, 0, 1.0, width=0.4)
    return S.finish(rng, {"kick": (-21, 0.05, 0), "drums": (-25, 0.15, 0), "hats": (-30, 0.12, 0), "bass": (-16, 0.04, 0), "keys": (-19, 0.2, 0),
                          "lead": (-20, 0.3, 0), "dust": (-43, 0, 0)}, 1.6, -17.0)


def rock(rng, bpm, prog_a, prog_b, root, motif, motif_b):
    parts, bars = form(("intro", 4), ("a", 8), ("b", 8), ("a2", 8), ("break", 8), ("b2", 8), ("outro", 2))
    S = Song(bpm, bars, human=0.004)
    sn = lambda r: D.mix(M.snare(r), D.bp(D.white(r, 0.16), 1500, 8000) * D.env_exp(0.16, 0.05) * 0.6)
    kit = {"kick": lambda r: kick_dry(r, 1.1), "snare": sn, "hat": lambda r: M.hat(r, False)}
    sc = scale_of(root, "penta")
    for name, first, n in parts:
        prog = prog_b if name in ("b", "b2") else prog_a
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            r, q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            loud = name in ("b", "b2", "outro")
            if name != "intro" or i >= 2:
                _drums(S, rng, bar, i == n - 1 and name != "outro", (0, 1.5, 2) if not loud else (0, 0.5, 2, 2.5), (1, 3), [k * 0.5 for k in range(8)] if not loud else [], kit)
            if loud:
                for k in range(4):
                    S.at("hats", ride(rng), bar, k, 0.8, pan=0.3, rng=rng)
            if i % 8 == 0 and name != "intro":
                S.at("perc", crash(rng), bar, 0, 0.8, width=0.7)
            for k in range(8):
                S.at("bass", bass_note(rng, F(low), S.beat * 0.48, "pick"), bar, k * 0.5, 0.8, rng=rng)
            g = low + 12
            for side in (-1, 1):              # two takes, left and right
                if loud:
                    for b, l in ((0, 1.45), (1.5, 0.95), (2.5, 1.45)):
                        S.at("guitar", power(rng, g, l * S.beat), bar, b, 0.6, pan=0.75 * side, rng=rng)
                elif name != "break":
                    for k in range(8):
                        S.at("guitar", power(rng, g, S.beat * (0.4 if k not in (3, 6) else 0.9), k not in (3, 6)), bar, k * 0.5, 0.55, pan=0.75 * side, rng=rng)
            if name == "break":
                v = voiced(sym, 64)
                for k in range(8):
                    S.at("clean", string(rng, F(v[(0, 2, 1, 2)[k % 4] % len(v)]), 0.9, 0.6), bar, k * 0.5, 0.6, pan=-0.4 + 0.1 * k, rng=rng)
        if name in ("b2", "a2", "break"):
            line = melody(rng, prog, n, sc, 76 if name != "b2" else 81, motif if name != "b2" else motif_b)
            x = glide_line([(b * 4 + p, l, m) for b, p, l, m in line], S.beat, "saw", 0.025, 0.012, 300, 4500)
            S.at("lead", D.lp(D.saturate(x, 5.0), 3800), first, 0, 0.7, width=0.2)
    return S.finish(rng, {"kick": (-14, 0.02, 0), "drums": (-15, 0.16, 0), "hats": (-28, 0.05, 0), "perc": (-27, 0.2, 0), "bass": (-17, 0, 0.1),
                          "guitar": (-18, 0.08, 0), "clean": (-20, 0.25, 0), "lead": (-20, 0.22, 0)}, 1.1)


def boom_bap(rng, bpm, prog_a, prog_b, root, motif, motif_b):
    parts, bars = form(*FORM)
    S = Song(bpm, bars, swing=0.22, human=0.006)
    crunch = lambda r: D.saturate(D.mix(M.snare(r), M.rim(r) * 0.6), 2.6)
    kit = {"kick": lambda r: D.saturate(kick_dry(r, 1.05) * 1.2, 2.2), "snare": crunch, "hat": M.hat}
    sc = scale_of(root, "blues")
    for name, first, n in parts:
        prog = prog_b if name in ("b", "b2") else prog_a
        prev = None
        for i in range(n):
            bar, sym = first + i, prog[i % len(prog)]
            r, q = chord(sym)
            low = r + 24 + (12 if r < 4 else 0)
            if name not in ("intro", "break"):
                _drums(S, rng, bar, False, (0, 1.75, 2.25) if i % 2 == 0 else (0, 0.75, 2.25, 3.75), (1, 3), [k * 0.5 for k in range(8)], kit)
                for b, l, m in ((0, 1.2, 0), (1.75, 0.4, 0), (2.25, 0.9, q[2] - 12 if low > 31 else q[2]), (3.5, 0.4, q[-1] if len(q) > 3 else 0)):
                    S.at("bass", bass_note(rng, F(low + m), l * S.beat, "upright"), bar, b, 0.95, rng=rng)
            v = voiced(sym, 64, prev)
            prev = v
            chop = ((0, 0.9), (1.5, 0.4), (2.75, 0.8)) if name not in ("b", "b2") else ((0, 0.45), (0.75, 0.45), (2.0, 1.2))
            for b, l in chop:                 # a chopped record: short, dull, always the same take
                x = sum(epiano(np.random.default_rng(5), F(m), l * S.beat, 0.9) for m in v) / len(v)
                S.at("keys", D.saturate(D.bp(x, 180, 2600), 1.6), bar, b, 0.8, pan=-0.15, width=0.5)
            if name in ("b", "b2") and i % 2 == 0:
                S.at("brass", D.lp(brass(rng, [m + 12 for m in v[-2:]], 0.5), 2300), bar, 0, 0.6, pan=0.3, width=0.4)
        if name in ("a2", "b2", "break", "intro"):
            line = melody(rng, prog, n, sc, 76, motif if name != "b2" else motif_b, 0.85)
            for b, p, l, m in line:           # vibes over the top
                t = D.t_axis(1.4)
                x = (np.sin(2 * math.pi * F(m) * t) + 0.3 * np.sin(2 * math.pi * F(m) * 3.98 * t) * np.exp(-t / 0.08)) * np.exp(-t / 0.5) * (1 + 0.25 * np.sin(2 * math.pi * 5 * t))
                S.at("lead", x, first + b, p, 0.5, pan=0.25, width=0.3, rng=rng)
    S.at("dust", D.crackle(rng, S.length, 14, 0.0012, 900, 7000) * 0.5 + D.lp(D.pink(rng, S.length), 4000) * 0.03, 0, 0, 1.0, width=0.4)
    return S.finish(rng, {"kick": (-13, 0.02, 0), "drums": (-15, 0.1, 0), "hats": (-28, 0.04, 0), "bass": (-15, 0.02, 0.25), "keys": (-20, 0.12, 0.2),
                          "brass": (-24, 0.2, 0), "lead": (-23, 0.3, 0), "dust": (-41, 0, 0)}, 1.2)


# ------------------------------------------------------------------------------------ the songs
_CALL = [[(0, 1.5, 4), (1.5, 0.5, 3), (2, 2, 2)], [(0.5, 0.5, 2), (1, 0.5, 3), (1.5, 1.5, 4), (3, 1, 6)],
         [(0, 1, 5), (1, 0.5, 4), (1.5, 0.5, 3), (2, 1.5, 4)], [(0, 3, 2)]]
_RISE = [[(0, 1, 0), (1, 1, 2), (2, 2, 4)], [(0, 1.5, 5), (1.5, 0.5, 4), (2, 2, 2)], [(0, 1, 1), (1, 1, 3), (2, 1.5, 6), (3.5, 0.5, 5)], [(0, 3.5, 4)]]
_TALK = [[(0, 0.5, 4), (0.5, 0.5, 4), (1, 0.5, 5), (1.5, 1, 4), (3, 0.5, 2)], [(0, 0.5, 3), (0.5, 0.5, 3), (1, 0.5, 4), (1.5, 1.5, 2)],
         [(0, 0.5, 4), (0.5, 0.5, 5), (1, 0.5, 6), (1.5, 1, 7), (3, 0.5, 5)], [(0, 0.5, 4), (0.5, 0.5, 3), (1, 0.5, 1), (1.5, 2, 0)]]
_DANCE = [[(0, 0.5, 4), (0.5, 0.25, 5), (0.75, 0.25, 4), (1, 0.5, 3), (1.5, 0.5, 2), (2, 1, 4)], [(0, 0.5, 2), (0.5, 0.5, 3), (1, 0.5, 4), (1.5, 0.5, 2), (2, 1.5, 1)],
          [(0, 0.5, 6), (0.5, 0.25, 7), (0.75, 0.25, 6), (1, 0.5, 5), (1.5, 0.5, 4), (2, 1, 3)], [(0, 0.75, 1), (1, 0.75, 2), (2, 1.5, 0)]]
_LAZY = [[(0.5, 0.5, 2), (1, 1.5, 4), (3, 0.5, 3)], [(0, 2, 2), (2.5, 0.5, 1), (3, 0.5, 2)], [(0.5, 0.5, 4), (1, 0.5, 5), (1.5, 1.5, 6)], [(0, 2.5, 4)]]

SONGS = {
    "MUS_RAD_Vega_01": lambda r: funk(r, 93, ["Am7", "Am7", "Dm7", "E7"], ["Fmaj7", "G", "Am7", "Am7"], "A", _CALL, _RISE),
    "MUS_RAD_Vega_02": lambda r: funk(r, 98, ["Cm7", "Fm7", "Cm7", "G7"], ["Abmaj7", "Bb", "Gm7", "Cm7"], "C", _TALK, _CALL),
    "MUS_RAD_Neon_01": lambda r: synthwave(r, 108, ["Fm", "Db", "Ab", "Eb"], ["Db", "Eb", "Fm", "Ab"], "F", _RISE, _CALL),
    "MUS_RAD_Neon_02": lambda r: synthwave(r, 116, ["Bm", "G", "D", "A"], ["G", "A", "Bm", "F#m"], "B", _CALL, _TALK),
    "MUS_RAD_Faro_01": lambda r: cumbia(r, 96, ["Gm", "Gm", "D7", "Gm"], ["Cm", "Gm", "D7", "Gm"], "G", _DANCE, _TALK),
    "MUS_RAD_Faro_02": lambda r: cumbia(r, 103, ["Am", "Dm", "E7", "Am"], ["F", "G", "E7", "Am"], "A", _TALK, _DANCE),
    "MUS_RAD_Blue_01": lambda r: late_jazz(r, 78, ["Gm9", "C13", "Fmaj9", "Dm9"], ["Bbmaj9", "Am7", "Gm9", "C13"], "F", _LAZY, _RISE),
    "MUS_RAD_Blue_02": lambda r: late_jazz(r, 86, ["Cm9", "F9", "Bbmaj9", "Ebmaj9"], ["Am7b5", "D7b9", "Gm9", "Gm9"], "Bb", _RISE, _LAZY),
    "MUS_RAD_Lot_01": lambda r: rock(r, 132, ["E5", "E5", "G5", "A5"], ["C5", "D5", "E5", "E5"], "E", _TALK, _RISE),
    "MUS_RAD_Lot_02": lambda r: rock(r, 124, ["A5", "A5", "F5", "G5"], ["F5", "C5", "G5", "A5"], "A", _CALL, _TALK),
    "MUS_RAD_Stoop_01": lambda r: boom_bap(r, 88, ["Dm9", "Dm9", "Gm7", "A7"], ["Bbmaj7", "Am7", "Gm7", "A7"], "D", _LAZY, _CALL),
    "MUS_RAD_Stoop_02": lambda r: boom_bap(r, 92, ["Em9", "Am7", "Em9", "B7"], ["Cmaj7", "Bm7", "Am7", "B7"], "E", _CALL, _LAZY),
}


def tuning(rng, v=0):
    """Between two stations: hiss and a scrap of carrier."""
    x = D.bp(D.white(rng, 0.45), 500, 4200) * 0.5
    x += np.sin(2 * math.pi * np.cumsum(np.linspace(2600 - 700 * v, 500 + 500 * v, len(x))) / D.SR) * 0.12
    return D.normalize(D.to_stereo(x * D.env_adsr(0.45, 0.02, 0.05, 0.8, 0.15), 0.3), -14.0)
