"""The per-minute runner load line carries numbers only and stops on SIGTERM (2026-12-15)."""
from pathlib import Path
import re
import sys
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import runner_load_log as module

VM_STAT = """Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                                5000.
Pages active:                             90000.
Pages occupied by compressor:             64000.
"""


class RunnerLoadLogTests(unittest.TestCase):
    def test_sample_reports_load_memory_swap_and_process_count(self):
        outputs = {"vm.loadavg": "{ 612.50 540.10 300.00 }\n", "vm_stat": VM_STAT,
                   "vm.swapusage": "total = 2048.00M  used = 1536.25M  free = 511.75M  (encrypted)\n",
                   "ps": "1\n2\n3\n"}
        with mock.patch.object(module, "read", lambda args: outputs[args[-1] if args[0] == "sysctl" else args[0]]):
            line = module.sample()
        self.assertRegex(line, r"^TAKUPOKE_RUNNER_LOAD t=\d\d:\d\d:\d\d load=612\.50,540\.10,300\.00 "
                               r"freeMB=78 compressedMB=1000 swapUsedMB=1536\.25 processes=3$")

    def test_missing_tools_still_print_one_line(self):
        with mock.patch.object(module, "read", lambda args: ""):
            self.assertRegex(module.sample(), r"load=\? freeMB=\? compressedMB=\? swapUsedMB=\? processes=0$")

    def test_runners_start_and_stop_it_with_the_simulator_trace(self):
        helper = (ROOT / "tools/simulator-ci-trace.sh").read_text()
        start = helper.split("start_simulator_ci_trace() {", 1)[1].split("\n}", 1)[0]
        stop = helper.split("stop_simulator_ci_trace() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("python3 -B tools/runner_load_log.py 60 &", start)
        self.assertIn('kill -TERM "$runner_load_log_pid"', stop)
        self.assertFalse(re.search(r"comm=|-o .*command", (ROOT / "tools/runner_load_log.py").read_text()))


if __name__ == "__main__":
    unittest.main()
