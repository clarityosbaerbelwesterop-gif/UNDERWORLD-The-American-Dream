"""UI sounds and the synthesized instruments of the music (T-AUD-01): drums, 808 with glide, pads, risers.

The score itself is in score.py, the car radio in radio.py.
"""
import math

import numpy as np

from . import dsp as D

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7,
        "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(name, octave):
    return 440.0 * 2 ** ((NOTE[name] + 12 * (octave + 1) - 69) / 12.0)


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


# ----------------------------------------------------------------------------- instruments
def kick(rng, punch=1.0):
    body = D.sine_sweep(0.5, 160 * punch, 45, curve=9.0) * D.env_exp(0.5, 0.16, 0.0005)
    click = D.hp(D.white(rng, 0.01), 2500) * D.env_exp(0.01, 0.0015) * 0.5
    return D.saturate(D.mix(body, click) * 1.3, 1.8)


def snare(rng):
    tone = D.modal(0.3, [(190, 0.7, 0.05), (330, 0.4, 0.03)], rng)
    noise = D.bp(D.white(rng, 0.3), 1200, 9000) * D.env_exp(0.3, 0.07, 0.0005)
    return D.saturate((tone + noise * 1.1) * 0.9, 1.5)


def clap(rng):
    out = D.silence(0.3)
    for i, dt in enumerate((0.0, 0.009, 0.018, 0.028)):
        b = D.bp(D.white(rng, 0.25), 900, 6000) * D.env_exp(0.25, 0.01 if i < 3 else 0.08)
        out = D.mix(out, (b, dt))
    return out * 0.8


def hat(rng, open_=False):
    dur = 0.35 if open_ else 0.06
    metal = sum(D.osc(dur, f, "square") for f in (2950, 3540, 4720, 5920, 7310, 8460)) / 6
    n = D.hp(metal * 0.6 + D.white(rng, dur) * 0.6, 7000) * D.env_exp(dur, 0.12 if open_ else 0.015, 0.0003)
    return n * 0.5


def rim(rng):
    return D.mix(D.modal(0.1, [(1650, 0.6, 0.01), (2400, 0.3, 0.008)], rng), D.hp(D.white(rng, 0.02), 3000) * D.env_exp(0.02, 0.002) * 0.4)


def sub808(freq, dur, glide_from=None):
    tt = D.t_axis(dur)
    f = np.full_like(tt, freq)
    if glide_from:
        f = freq + (glide_from - freq) * np.exp(-tt / 0.05)
    s = np.sin(2 * math.pi * np.cumsum(f) / D.SR)
    env = D.env_adsr(dur, 0.003, 0.15, 0.7, min(0.12, dur * 0.4))
    return D.saturate(s * env * 1.4, 2.0)


def pad(rng, freqs, dur, cutoff=1200.0, attack=0.8):
    out = np.zeros(D.n_of(dur))
    for f in freqs:
        out += D.supersaw(dur, f, 7, 0.011, rng)
    out = D.lp(out / len(freqs), cutoff, order=4)
    return out * D.env_adsr(dur, attack, 0.5, 0.85, min(1.2, dur * 0.3))


def riser(rng, dur):
    n = D.white(rng, dur)
    out = D.sweep_lp(n, 300, 9000, 1.6) * np.linspace(0, 1, D.n_of(dur)) ** 2
    return out * 0.4


# ----------------------------------------------------------------------------- sequencer
class Track:
    def __init__(self, bpm, bars, beats_per_bar=4):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.bars = bars
        self.length = bars * beats_per_bar * self.beat
        self.tail = 4.0
        self.buf = np.zeros((D.n_of(self.length + self.tail), 2))

    def place(self, sig, beat_pos, gain=1.0, pan=0.0, width=0.0):
        st = D.to_stereo(sig, width, pan=pan) if sig.ndim == 1 else sig
        s = D.n_of(beat_pos * self.beat)
        m = min(len(st), len(self.buf) - s)
        if m > 0:
            self.buf[s:s + m] += st[:m] * gain

    def render_loop(self):
        """Fold the tail (reverb/decay past the loop end) back onto the head -> bar-exact seamless loop."""
        L = D.n_of(self.length)
        out = self.buf[:L].copy()
        tail = self.buf[L:]
        out[:len(tail)] += tail
        return out


def _bus_reverb(rng, x, rt=2.2, wet=0.35):
    ir = D.make_ir(rt * 1.2, rt, rng, early=[(0.013, 0.3), (0.021, 0.25), (0.034, 0.2)], damping=6000, predelay=0.02)
    y = D.convolve(x, ir, wet=wet)
    return y[:len(x)]


