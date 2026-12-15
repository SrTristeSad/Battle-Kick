import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


build = load("alpha_build_info")
android = load("android_test")


class AlphaTools(unittest.TestCase):
    def test_metadata_round_trip_and_binary_integrity(self):
        for platform, filename in build.FILES.items():
            with tempfile.TemporaryDirectory() as directory:
                folder = Path(directory)
                binary = folder / filename
                binary.write_bytes(b"test executable placeholder")
                info = build.create_info(folder, platform, "a" * 40)
                self.assertEqual(build.verify_info(folder), info)
                self.assertEqual(info["version"], "0.1.1-alpha.1")
                binary.write_bytes(b"corrupted")
                with self.assertRaises(ValueError):
                    build.verify_info(folder)

    def test_metadata_rejects_mismatched_version_or_package(self):
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertEqual(build.version_info(project, presets), ("0.1.1-alpha.1", 2))
        with self.assertRaises(ValueError):
            build.version_info(project, presets.replace('version/name="0.1.1-alpha.1"', 'version/name="0.0.1"'))
        with self.assertRaises(ValueError):
            build.version_info(project, presets.replace(build.PACKAGE, "wrong.package"))

    def test_device_selection_excludes_unauthorized_or_offline_devices(self):
        devices = android.connected_devices("List of devices attached\nabc\tdevice\nxyz\tunauthorized\nfoo\toffline\n")
        self.assertEqual(devices, ["abc"])
        self.assertEqual(android.choose_serial(devices), "abc")
        with self.assertRaises(ValueError):
            android.choose_serial(devices, "xyz")
        with self.assertRaises(ValueError):
            android.choose_serial(["abc", "def"])
        self.assertEqual(android.choose_serial(["abc", "def"], "def"), "def")

    def test_adb_install_and_log_arguments_preserve_device_and_data(self):
        command = android.adb_command("adb", "device1", "install", "-r", Path("Battle Kick.apk"))
        self.assertEqual(command, ["adb", "-s", "device1", "install", "-r", "Battle Kick.apk"])
        self.assertEqual(android.PACKAGE, build.PACKAGE)


if __name__ == "__main__":
    unittest.main()
