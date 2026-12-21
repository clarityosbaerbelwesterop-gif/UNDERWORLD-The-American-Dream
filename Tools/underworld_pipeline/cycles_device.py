"""Select an explicit Cycles backend without changing Blender's saved preferences."""
import os


def configure(scene):
    backend = os.environ.get("UWP_CYCLES_DEVICE", "CPU").strip().upper()
    if backend == "CPU":
        scene.cycles.device = "CPU"
        return "CYCLES/CPU"
    if backend not in ("CUDA", "OPTIX"):
        raise ValueError("UWP_CYCLES_DEVICE must be CPU, OPTIX or CUDA")
    import bpy
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = backend
    prefs.refresh_devices()
    selected = [device for device in prefs.devices if device.type == backend]
    if not selected:
        raise RuntimeError(f"No {backend} device available for this render")
    for device in prefs.devices:
        device.use = device.type == backend
    scene.cycles.device = "GPU"
    label = f"CYCLES/{backend} / " + ", ".join(device.name for device in selected)
    print(f"[UWP] {label}", flush=True)
    return label
