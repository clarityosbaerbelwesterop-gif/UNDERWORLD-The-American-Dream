"""UNDERWORLD - every spoken line of the game (T-AUD-04), read from the data the game itself reads.

Never a copied list: missions from GodotProject/Data/Missions, side jobs from neighborhood_jobs.json, street
remarks from barks.json, and the few lines that stand in a script from that script. A line is
{id, group, speaker, text, voice}; `voice` is the key of the casting table that speaks it.
The id is the place of the line (mission.objective.number), so it stays when the text changes.
"""
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GAME = os.path.join(ROOT, "GodotProject")
MISSIONS = os.path.join(GAME, "Data", "Missions")
# The same lists as StoryMissions.DATA_BY_CITY and NY_PACKS (story_missions.gd): a pack replaces whole stations.
CITIES = ["CH1_World_LA.json", "CH2_World_NY.json"]
PACKS = ["CH2_Missions_M11_M13.json", "CH2_Missions_M14_M16.json"]
# Who says the lines of a side job: rosa_job.gd, garage_job.gd, dealer_job.gd, SideJobManager.complete().
JOB_LINE = {"defend": "Tía Rosa", "tail": "Tía Rosa", "ledger": "Tía Rosa", "garage": "Mechanic",
            "recover": "Dealer", "rescue": "Dealer", "consignment": "Dealer"}
JOB_FINISH = {"rescue": "Runner", "garage": "Mechanic", "defend": "Tía Rosa", "tail": "Jason"}
JOB_KEYS = {"half": "Tía Rosa", "spotted": "Jason", "drop": "Jason", "found": "Jason", "gift": "Tía Rosa", "sold": "Marco"}


def _json(*path):
    with open(os.path.join(GAME, *path), encoding="utf-8") as f:
        return json.load(f)


def _dead_drop():
    """M01 is a Godot resource: objectives in the order of the `objectives` array, lines in the order written."""
    with open(os.path.join(MISSIONS, "M01_DeadDrop.tres"), encoding="utf-8") as f:
        src = f.read()
    parts = re.split(r'\[sub_resource type="Resource" id="([^"]+)"\]', src)
    bodies = dict(zip(parts[1::2], parts[2::2]))
    order = re.search(r"\nobjectives = .*", src).group(0)
    objectives = []
    for name in re.findall(r'SubResource\("([^"]+)"\)', order):
        lines = []
        for block in re.findall(r"\{[^{}]*\}", bodies.get(name, "")):
            speaker = re.search(r'"speaker": ("(?:[^"\\]|\\.)*")', block)
            text = re.search(r'"text": ("(?:[^"\\]|\\.)*")', block)
            seconds = re.search(r'"seconds": ([0-9.]+)', block)
            if speaker and text:
                lines.append([float(seconds.group(1)) if seconds else 2.5, json.loads(speaker.group(1)), json.loads(text.group(1))])
        objectives.append({"subtitles": lines})
    return objectives


def chain():
    """The 16 stations as the game plays them."""
    replaced = {}
    for name in PACKS:
        for m in _json("Data", "Missions", name)["missions"]:
            replaced[m["id"]] = m
    out = []
    for name in CITIES:
        for m in _json("Data", "Missions", name)["missions"]:
            m = replaced.get(m["id"], m)
            if m.get("type") == "level":
                m = dict(m, objectives=_dead_drop())
            out.append(m)
    return out


def story():
    out = []
    for m in chain():
        for i, o in enumerate(m.get("objectives", [])):
            for n, (seconds, speaker, text) in enumerate(o.get("subtitles", [])):
                if text.strip():
                    out.append({"id": "%s.%d.%d" % (m["id"], i, n), "group": "story", "speaker": speaker,
                                "text": text, "voice": speaker, "seconds": seconds, "folder": m["id"]})
    return out


def jobs():
    out = []

    def add(ident, speaker, text):
        out.append({"id": ident, "group": "jobs", "speaker": speaker, "text": text, "voice": speaker, "folder": "Jobs"})
    for city, offers in _json("Data", "World", "neighborhood_jobs.json").items():
        if not isinstance(offers, list):
            continue
        for j in offers:
            if "line" in j:
                add(j["id"] + ".line", JOB_LINE[j["type"]], j["line"])
            for key, who in JOB_KEYS.items():
                if key in j:
                    add("%s.%s" % (j["id"], key), who, j[key])
            if "finish" in j:
                add(j["id"] + ".finish", j.get("speaker", JOB_FINISH.get(j["type"], "Dealer")), j["finish"])
    # lines that stand in a script as plain words: _jobs.subtitle("Runner", "Over here! ...")
    scripts = os.path.join(GAME, "Scripts", "world")
    for name in sorted(os.listdir(scripts)):
        if name.endswith(".gd"):
            with open(os.path.join(scripts, name), encoding="utf-8") as f:
                found = re.findall(r'\bsubtitle\("([^"]+)", ("(?:[^"\\]|\\.)*")\)', f.read())
            for n, (who, text) in enumerate(found):
                add("%s.%d" % (name[:-3], n), who, json.loads(text))
    return out


def barks(street_voices):
    """"Jason:rain" has one speaker; a context without a name is said by anybody, so every street voice speaks it."""
    out = []
    for context, lines in _json("Data", "World", "barks.json").items():
        if not isinstance(lines, list):
            continue
        who, _, name = context.partition(":")
        for n, text in enumerate(lines):
            if name:
                out.append({"id": "bark.%s.%s.%d" % (who, name, n), "group": "barks", "speaker": who, "text": text,
                            "voice": who, "folder": "Barks"})
            else:
                for v in street_voices:
                    out.append({"id": "bark.%s.%d.%s" % (context, n, v), "group": "barks", "speaker": v, "text": text,
                                "voice": v, "folder": "Barks"})
    return out


def every_line(casting):
    lines = story() + jobs() + barks(casting["street_voices"])
    seen = {}
    for line in lines:
        if line["id"] in seen:
            raise SystemExit("two lines share the id " + line["id"])
        seen[line["id"]] = line
        line["file"] = "Assets/Audio/VO/%s/VO_%s.ogg" % (line["folder"], re.sub(r"[^A-Za-z0-9]+", "_", line["id"]))
    return lines