# ----------------------------------------------------------------------------- UI
def ui_click(rng, v=0):
    c = D.mix(D.modal(0.08, [(2400, 0.7, 0.008), (4100, 0.3, 0.004)], rng), D.hp(D.white(rng, 0.02), 4000) * D.env_exp(0.02, 0.001) * 0.3)
    return D.normalize(D.to_stereo(c, 0.2), -9.0)


def ui_hover(rng, v=0):
    c = D.osc(0.06, 1800, "sine") * D.env_exp(0.06, 0.012, 0.002)
    return D.normalize(D.to_stereo(c, 0.2), -16.0)


def ui_back(rng, v=0):
    c = D.sine_sweep(0.12, 1200, 600, 3) * D.env_exp(0.12, 0.03, 0.002)
    return D.normalize(D.to_stereo(c, 0.2), -11.0)


def _bell(rng, f, dur, idx=2.0):
    tt = D.t_axis(dur)
    mod = np.sin(2 * math.pi * f * 3.5 * tt) * idx * np.exp(-tt / (dur * 0.2))
    return np.sin(2 * math.pi * f * tt + mod) * np.exp(-tt / (dur * 0.3))


def ui_objective_new(rng, v=0):
    out = D.mix(_bell(rng, hz("A", 5), 1.2), (_bell(rng, hz("E", 6), 1.2) * 0.8, 0.09))
    out = D.to_stereo(out, 0.6)
    return D.normalize(_bus_reverb(rng, D.pad_to(out, 1.8), 1.2, 0.25), -6.0)


def ui_objective_complete(rng, v=0):
    out = D.mix(_bell(rng, hz("D", 5), 1.5), (_bell(rng, hz("F#", 5), 1.5), 0.07), (_bell(rng, hz("A", 5), 1.5), 0.14),
                (_bell(rng, hz("D", 6), 1.8) * 0.9, 0.21))
    sub = D.lp(D.sine_sweep(0.6, 200, 70, 4) * D.env_exp(0.6, 0.15), 300) * 0.5
    out = D.mix(D.to_stereo(out, 0.6), D.to_stereo(sub, 0))
    return D.normalize(_bus_reverb(rng, D.pad_to(out, 2.4), 1.4, 0.25), -4.0)


def ui_checkpoint(rng, v=0):
    out = D.mix(_bell(rng, hz("G", 5), 1.0, 1.0), (_bell(rng, hz("D", 6), 1.0, 1.0), 0.12))
    return D.normalize(D.to_stereo(D.pad_to(out, 1.3), 0.5), -8.0)


def ui_cash(rng, v=0):
    coins = D.granular_tinkle(rng, 0.7, 40, 3000, 7500, 0.01, 0.05, 5.0)
    reg = D.mix(_bell(rng, hz("E", 6), 0.8, 0.6), (_bell(rng, hz("B", 6), 0.9, 0.6) * 0.7, 0.08))
    out = D.mix(coins * 0.5, (reg * 0.6, 0.05))
    return D.normalize(D.to_stereo(out, 0.6), -6.0)


def ui_hitmarker(rng, v=0):
    c = D.mix(D.hp(D.white(rng, 0.05), 2500) * D.env_exp(0.05, 0.006), D.osc(0.05, 3200) * D.env_exp(0.05, 0.01) * 0.4)
    return D.normalize(D.to_stereo(c, 0.1), -10.0)


def ui_killmarker(rng, v=0):
    c = D.mix(ui_hitmarker(rng)[:, 0], (D.sine_sweep(0.25, 900, 300, 4) * D.env_exp(0.25, 0.06) * 0.6, 0.02))
    return D.normalize(D.to_stereo(c, 0.2), -8.0)


def ui_phone_ring(rng, seconds=3.0):
    """Original two-tone handset ringtone (loop)."""
    out = D.silence(seconds)
    for k in range(int(seconds / 1.5)):
        for i in range(10):
            f = 1300 if i % 2 == 0 else 1650
            b = D.osc(0.045, f) * D.env_adsr(0.045, 0.003, 0.01, 0.8, 0.01)
            out = D.mix(out, (b, k * 1.5 + i * 0.05))
    out = D.pad_to(out, seconds)
    out = D.bp(out, 400, 5000)
    return D.normalize(D.to_stereo(out, 0.0), -8.0)


def ui_phone_notify(rng, v=0):
    out = D.mix(_bell(rng, 1568, 0.4, 0.8), (_bell(rng, 2093, 0.5, 0.8), 0.1))
    return D.normalize(D.to_stereo(D.pad_to(out, 0.7), 0.2), -8.0)


def ui_wanted(rng, v=0):
    out = D.silence(0.9)
    for i, f in enumerate((660, 880, 660, 880)):
        out = D.mix(out, (D.osc(0.12, f, "square") * D.env_adsr(0.12, 0.005, 0.03, 0.6, 0.04) * 0.3, i * 0.16))
    return D.normalize(D.to_stereo(D.lp(out, 3000), 0.3), -9.0)
