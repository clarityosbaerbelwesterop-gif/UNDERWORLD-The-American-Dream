#!/usr/bin/env python3
"""Static campaign linkage gate. No Godot, LFS, scene import or playthrough required."""
import argparse
import copy
import json
import re
from pathlib import Path

CHAPTERS = {
    "LA": ("M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings"),
    "NY": ("M06_NewYork", "M07_Brooklyn", "M08_Production", "M09_BankJob",
           "M10_TheFarm", "M11_Revenge", "M12_Taken", "M13_GoldDepot",
           "M14_Revelation", "M15_Finale", "M16_Epilogue"),
}
FILES = {"LA": "CH1_World_LA.json", "NY": "CH2_World_NY.json"}
# The game replaces whole NY stations from these files (StoryMissions.NY_PACKS); check what is played.
PACKS = {
    "CH2_Missions_M11_M13.json": ("M11_Revenge", "M12_Taken", "M13_GoldDepot"),
    "CH2_Missions_M14_M16.json": ("M14_Revelation", "M15_Finale", "M16_Epilogue"),
}
TYPES = {"area", "car", "prop", "action", "plane", "npc", "package", "bank_lobby"}
KINDS = {"NONE", "ENTER_AREA", "SURVIVE", "INTERACT", "DELIVER", "REACH"}
M01_SCENE = "res://Scenes/Game_M01.tscn"
NY_SCENE = "res://Scenes/World/NY_World.tscn"


def valid_scene(project, uri):
    if not isinstance(uri, str) or not uri.startswith("res://Scenes/") or not uri.endswith(".tscn"):
        return False
    path = (project / uri[6:]).resolve()
    return path.is_relative_to(project / "Scenes") and path.is_file()


def finite_number(value):
    return type(value) in (float, int) and float("-inf") < value < float("inf")


def xyz(value):
    return isinstance(value, list) and len(value) == 3 and all(map(finite_number, value))


def validate(project, chapters):
    issues = []
    seen = set()

    def need(condition, location, message):
        if not condition:
            issues.append(f"{location}: {message}")

    for city, expected in CHAPTERS.items():
        missions = chapters[city]
        need(tuple(m.get("id") for m in missions) == expected, city, "chapter identity/order mismatch")
        world = project / "Scenes/World" / f"{city}_World.tscn"
        need(world.is_file() and "res://Scripts/world/story_missions.gd" in world.read_text(),
             city, "world scene does not link StoryMissions")
        for m in missions:
            mid = m.get("id", "")
            need(isinstance(mid, str) and bool(re.fullmatch("M[0-9]{2}_[A-Za-z0-9]+", mid)),
                 city, "invalid mission id")
            need(mid not in seen, mid, "duplicate mission id")
            seen.add(mid)
            title = m.get("title")
            need(isinstance(title, str) and bool(title.strip()), mid, "missing title")
            need(xyz(m.get("start")), mid, "invalid mission marker coordinates")

            if mid == "M01_DeadDrop":
                need(m.get("type") == "level" and m.get("scene") == M01_SCENE
                     and valid_scene(project, m.get("scene")), mid, "invalid standalone scene link")
            else:
                need("type" not in m and "scene" not in m, mid, "unexpected standalone scene link")
            if mid == "M05_Wings":
                need(m.get("chapter_end") is True and m.get("next_scene") == NY_SCENE
                     and valid_scene(project, m.get("next_scene")), mid, "invalid Brooklyn handoff")
            else:
                need("next_scene" not in m, mid, "unexpected scene hop")

            refs = {}
            groups = set()

            def add_set(entries, location):
                for entry in entries:
                    name, kind = entry.get("name"), entry.get("type")
                    need(isinstance(name, str) and bool(re.fullmatch("[A-Za-z0-9_]+", name)),
                         location, "invalid set node name")
                    need(name not in refs, location, f"duplicate set node {name!r}")
                    need(kind in TYPES and xyz(entry.get("pos")), location, f"invalid set node {name!r}")
                    refs[name] = kind
                    if kind in {"package", "action"}:
                        refs[f"{name}/Interact"] = "interactable"
                    if kind == "npc" and entry.get("hostile") is True:
                        groups.add("mission_enemies")
                        if entry.get("group"):
                            groups.add(entry["group"])

            add_set(m.get("set", []), mid)
            objectives = m.get("objectives", [])
            need(bool(objectives) or mid == "M01_DeadDrop", mid, "no story objectives")
            for i, obj in enumerate(objectives, 1):
                at = f"{mid} objective {i}"
                kind, target = obj.get("kind"), obj.get("target")
                need(kind in KINDS, at, f"unknown objective kind {kind!r}")
                if kind in {"REACH", "ENTER_AREA", "DELIVER", "INTERACT"}:
                    need(target in refs, at, f"unresolved target {target!r}")
                if target in refs:
                    allowed = {
                        "REACH": {"area"}, "ENTER_AREA": {"area", "car", "plane"},
                        "DELIVER": {"area"}, "INTERACT": {"interactable"},
                    }
                    need(kind not in allowed or refs[target] in allowed[kind], at,
                         f"wrong target type for {target!r}")
                if "cam_on" in obj:
                    need(refs.get(obj["cam_on"]) == "npc", at, "unresolved dialogue NPC")
                if "require_in" in obj:
                    need(refs.get(obj["require_in"]) in {"car", "plane"}, at, "unresolved vehicle")
                add_set(obj.get("spawn", []), at)
                for name in obj.get("kill", []):
                    need(refs.get(name) == "npc", at, f"unresolved NPC {name!r}")
                if kind == "SURVIVE":
                    need(obj.get("group", "mission_enemies") in groups, at, "no matching hostile group")
                if kind == "NONE":
                    completion = (finite_number(obj.get("auto")) and obj["auto"] > 0) or (
                        obj.get("require_wanted_clear") is True or "require_in" in obj
                        or finite_number(obj.get("require_alt"))
                        or finite_number(obj.get("require_beyond_x")))
                    need(completion, at, "no recognized completion condition")
                for fx in obj.get("fx", []):
                    need(valid_scene(project, fx.get("scene")) and xyz(fx.get("pos")), at, "invalid FX scene link")

    # The standalone level uses GameBoot/MissionData rather than inline JSON objectives.
    entry = project / M01_SCENE[6:]
    boot = project / "Scripts/game/game_boot.gd"
    level = project / "Scenes/Levels/LA_CallowayAve.tscn"
    resource = project / "Data/Missions/M01_DeadDrop.tres"
    if all(p.is_file() for p in (entry, boot, level, resource)):
        need("res://Scripts/game/game_boot.gd" in entry.read_text()
             and "res://Scenes/Levels/LA_CallowayAve.tscn" in boot.read_text()
             and "res://Data/Missions/M01_DeadDrop.tres" in level.read_text(),
             "M01", "scene → GameBoot → Calloway → MissionData chain broken")
        level_nodes = set()
        for line in level.read_text().splitlines():
            match = re.match(r'^\[node name="([^"]+)" .*?parent="([^"]+)"', line)
            if match:
                name, parent = match.groups()
                level_nodes.add(name if parent == "." else f"{parent}/{name}")
        data = resource.read_text()
        need('id = "M01_DeadDrop"' in data, "M01", "MissionData id mismatch")
        for target in re.findall(r'^target_path = NodePath\("([^"]+)"\)', data, re.M):
            need(target in level_nodes, "M01", f"unresolved scene target {target!r}")
    else:
        issues.append("M01: missing standalone entry, GameBoot, Calloway scene or MissionData")
    return issues


