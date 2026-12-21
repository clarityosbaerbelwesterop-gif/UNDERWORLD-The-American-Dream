"""L13: measured Jason car Root trajectories, patched into a scratch GLB.

This module deliberately does not write the L12-owned production GLB or the L11-owned
procedural action generator.  It is the executable hand-off/reference implementation:

  python3 Tools/underworld_pipeline/jason_anim/car_root_motion.py \
      --repo-root . --output /tmp/SK_Jason.car-root.glb --report /tmp/car-root.json

Only the Root translation sampler of the four named car actions is replaced.  All other
nodes, skins, action channels and keys survive semantically unchanged.  Coordinates and
socket transforms are measured from the committed GLBs; no Mixamo or external source is
used.  This is a technical trajectory correction, not an art-quality approval.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
from pathlib import Path
import struct
from typing import Any

CAR_CLIPS = tuple(f"A_Jason_Car_{kind}_{side}" for kind in ("Enter", "Exit") for side in ("L", "R"))


class RootMotionError(RuntimeError):
    pass


def _read_glb(path: Path) -> tuple[dict[str, Any], bytes]:
    raw = path.read_bytes()
    if len(raw) < 28 or raw[:4] != b"glTF" or struct.unpack_from("<I", raw, 4)[0] != 2:
        raise RootMotionError(f"not a glTF 2.0 GLB: {path}")
    json_len, json_kind = struct.unpack_from("<II", raw, 12)
    if json_kind != 0x4E4F534A:
        raise RootMotionError(f"first GLB chunk is not JSON: {path}")
    document = json.loads(raw[20:20 + json_len])
    bin_header = 20 + json_len
    bin_len, bin_kind = struct.unpack_from("<II", raw, bin_header)
    if bin_kind != 0x004E4942:
        raise RootMotionError(f"second GLB chunk is not BIN: {path}")
    return document, raw[bin_header + 8:bin_header + 8 + bin_len]


def _write_glb(path: Path, document: dict[str, Any], binary: bytes) -> None:
    json_chunk = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    json_chunk += b" " * ((-len(json_chunk)) % 4)
    binary += b"\0" * ((-len(binary)) % 4)
    total = 12 + 8 + len(json_chunk) + 8 + len(binary)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, total)
                     + struct.pack("<II", len(json_chunk), 0x4E4F534A) + json_chunk
                     + struct.pack("<II", len(binary), 0x004E4942) + binary)


def _accessor(document: dict[str, Any], binary: bytes, index: int) -> list[tuple[float, ...]]:
    accessor = document["accessors"][index]
    if accessor.get("sparse") or accessor["componentType"] != 5126:
        raise RootMotionError(f"accessor {index}: expected non-sparse float data")
    view = document["bufferViews"][accessor["bufferView"]]
    components = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[accessor["type"]]
    offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    stride = view.get("byteStride", components * 4)
    return [struct.unpack_from("<" + "f" * components, binary, offset + i * stride)
            for i in range(accessor["count"])]


def _node(document: dict[str, Any], name: str) -> tuple[int, dict[str, Any]]:
    found = [(i, n) for i, n in enumerate(document.get("nodes", [])) if n.get("name") == name]
    if len(found) != 1:
        raise RootMotionError(f"expected exactly one node {name!r}, got {len(found)}")
    return found[0]


def _vec(node: dict[str, Any], key: str = "translation") -> tuple[float, float, float]:
    value = node.get(key, [0.0, 0.0, 0.0])
    if "matrix" in node:
        raise RootMotionError(f"matrix node is unsupported in the measured socket chain: {node.get('name')}")
    return tuple(float(x) for x in value)


def _sub(a: tuple[float, float, float], b: tuple[float, float, float]) -> tuple[float, float, float]:
    return tuple(a[i] - b[i] for i in range(3))


def _dot(a: tuple[float, float, float], b: tuple[float, float, float]) -> float:
    return sum(a[i] * b[i] for i in range(3))


def _append_vec3_accessor(document: dict[str, Any], binary: bytearray, values: list[tuple[float, float, float]]) -> int:
    while len(binary) % 4:
        binary.append(0)
    offset = len(binary)
    for value in values:
        binary.extend(struct.pack("<fff", *value))
    view_index = len(document["bufferViews"])
    document["bufferViews"].append({"buffer": 0, "byteOffset": offset, "byteLength": len(values) * 12})
    accessor_index = len(document["accessors"])
    document["accessors"].append({
        "bufferView": view_index,
        "componentType": 5126,
        "count": len(values),
        "type": "VEC3",
        "min": [min(v[i] for v in values) for i in range(3)],
        "max": [max(v[i] for v in values) for i in range(3)],
    })
    document["buffers"][0]["byteLength"] = len(binary)
    return accessor_index


def patch_car_root_motion(repo_root: Path, output: Path, report_path: Path | None = None,
                          config_path: Path | None = None) -> dict[str, Any]:
    config_path = config_path or repo_root / "Config/Animations/JasonCarRootMotion.json"
    contract = json.loads(config_path.read_text(encoding="utf-8"))
    if (contract["fps"], contract["frames"], contract["key_count"], contract["duration_s"]) != (30, 45, 46, 1.5):
        raise RootMotionError("the L13 car contract is fixed at 30 fps / frames 0..45 / 1.5 s")
    character_path = repo_root / contract["character_glb"]
    vehicle_path = repo_root / contract["vehicle_glb"]
    document, source_binary = _read_glb(character_path)
    source_hash = hashlib.sha256(character_path.read_bytes()).hexdigest()
    binary = bytearray(source_binary)
    vehicle, _vehicle_binary = _read_glb(vehicle_path)
    root_index, root_node = _node(document, contract["root_bone"])
    if any(abs(x) > 1e-8 for x in _vec(root_node)):
        raise RootMotionError("Root node rest translation must be zero")
    seat = _vec(_node(vehicle, contract["seat_socket"])[1])
    animations = {a.get("name"): a for a in document.get("animations", [])}
    report: dict[str, Any] = {
        "status": "PASS",
        "technical_correction_not_art_approval": True,
        "source_glb": contract["character_glb"],
        "source_sha256": source_hash,
        "output_sha256": None,
        "coordinate_space": contract["coordinate_space"],
        "fps": 30,
        "frames": [0, 45],
        "duration_s": 1.5,
        "endpoint_tolerance_m": contract["endpoint_tolerance_m"],
        "seat_socket_godot_vehicle": seat,
        "clips": {},
    }
    for side, side_contract in contract["sides"].items():
        enter_node = _node(vehicle, side_contract["enter_socket"])[1]
        door_node = _node(vehicle, side_contract["door_node"])[1]
        enter = _vec(enter_node)
        door = _vec(door_node)
        delta = _sub(door, enter)
        forward_len = math.hypot(delta[0], delta[2])
        if forward_len < 0.01:
            raise RootMotionError(f"{side}: enter socket and door hinge are coincident")
        forward = (delta[0] / forward_len, 0.0, delta[2] / forward_len)
        right = (forward[2], 0.0, -forward[0])
        seat_delta = _sub(seat, enter)
        end = (_dot(seat_delta, right), seat_delta[1], _dot(seat_delta, forward))
        values: dict[str, list[tuple[float, float, float]]] = {}
        for kind in ("Enter", "Exit"):
            name = side_contract[f"{kind.lower()}_clip"]
            if name not in animations:
                raise RootMotionError(f"missing action {name}")
            animation = animations[name]
            channels = [c for c in animation["channels"]
                        if c["target"].get("node") == root_index and c["target"].get("path") == "translation"]
            if len(channels) != 1:
                raise RootMotionError(f"{name}: expected one Root translation channel, got {len(channels)}")
            sampler = animation["samplers"][channels[0]["sampler"]]
            times = [v[0] for v in _accessor(document, bytes(binary), sampler["input"])]
            expected_times = [frame / 30.0 for frame in range(46)]
            if len(times) == 2:
                # Existing defective action: replace its constant two-key translation by the contract keys.
                if abs(times[0]) > 1e-6 or abs(times[-1] - 1.5) > 1e-6:
                    raise RootMotionError(f"{name}: unexpected existing Root time range {times}")
                while len(binary) % 4:
                    binary.append(0)
                time_offset = len(binary)
                for t in expected_times:
                    binary.extend(struct.pack("<f", t))
                view_index = len(document["bufferViews"])
                document["bufferViews"].append({"buffer": 0, "byteOffset": time_offset, "byteLength": 46 * 4})
                time_accessor = len(document["accessors"])
                document["accessors"].append({"bufferView": view_index, "componentType": 5126, "count": 46,
                                                "type": "SCALAR", "min": [0.0], "max": [1.5]})
                sampler["input"] = time_accessor
                times = expected_times
            if len(times) != 46 or any(abs(a - b) > 1e-6 for a, b in zip(times, expected_times)):
                raise RootMotionError(f"{name}: Root must have keys at every frame 0..45")
            sign_values = []
            for frame in range(46):
                t = frame / 45.0
                smooth = t * t * (3.0 - 2.0 * t)
                if kind == "Exit":
                    smooth = 1.0 - smooth
                sign_values.append(tuple(end[axis] * smooth for axis in range(3)))
            values[kind] = sign_values
            old_values = _accessor(document, bytes(binary), sampler["output"])
            sampler["output"] = _append_vec3_accessor(document, binary, sign_values)
            sampler["interpolation"] = "LINEAR"
            report["clips"][name] = {
                "root_channel": f"{contract['root_bone']}.translation",
                "key_count": 46,
                "old_start_character_local": old_values[0],
                "old_end_character_local": old_values[-1],
                "start_character_local": sign_values[0],
                "end_character_local": sign_values[-1],
                "start_godot_vehicle": enter if kind == "Enter" else tuple(enter[i] + seat_delta[i] for i in range(3)),
                "end_godot_vehicle": tuple(enter[i] + seat_delta[i] for i in range(3)) if kind == "Enter" else enter,
                "enter_socket_godot_vehicle": enter,
                "door_hinge_godot_vehicle": door,
                "basis_right_godot_vehicle": right,
                "basis_forward_godot_vehicle": forward,
            }
        for a, b in zip(values["Enter"], reversed(values["Exit"])):
            if math.dist(a, b) > 1e-7:
                raise RootMotionError(f"{side}: exit is not the exact reverse of enter")
        if math.dist(values["Enter"][0], (0.0, 0.0, 0.0)) > contract["endpoint_tolerance_m"]:
            raise RootMotionError(f"{side}: enter does not start at its socket")
        if math.dist(values["Enter"][-1], end) > contract["endpoint_tolerance_m"]:
            raise RootMotionError(f"{side}: enter does not end at the driver seat")
    _write_glb(output, document, bytes(binary))
    report["output_sha256"] = hashlib.sha256(output.read_bytes()).hexdigest()
    if report_path:
        report_path.parent.mkdir(parents=True, exist_ok=True)
        report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="scratch output; never the production input")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    source = (args.repo_root / "Assets/Characters/SK_Jason/SK_Jason.glb").resolve()
    if args.output.resolve() == source:
        parser.error("--output must be a scratch copy, not the L12-owned production GLB")
    report = patch_car_root_motion(args.repo_root.resolve(), args.output, args.report)
    for name, data in report["clips"].items():
        print(f"[ROOTMOTION][PASS] {name}: Root start={data['start_character_local']} end={data['end_character_local']}")
    print(f"[ROOTMOTION][PASS] wrote scratch GLB {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
