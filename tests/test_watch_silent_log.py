"""Silent runner logs produce bounded, argument-free process reports."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import watch_silent_log as module

PS = """  101     1   29:41 S    /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild
  102   101   29:40 S    /usr/bin/fictional-unrelated
  103     1   01:00 Ss   /Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulatorService
"""
BOOTED = "== Devices ==\n-- iOS 26.5 --\n    iPhone 16 (00000000-0000-0000-0000-000000000000) (Booted)\n"


def fake_run(arguments, **_options):
    output = PS if arguments[0] == "ps" else BOOTED
    return subprocess.CompletedProcess(arguments, 0, output, "")


class SilentLogTests(unittest.TestCase):
    def test_process_report_keeps_only_watched_executable_names(self):
        rows = module.processes(fake_run)
        self.assertEqual(rows, ["pid=101 ppid=1 elapsed=29:41 state=S name=xcodebuild",
                                "pid=103 ppid=1 elapsed=01:00 state=Ss name=CoreSimulatorService"])
        self.assertEqual(module.booted(fake_run),
                         ["iPhone 16 (00000000-0000-0000-0000-000000000000) (Booted)"])

    def test_missing_tools_are_reported_without_raising(self):
        def missing(*_arguments, **_options):
            raise FileNotFoundError
        self.assertEqual(module.processes(missing), ["ps unavailable: FileNotFoundError"])
        self.assertEqual(module.booted(missing), ["simctl unavailable: FileNotFoundError"])

        def slow(arguments, **options):
            raise subprocess.TimeoutExpired(arguments, options["timeout"])
        self.assertEqual(module.processes(slow), ["ps unavailable: TimeoutExpired"])

    def test_reports_once_per_quiet_period_and_resets_when_the_log_grows(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-silent-") as directory:
            stop = Path(directory) / "stop"
            now = [0.0]
            sizes = iter([10] + [10] * 8 + [20] + [20] * 3)
            reports = []

            def sleep(seconds):
                now[0] += seconds
                if now[0] >= 13 * 100:
                    stop.touch()

            module.watch(Path(directory) / "log", stop, "fictional", quiet=300, interval=100,
                         clock=lambda: now[0], sleep=sleep, size=lambda _path: next(sizes, 20),
                         emit=lambda text, flush: reports.append(text), run=fake_run)
        # Silent from 0 s: reports at 300 s and 600 s; growth at 900 s resets the period to 1200 s.
        self.assertEqual([text.splitlines()[0] for text in reports],
                         ["TAKUPOKE_SILENT_LOG label=fictional silent=300s",
                          "TAKUPOKE_SILENT_LOG label=fictional silent=600s",
                          "TAKUPOKE_SILENT_LOG label=fictional silent=300s"])
        self.assertTrue(all(line.startswith("TAKUPOKE_SILENT_LOG ") for text in reports for line in text.splitlines()))

    def test_stop_request_is_answered_within_one_poll_step(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-silent-prompt-") as directory:
            stop = Path(directory) / "stop"
            slept = []

            def sleep(seconds):
                slept.append(seconds)
                stop.touch()

            module.watch(Path(directory) / "log", stop, "x", quiet=300, interval=15, sleep=sleep,
                         size=lambda _path: 1, emit=lambda *a, **k: None, run=fake_run)
        self.assertEqual(slept, [module.STOP_POLL])

    def test_existing_stop_file_returns_without_reporting(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-silent-stop-") as directory:
            stop = Path(directory) / "stop"
            stop.touch()
            reports = []
            module.watch(Path(directory) / "log", stop, "x", quiet=1, emit=lambda *a, **k: reports.append(a))
        self.assertEqual(reports, [])


if __name__ == "__main__":
    unittest.main()