def load_chapters(project, packs=PACKS):
    folder = project / "Data/Missions"
    chapters = {city: json.loads((folder / name).read_text())["missions"] for city, name in FILES.items()}
    issues = []
    for name, ids in packs.items():
        station = {m.get("id"): m for m in json.loads((folder / name).read_text())["missions"]}
        if tuple(station) != ids:
            issues.append(f"{name}: expected {ids}, found {tuple(station)}")
        chapters["NY"] = [station.get(m["id"], m) for m in chapters["NY"]]
    return chapters, issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[1],
                        help="repository root (defaults to this script's parent)")
    args = parser.parse_args()
    project = (args.root / "GodotProject").resolve()
    chapters, issues = load_chapters(project)
    issues += validate(project, chapters)
    if issues:
        print("[LEVEL] FAIL\n" + "\n".join(issues))
        return 1
    print("[LEVEL] PASS 16 ordered linked story entries (5 LA + 11 NY); static contract only")
    for label, mutate, reason in [
        ("duplicate ID", lambda c: c["LA"][1].update(id="M00_Arrival"), "duplicate mission id"),
        ("broken objective", lambda c: c["NY"][3]["objectives"][0].update(target="Area_Missing"),
         "unresolved target"),
        ("unreachable objective completion", lambda c: c["LA"][4]["objectives"][1].pop("require_in"),
         "no recognized completion condition"),
        ("missing spawned hostile group",
         lambda c: c["NY"][3]["objectives"][3].update(group="missing_group"), "no matching hostile group"),
        ("broken objective in a replaced station",
         lambda c: c["NY"][5]["objectives"][2].update(target="Rival_Missing/Interact"), "unresolved target"),
        ("unknown set piece", lambda c: c["NY"][3]["set"][0].update(type="castle"), "invalid set node"),
        ("wrong handoff", lambda c: c["LA"][4].update(next_scene=M01_SCENE), "invalid Brooklyn handoff"),
        ("broken standalone scene", lambda c: c["LA"][2].update(scene=NY_SCENE), "invalid standalone scene link"),
    ]:
        broken = copy.deepcopy(chapters)
        mutate(broken)
        if not any(reason in issue for issue in validate(project, broken)):
            print(f"[LEVEL] FAIL negative control accepted: {label}")
            return 1
        print(f"[LEVEL] PASS negative control rejected: {label}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
