#!/usr/bin/env python3
"""UNDERWORLD - spoken voices for every line of the game (T-AUD-04).

  python3 Tools/voice/build_voices.py --check            every line has its audio and nothing is stale (no model needed)
  python3 Tools/voice/build_voices.py --list             the lines, their speakers and files
  python3 Tools/voice/build_voices.py --report           loudness, shortest and longest clips, pauses (no model needed)
  python3 Tools/voice/build_voices.py --table            the same per line, written to voice_casting/LINES.md
  $VOICE_PY Tools/voice/build_voices.py                  speak what is missing or changed
  $VOICE_PY Tools/voice/build_voices.py --only 'M12*'    only these lines
  $VOICE_PY Tools/voice/build_voices.py --candidates     the casting samples for the owner (MP3)

The model is Kokoro-82M (Apache-2.0, see Docs/ASSET_LICENSES.md) and stays outside the repository:
  $VOICE_PY = a Python 3.12 environment with kokoro==0.9.4, soundfile, scipy; UW_VOICE_MODEL = its folder.
Who speaks with which voice: casting.json. How a word is said: "say" there; it never changes the subtitle.
Written: Assets/Audio/VO/**.ogg (mono Ogg Vorbis, LFS) and GodotProject/Data/Content/voice.json, which the game
reads (VoiceOver) and --check compares with the lines. Loudness: LUFS and TRUE_PEAK below, measured on the
encoded file.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import voice_lines  # noqa: E402

ROOT = voice_lines.ROOT
MANIFEST = os.path.join(ROOT, "GodotProject", "Data", "Content", "voice.json")
CASTING = os.path.join(HERE, "casting.json")
SAMPLES = os.path.join(ROOT, "Docs", "Handoffs", "claude-code", "voice_casting")
MODEL = os.environ.get("UW_VOICE_MODEL", "/tmp/claude-0/voice-models/kokoro")
RATE = 24000
LUFS = -19.0
TRUE_PEAK = -1.0
TOLERANCE = 0.7                 # LU
RECIPE = "kokoro-82m-v1.0/2"    # change the number when synth() or master() changes what is heard
FX = {
    "": "",
    # a voice on the telephone
    "phone": "highpass=f=320:p=2,highpass=f=320:p=2,lowpass=f=3300:p=2,lowpass=f=3300:p=2,equalizer=f=1700:t=q:w=1:g=3,",
}


def load_casting():
    with open(CASTING, encoding="utf-8") as f:
        return json.load(f)


def recipe(line, casting):
    """Everything that decides how a line sounds."""
    over = {}
    for pattern, value in casting.get("lines", {}).items():
        if fnmatch.fnmatchcase(line["id"], pattern):
            over.update(value)
    voice = dict(casting["voices"][over.get("voice", line["voice"])])
    voice.update({k: v for k, v in over.items() if k not in ("voice", "why")})
    spoken = voice.pop("spoken", line["text"])
    words = sorted(casting["say"], key=len, reverse=True)
    spoken = re.sub(r"(?<!\w)(?:%s)(?!\w)" % "|".join(map(re.escape, words)), lambda m: casting["say"][m.group(0)], spoken)
    spoken = spoken.replace(" - ", " \u2014 ")      # a dash is a short stop, not a word
    return {"blend": voice["blend"], "speed": voice.get("speed", 1.0), "pitch": voice.get("pitch", 0.0),
            "beat": voice.get("beat", 0.3),
            "fx": voice.get("fx", ""), "spoken": spoken, "recipe": RECIPE}


def sha(value):
    data = value if isinstance(value, str) else json.dumps(value, sort_keys=True, ensure_ascii=False)
    return hashlib.sha256(data.encode()).hexdigest()[:16]


def file_sha(path):
    """Content hash; a Git LFS pointer (clone without `git lfs pull`) carries it as text."""
    with open(path, "rb") as f:
        data = f.read()
    if data.startswith(b"version https://git-lfs"):
        return re.search(rb"sha256:([0-9a-f]{64})", data).group(1).decode()
    return hashlib.sha256(data).hexdigest()


# --- measuring -------------------------------------------------------------------------------------

def ffmpeg(*args):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", *args], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit("ffmpeg failed: " + r.stderr[-800:])
    return r.stderr


def loudness(path, seconds):
    """(LUFS integrated, dBTP). A clip shorter than the 3 s window is measured as a loop of itself."""
    loops = max(0, int(3.0 / max(seconds, 0.05)))
    text = ffmpeg("-stream_loop", str(loops), "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-")
    tail = text[text.rindex("Summary:"):]
    return (float(re.search(r"I:\s+(-?[\d.]+|-inf) LUFS", tail).group(1)),
            float(re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", tail).group(1)))


def pauses(audio, rate):
    """Longest quiet stretch inside the clip in seconds, and quiet at its head."""
    import numpy as np
    hop = rate // 100
    n = len(audio) // hop
    level = np.sqrt((audio[:n * hop].reshape(n, hop) ** 2).mean(axis=1) + 1e-12)
    loud = 20 * np.log10(level) > -48.0
    if not loud.any():
        return n / 100.0, n / 100.0
    first, last = int(np.argmax(loud)), n - int(np.argmax(loud[::-1]))
    worst = run = 0
    for q in ~loud[first:last]:
        run = run + 1 if q else 0
        worst = max(worst, run)
    return worst / 100.0, first / 100.0


# --- speaking --------------------------------------------------------------------------------------

class Speaker:
    def __init__(self):
        import torch
        from kokoro import KModel
        from misaki import en
        torch.set_num_threads(int(os.environ.get("UW_VOICE_THREADS", "2")))
        self.torch = torch
        self.model = KModel(repo_id="hexgrad/Kokoro-82M", config=os.path.join(MODEL, "config.json"),
                            model=os.path.join(MODEL, "kokoro-v1_0.pth")).eval()
        self.g2p = {"a": en.G2P(trf=False, british=False, fallback=None, unk="❓"),
                    "b": en.G2P(trf=False, british=True, fallback=None, unk="❓")}
        self.packs = {}

    def pack(self, blend):
        total = 0.0
        out = None
        for name, weight in blend.items():
            if name not in self.packs:
                self.packs[name] = self.torch.load(os.path.join(MODEL, "voices", name + ".pt"), weights_only=True)
            part = self.packs[name] * weight
            out = part if out is None else out + part
            total += weight
        return out / total

    def phonemes(self, spoken, accent="a"):
        ps, _ = self.g2p[accent](spoken)
        if "❓" in ps:
            raise SystemExit("no pronunciation for a word in %r -> %s (add it to \"say\" in casting.json)" % (spoken, ps))
        return ps

    def synth(self, how):
        import numpy as np
        import scipy.signal as ss
        ps = self.phonemes(how["spoken"])
        shift = 2.0 ** (how["pitch"] / 12.0)
        with self.torch.no_grad():
            pack = self.pack(how["blend"])
            out = self.model(ps, pack[len(ps) - 1], how["speed"] / shift, return_output=True)
        audio = breathe(out.audio.numpy().astype(np.float64), ps, out.pred_dur.tolist(), how["beat"], shift)
        if abs(shift - 1.0) > 1e-3:      # a bigger or smaller body: pitch and formants together, same length
            audio = ss.resample(audio, int(round(len(audio) / shift)))
        return trim(audio), ps


def breathe(audio, ps, frames, beat, shift):
    """The model runs from one sentence into the next. Where a sentence ends (. ! ? and the dash) the quietest spot is
    stretched to `beat` seconds. `frames` = length of every phoneme, 600 samples each, with one before and one after."""
    import numpy as np
    if len(frames) != len(ps) + 2:
        raise SystemExit("phonemes the model does not know in " + ps)
    at = np.cumsum([0] + frames) * 600
    cuts = []
    for i, c in enumerate(ps[:-1]):
        if c in ".!?\u2014" and ps[i + 1] == " " and ps[i + 1:].strip():
            a, b = int(at[i + 1]), int(min(at[i + 3], len(audio)))      # the mark and the space behind it
            if a > 0.15 * RATE and b - a > 480:
                cuts.append((a, b))
    out, last = [], 0
    for a, b in cuts:
        level = np.sqrt(np.convolve(audio[a:b] ** 2, np.ones(240) / 240, "same"))
        quiet = level < max(level.min() * 3.0, 0.004)
        spot = a + int(np.argmin(level))
        missing = int(beat * shift * RATE) - int(quiet.sum())
        if missing > 0:
            fade = min(96, spot - last)
            head = audio[last:spot].copy()
            head[-fade:] *= np.linspace(1, 0, fade)
            audio[spot:spot + 96] *= np.linspace(0, 1, len(audio[spot:spot + 96]))
            out += [head, np.zeros(missing)]
            last = spot
    return np.concatenate(out + [audio[last:]])


def trim(audio, rate=RATE):
    """Speech starts with the subtitle: no silence at the head, a breath at the end, no clicks."""
    import numpy as np
    hop = rate // 200
    n = len(audio) // hop
    level = 20 * np.log10(np.sqrt((audio[:n * hop].reshape(n, hop) ** 2).mean(axis=1)) + 1e-9)
    loud = np.nonzero(level > max(level.max() - 42.0, -60.0))[0]
    if len(loud) == 0:
        raise SystemExit("the model returned silence")
    a = max(0, loud[0] * hop - int(0.02 * rate))
    b = min(len(audio), (loud[-1] + 1) * hop + int(0.12 * rate))
    cut = audio[a:b].copy()
    fade = int(0.008 * rate)
    cut[:fade] *= np.linspace(0, 1, fade)
    tail = int(0.06 * rate)
    cut[-tail:] *= np.linspace(1, 0, tail) ** 2
    return cut


def master(audio, fx, target, encoder):
    """Even level, then the wanted loudness; repeated until the ENCODED file measures right."""
    import soundfile as sf
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, "raw.wav")
        even = os.path.join(tmp, "even.wav")
        sf.write(raw, audio, RATE, subtype="FLOAT")
        seconds = len(audio) / RATE
        ffmpeg("-y", "-i", raw, "-af", "highpass=f=65," + FX[fx] + "volume=%.2fdB," % (-23.0 - loudness(raw, seconds)[0])
               + "acompressor=threshold=-24dB:ratio=2.5:attack=6:release=140:knee=6", "-c:a", "pcm_f32le", even)
        gain = LUFS - loudness(even, seconds)[0]
        limit = -2.2
        for _ in range(8):
            ffmpeg("-y", "-i", even, "-af", "volume=%.2fdB,alimiter=limit=%.4f:attack=2:release=40:level=0" % (gain, 10 ** (limit / 20)),
                   "-ar", str(RATE), "-ac", "1", *encoder, "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", target)
            level, peak = loudness(target, seconds)
            if abs(level - LUFS) <= 0.25 and peak <= TRUE_PEAK:
                break
            gain += LUFS - level
            if peak > TRUE_PEAK:
                limit -= peak - TRUE_PEAK + 0.2
        return level, peak


OGG = ["-c:a", "libvorbis", "-q:a", "5"]
MP3 = ["-c:a", "libmp3lame", "-b:a", "64k"]


def speak(speaker, line, how, target, encoder=OGG):
    import soundfile as sf
    os.makedirs(os.path.dirname(target), exist_ok=True)
    audio, ps = speaker.synth(how)
    level, peak = master(audio, how["fx"], target, encoder)
    back, rate = sf.read(target)
    gap, head = pauses(back, rate)
    return {"speaker": line["speaker"], "text": line["text"], "voice": line["voice"], "group": line["group"],
            "file": line.get("file", ""), "text_sha": sha(line["text"]), "recipe_sha": sha(how), "file_sha256": file_sha(target),
            "seconds": round(len(back) / rate, 3), "lufs": round(level, 2), "true_peak": round(peak, 2),
            "pause": gap, "head": head, "phonemes": ps}


# --- commands --------------------------------------------------------------------------------------

def read_manifest():
    if not os.path.exists(MANIFEST):
        return {}
    with open(MANIFEST, encoding="utf-8") as f:
        return json.load(f)["lines"]


def bodies(casting):
    """Which street voice a passer-by has: by the sex of the body model (Config/Characters)."""
    out = {}
    folder = os.path.join(ROOT, "Config", "Characters")
    for name in sorted(os.listdir(folder)):
        if name.startswith("SK_") and name.endswith(".json"):
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                male = json.load(f)["macro"]["gender"] > 0.5
            out[name[:-5]] = casting["street_bodies"].get(name[:-5], casting["street_default"]["m" if male else "f"])
    return out


def write_manifest(entries, lines, casting):
    data = {"_doc": "T-AUD-04 spoken lines. Generated by Tools/voice/build_voices.py - do not edit. The game finds a line by "
                    "speaker and text; `seconds` is the length of the clip.",
            "bodies": bodies(casting), "lines": {l["id"]: entries[l["id"]] for l in lines if l["id"] in entries}}
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent="\t")
        f.write("\n")


def problem(line, how, entry):
    """Why a line needs a new clip ("" = it does not)."""
    if entry is None:
        return "no audio"
    path = os.path.join(ROOT, entry["file"])
    if entry["file"] != line["file"] or not os.path.exists(path):
        return "file missing"
    if entry["text_sha"] != sha(line["text"]) or entry["speaker"] != line["speaker"]:
        return "the text changed"
    if entry["recipe_sha"] != sha(how):
        return "voice or pronunciation changed"
    if entry["file_sha256"] != file_sha(path):
        return "the file is not the one that was measured"
    return ""


def check(lines, casting):
    entries = read_manifest()
    bad = []
    for line in lines:
        entry = entries.get(line["id"])
        why = problem(line, recipe(line, casting), entry)
        if not why and (abs(entry["lufs"] - LUFS) > TOLERANCE or entry["true_peak"] > TRUE_PEAK or entry["seconds"] < 0.3):
            why = "level or length out of bounds"
        if why:
            bad.append("%s: %s" % (line["id"], why))
    for ident in sorted(set(entries) - {l["id"] for l in lines}):
        bad.append("%s: audio of a line that is gone" % ident)
    wanted = {l["file"] for l in lines}
    for folder, _, names in os.walk(os.path.join(ROOT, "Assets", "Audio", "VO")):
        for name in names:
            rel = os.path.relpath(os.path.join(folder, name), ROOT)
            if name.endswith(".ogg") and rel not in wanted:
                bad.append("%s: belongs to no line" % rel)
    for b in bad:
        print("[VOICE][FAIL] " + b)
    print("[VOICE] %d of %d lines have their audio: %s" % (len(lines) - len({b.split(":")[0] for b in bad} & {l["id"] for l in lines}),
                                                          len(lines), "FAIL (%d)" % len(bad) if bad else "PASS"))
    return 1 if bad else 0


def build(lines, casting, only, force):
    entries = read_manifest()
    ids = {l["id"] for l in lines}
    old = {(e["text_sha"], e["recipe_sha"]): e for e in entries.values() if os.path.exists(os.path.join(ROOT, e["file"]))}
    todo = [(l, recipe(l, casting)) for l in lines if fnmatch.fnmatchcase(l["id"], only)]
    todo = [(l, how, problem(l, how, entries.get(l["id"]))) for l, how in todo]
    todo = [t for t in todo if t[2] or force]
    print("[VOICE] %d clips to speak" % len(todo))
    speaker = None
    for n, (line, how, why) in enumerate(todo):
        target = os.path.join(ROOT, line["file"])
        twin = old.get((sha(line["text"]), sha(how)))
        if twin is not None and not force and twin["speaker"] == line["speaker"] and twin["file"] != line["file"]:
            os.makedirs(os.path.dirname(target), exist_ok=True)      # the line only moved: same words, same voice
            with open(os.path.join(ROOT, twin["file"]), "rb") as a, open(target, "wb") as b:
                b.write(a.read())
            entries[line["id"]] = dict(twin, file=line["file"], voice=line["voice"], group=line["group"])
        else:
            speaker = speaker or Speaker()
            entries[line["id"]] = speak(speaker, line, how, target)
        e = entries[line["id"]]
        print("[VOICE] %d/%d %s (%s) %.2f s %.1f LUFS %.1f dBTP  %s" % (n + 1, len(todo), line["id"], why or "forced", e["seconds"],
                                                                      e["lufs"], e["true_peak"], e["phonemes"]), flush=True)
        write_manifest(entries, lines, casting)
    for line in lines:
        if line["id"] in entries:
            entries[line["id"]]["voice"] = line["voice"]
    for ident in set(entries) - ids:
        path = os.path.join(ROOT, entries[ident]["file"])
        if entries[ident]["file"] not in {l["file"] for l in lines}:
            for p in (path, path + ".import"):
                if os.path.exists(p):
                    os.remove(p)
    write_manifest(entries, lines, casting)


def candidates(casting):
    """For the owner: three voices each for the leading people, the same two lines, one MP3 per voice."""
    import numpy as np
    speaker = Speaker()
    by_id = {l["id"]: l for l in voice_lines.every_line(casting)}
    for who, part in casting["candidates"].items():
        for name, voice in part["voices"].items():
            both = []
            for ident in part["lines"]:
                how = recipe(by_id[ident], {"voices": {by_id[ident]["voice"]: voice}, "say": casting["say"]})
                both += [speaker.synth(how)[0], np.zeros(int(0.7 * RATE))]
            os.makedirs(SAMPLES, exist_ok=True)
            target = os.path.join(SAMPLES, "%s_%s.mp3" % (who, name))
            level, peak = master(np.concatenate(both[:-1]), "", target, MP3)
            print("[VOICE] %s %.1f LUFS %.1f dBTP" % (os.path.relpath(target, ROOT), level, peak), flush=True)


def report(lines):
    entries = read_manifest()
    have = [(l["id"], entries[l["id"]]) for l in lines if l["id"] in entries]
    level = [e["lufs"] for _, e in have]
    print("clips %d of %d, %.1f minutes, %.1f MB" % (len(have), len(lines), sum(e["seconds"] for _, e in have) / 60,
                                                    sum(os.path.getsize(os.path.join(ROOT, e["file"])) for _, e in have) / 1e6))
    for g in ("story", "jobs", "barks"):
        print("  %s: %d of %d" % (g, sum(e["group"] == g for _, e in have), sum(l["group"] == g for l in lines)))
    print("LUFS min %.2f max %.2f, highest true peak %.2f dBTP" % (min(level), max(level), max(e["true_peak"] for _, e in have)))
    by_time = sorted(have, key=lambda p: p[1]["seconds"])
    rate = sorted(have, key=lambda p: len(p[1]["text"]) / p[1]["seconds"])
    for title, some in (("shortest", by_time[:3]), ("longest", by_time[-3:]), ("slowest", rate[:3]), ("fastest", rate[-3:])):
        for ident, e in some:
            print("  %s %s %.2f s, %.1f letters/s: %s" % (title, ident, e["seconds"], len(e["text"]) / e["seconds"], e["text"]))
    for ident, e in have:
        if e["pause"] > 0.6 or e["head"] > 0.08:
            print("  quiet %s: pause %.2f s, head %.2f s: %s" % (ident, e["pause"], e["head"], e["text"]))


def table(lines):
    """Every line with what was measured on its encoded file."""
    entries = read_manifest()
    out = ["# T-AUD-04: every line and its measurements", "",
           "Written by `Tools/voice/build_voices.py --table` from `GodotProject/Data/Content/voice.json`; do not edit.",
           "Measured on the encoded file (ffmpeg ebur128), not heard. Pause = longest quiet stretch inside the clip.", "",
           "| Line | Voice | Length s | LUFS | True peak dBTP | Letters/s | Pause s | Text |", "|---|---|---|---|---|---|---|---|"]
    for line in lines:
        e = entries.get(line["id"])
        if e is None:
            out.append("| %s | %s | - | - | - | - | - | %s |" % (line["id"], line["voice"], line["text"]))
        else:
            out.append("| %s | %s | %.2f | %.1f | %.1f | %.1f | %.2f | %s |" % (
                line["id"], e["voice"], e["seconds"], e["lufs"], e["true_peak"], len(e["text"]) / e["seconds"], e["pause"], e["text"]))
    with open(os.path.join(SAMPLES, "LINES.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for flag in ("--check", "--list", "--report", "--table", "--force", "--candidates"):
        ap.add_argument(flag, action="store_true")
    ap.add_argument("--only", default="*", help="id pattern, e.g. 'M12*' or 'bark.Jason*'")
    args = ap.parse_args()
    casting = load_casting()
    lines = voice_lines.every_line(casting)
    if args.list:
        for l in lines:
            print("%s | %s | %s | %s" % (l["id"], l["speaker"], l["text"], l["file"]))
        return 0
    if args.check:
        return check(lines, casting)
    if args.report:
        return report(lines)
    if args.table:
        return table(lines)
    if args.candidates:
        return candidates(casting)
    for l in lines:                                  # the manifest names the voice that is heard
        for pattern, value in casting["lines"].items():
            if fnmatch.fnmatchcase(l["id"], pattern):
                l["voice"] = value.get("voice", l["voice"])
    build(lines, casting, args.only, args.force)
    return check(lines, casting) if args.only == "*" else 0


if __name__ == "__main__":
    sys.exit(main())
