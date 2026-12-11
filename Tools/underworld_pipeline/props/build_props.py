"""`Tools/uwp build-props [--only ID]` - builds prop .blend sources from props/recipes.py.

Output: Blender/Source/<category>/<ID>/<ID>.blend, ready for `Tools/uwp export --profile gate`.
CC0 texture sets come from the local cache (`fetch_sources.py --groups props`); a missing set is
an error, never a silent grey material.
"""
import os

from . import kit
from .recipes import RECIPES
from .buildings import BUILDINGS
from .vegetation import VEGETATION


# T-PROP-02: release-gate props that receive the pistol-style high-to-low bake.
# The 1024² atlas is sized for hand-held / street prop scale; oversized scenery and alpha cards
# stay on their authored tiling materials instead of being crushed into a low-density atlas.
_STREET = dict(out_size=1024, bevel_w=0.003, bevel_segs=2, wear=0.8)
_SMALL = dict(out_size=1024, bevel_w=0.0008, bevel_segs=3, wear=0.6)
_GEAR = dict(out_size=1024, bevel_w=0.0015, bevel_segs=2, wear=0.5)
HERO_PROPS = {
    "SM_LA_TrafficLight": _STREET,
    "SM_LA_Hydrant": dict(_STREET, bevel_w=0.002),
    "SM_LA_TrashCan": dict(_STREET, bevel_w=0.002),
    "SM_LA_BusStop": _STREET,
    "SM_LA_Dumpster": _STREET,
    "SM_LA_PhoneBooth": dict(_STREET, bevel_w=0.002),
    "SM_LA_NewspaperBox": dict(_STREET, bevel_w=0.0015),
    "SM_LA_ParkingMeter": dict(_STREET, bevel_w=0.0015),
    "SM_LA_StreetSign": dict(_STREET, bevel_w=0.002),
    "SM_Prop_CashBundle": dict(_SMALL, keep_labels=False),
    "SM_Prop_Phone": _SMALL,
    "SM_Prop_GoldBar": dict(_SMALL, wear=1.0),
    "SM_Prop_DrugBrick": _SMALL,
    "SM_Prop_Duffel": _GEAR,
    "SM_Prop_Barrel": dict(_STREET, bevel_w=0.002),
    "SM_Prop_Pallet": dict(_STREET, bevel_w=0.002),
    "SM_Prop_Toolbox": dict(_GEAR, wear=0.8),
    "SM_Prop_Workbench": _STREET,
    "SM_Prop_Vest_Light": _GEAR,
    "SM_Prop_Vest_Heavy": _GEAR,
    "SM_Prop_Helmet_Tactical": _GEAR,
}


def build_all(repo_root, only=None, cache_dir=None, registry=None):
    cache_dir = cache_dir or os.environ.get("UWP_CACHE") or os.path.join(repo_root, ".cache", "uwp_sources")
    reg = RECIPES if registry is None else registry
    names = list(reg) if not only else [n.strip() for n in only.split(",")]
    unknown = [n for n in names if n not in reg]
    if unknown:
        raise SystemExit(f"[PROPS] unknown id(s): {unknown}; known: {sorted(reg)}")
    hero_on = os.environ.get("UWP_HERO_BAKE", "1") != "0"
    out = []
    for n in names:
        fn, cat = reg[n]
        P = kit.Prop(n, cat, cache_dir)
        fn(P)
        before_save = None
        if hero_on and n in HERO_PROPS:
            def bake_hero(P_, objects, cfg=HERO_PROPS[n]):
                # HP bevel + edge wear + AO -> one D/N/ORM atlas; labels and lamps stay separate.
                from ..bake.hero_bake import hero_bake
                hero_bake(P_.name, objects, **cfg)
            before_save = bake_hero
        # Some environment pieces intentionally reach below grade (e.g. stairwells).
        out.append(P.finish(repo_root, ground=not getattr(P, "keep_origin", False), before_save=before_save))
    return out


def build_vegetation(repo_root, only=None, cache_dir=None):
    """`Tools/uwp build-vegetation [--only ID]` - vegetation set (props/vegetation.py, T-VEG-01)."""
    return build_all(repo_root, only=only, cache_dir=cache_dir, registry=VEGETATION)


def build_buildings(repo_root, only=None, cache_dir=None):
    """`Tools/uwp build-buildings [--only ID]` - building grammar (props/buildings.py, T-BLDG-01)."""
    return build_all(repo_root, only=only, cache_dir=cache_dir, registry=BUILDINGS)
