"""The UI runners pick an installed runtime that actually supports the test device."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
DUO = {"identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo", "name": "iPhone Duo", "productFamily": "iPhone"}
IPHONE17 = {"identifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-17", "name": "iPhone 17", "productFamily": "iPhone"}


def destination_script():
    source = (ROOT / "tools/test-app-ui.sh").read_text(encoding="utf-8")
    start = source.index("<<'PY'\n", source.index('> "$scratch_dir/destinations"')) + len("<<'PY'\n")
    return source[start:source.index("\nPY\n", start)]


def runtime(identifier, build, devices):
    return {"identifier": identifier, "version": "27.2", "buildversion": build, "isAvailable": True,
            "supportedDeviceTypes": devices}


class RuntimeSelectionTests(unittest.TestCase):
    def run_selection(self, runtimes, device="iPhone 17"):
        with tempfile.TemporaryDirectory(prefix="takupoke-runtime-select-") as directory:
            listing = Path(directory) / "simulators.json"
            listing.write_text(json.dumps({"runtimes": runtimes, "devicetypes": [DUO, IPHONE17]}), encoding="utf-8")
            return subprocess.run([sys.executable, "-c", destination_script(), str(listing), "27", device],
                                  env={"TKPK_IOS27_RUNTIME": "27.2"}, text=True, capture_output=True)

    def test_device_specific_build_of_the_same_version_is_skipped(self):
        # 2026-12-08: iOS 27.2 on the xcode-27 image could not create iPhone 16 or 17 (SimError 403).
        result = self.run_selection([runtime("com.apple.CoreSimulator.SimRuntime.iOS-27-2", "duo", [DUO]),
                                     runtime("com.apple.CoreSimulator.SimRuntime.iOS-27-2-general", "general",
                                             [IPHONE17, DUO])])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.split(), [IPHONE17["identifier"], "com.apple.CoreSimulator.SimRuntime.iOS-27-2-general",
                                                 "27.2", "general"])
        self.assertEqual(result.stderr.count("TAKUPOKE_RUNTIME_CANDIDATE "), 2)
        self.assertIn('"supportsDevice": false', result.stderr)

    def test_no_supporting_runtime_stops_with_the_listed_devices(self):
        result = self.run_selection([runtime("com.apple.CoreSimulator.SimRuntime.iOS-27-2", "duo", [DUO])])
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("No installed iOS 27.2 runtime supports iPhone 17", result.stderr)
        self.assertIn('"iPhones": ["iPhone Duo"]', result.stderr)

    def test_listing_without_supported_devices_keeps_the_previous_choice(self):
        bare = runtime("com.apple.CoreSimulator.SimRuntime.iOS-27-2", "bare", [])
        del bare["supportedDeviceTypes"]
        result = self.run_selection([bare])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("com.apple.CoreSimulator.SimRuntime.iOS-27-2", result.stdout)


if __name__ == "__main__":
    unittest.main()
