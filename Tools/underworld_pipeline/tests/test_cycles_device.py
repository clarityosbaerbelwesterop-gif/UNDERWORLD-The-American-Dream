"""Check the Blender selection contract on the CPU-only gate host."""
import os
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace as NS
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline.cycles_device import configure


class CyclesDeviceTest(unittest.TestCase):
    def setUp(self):
        self.scene = NS(cycles=NS(device="CPU"))
        self.devices = [NS(name=t + " test", type=t, use=True) for t in ("CPU", "CUDA", "OPTIX")]
        self.prefs = NS(devices=[], refresh_devices=self.refresh)
        self.bpy = NS(context=NS(preferences=NS(addons={"cycles": NS(preferences=self.prefs)})))

    def refresh(self):
        self.prefs.devices = self.devices

    def select(self, backend):
        env = {} if backend is None else {"UWP_CYCLES_DEVICE": backend}
        with patch.dict(os.environ, env, clear=True), patch.dict(sys.modules, bpy=self.bpy):
            return configure(self.scene)

    def test_default_cpu(self):
        self.scene.cycles.device = "GPU"
        self.assertEqual(self.select(None), "CYCLES/CPU")
        self.assertEqual(self.scene.cycles.device, "CPU")
        self.assertFalse(self.prefs.devices)

    def test_gpu_only(self):
        for backend in ("CUDA", "OPTIX"):
            with self.subTest(backend=backend):
                self.assertEqual(self.select(backend.lower()), f"CYCLES/{backend} / {backend} test")
                self.assertEqual(self.prefs.compute_device_type, backend)
                self.assertEqual(self.scene.cycles.device, "GPU")
                self.assertEqual([d.type for d in self.devices if d.use], [backend])

    def test_no_silent_fallback(self):
        self.devices = self.devices[:1]
        with self.assertRaisesRegex(RuntimeError, "No OPTIX"):
            self.select("OPTIX")
        with self.assertRaises(ValueError):
            self.select("automatic")


if __name__ == "__main__":
    unittest.main()
