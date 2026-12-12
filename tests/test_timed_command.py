import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest
import importlib.util

TOOL = Path(__file__).resolve().parents[1] / "tools/timed_command.py"


@unittest.skipUnless(os.name == "posix", "macOS CI process groups")
class TimedCommandTests(unittest.TestCase):
    def test_deadline_fails_and_reclaims_term_ignoring_child_without_touching_other_groups(self):
        with tempfile.TemporaryDirectory() as directory:
            ready = Path(directory) / "ready"
            marker = Path(directory) / "deadline"
            child = ("import os,signal,time; from pathlib import Path; "
                     "signal.signal(signal.SIGTERM,signal.SIG_IGN); "
                     "Path(" + repr(str(ready)) + ").write_text(str(os.getpid())); time.sleep(30)")
            unrelated = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"],
                                         start_new_session=True)
            wrapper = subprocess.Popen([sys.executable, str(TOOL), "--timeout", "2", "--timeout-marker", str(marker),
                "--cleanup-grace", "0.2", "synthetic deadline", sys.executable, "-c", child],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            try:
                output, _ = wrapper.communicate(timeout=7)
                self.assertEqual(wrapper.returncode, 124, output)
                self.assertTrue(ready.exists(), output)
                self.assertTrue(marker.is_file(), output)
                self.assertIn("TIMING timeout: synthetic deadline, limit=2s", output)
                self.assertIn("TIMING finish", output)
                state = subprocess.run(["ps", "-o", "stat=", "-p", ready.read_text()],
                                       capture_output=True, text=True).stdout.strip()
                self.assertTrue(not state or state.startswith("Z"), "Timed-out child is still running")
                self.assertIsNone(unrelated.poll(), "Another process group was affected")
            finally:
                if ready.exists():
                    try: os.kill(int(ready.read_text()), signal.SIGKILL)
                    except ProcessLookupError: pass
                if wrapper.poll() is None: wrapper.kill()
                wrapper.communicate(timeout=5)
                unrelated.kill()
                unrelated.wait(timeout=5)

    def test_second_signal_during_cleanup_does_not_abandon_the_owned_child(self):
        for name in ["timed_command", "parallel_build"]:
            with self.subTest(wrapper=name), tempfile.TemporaryDirectory() as directory:
                root = Path(directory); ready, termed = root / "ready", root / "termed"
                child = root / "child.py"
                child.write_text("import os,signal,sys,time\nfrom pathlib import Path\nsignal.signal(signal.SIGTERM,lambda *_: Path(sys.argv[2]).touch())\nPath(sys.argv[1]).write_text(str(os.getpid()))\ntime.sleep(30)\n")
                call = "timed_command.run('owned-probe', command, cleanup_grace=2)" if name == "timed_command" else "parallel_build.run_commands([('owned-probe', command)], cleanup_grace=2)"
                code = "import sys; sys.path.insert(0,sys.argv[1]); import " + name + "; command=[sys.executable,*sys.argv[2:]]; sys.exit(" + call + ")"
                wrapper = subprocess.Popen([sys.executable, "-c", code, str(TOOL.parent), str(child), str(ready), str(termed)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                try:
                    deadline = time.monotonic() + 5
                    while not ready.exists() and time.monotonic() < deadline: time.sleep(.01)
                    self.assertTrue(ready.exists())
                    wrapper.send_signal(signal.SIGINT)
                    deadline = time.monotonic() + 5
                    while not termed.exists() and time.monotonic() < deadline: time.sleep(.01)
                    self.assertTrue(termed.exists(), "The first signal must reach the actual child before the second")
                    wrapper.send_signal(signal.SIGTERM)
                    self.assertEqual(wrapper.wait(timeout=8), 130)
                    output, _ = wrapper.communicate(timeout=2)
                    state = subprocess.run(["ps", "-o", "stat=", "-p", ready.read_text()], capture_output=True, text=True).stdout.strip()
                    self.assertTrue(not state or state.startswith("Z"), "Repeated cancellation left a live child")
                    if name == "timed_command": self.assertIn("TIMING finish", output)
                finally:
                    if ready.exists():
                        try: os.kill(int(ready.read_text()), signal.SIGKILL)
                        except ProcessLookupError: pass
                    if wrapper.poll() is None: wrapper.kill()
                    wrapper.communicate(timeout=5)

    def test_exited_leader_does_not_leave_term_ignoring_descendant_running(self):
        spec = importlib.util.spec_from_file_location("owned_timing", TOOL)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as directory:
            ready = Path(directory) / "child-ready"
            child = "import signal,time,os; from pathlib import Path; signal.signal(signal.SIGTERM,signal.SIG_IGN); p=Path(" + repr(str(ready)) + "); tmp=p.with_suffix('.pending'); tmp.write_text(str(os.getpid())); tmp.replace(p); time.sleep(30)"
            parent = "import subprocess,sys,time; from pathlib import Path; subprocess.Popen([sys.executable,'-c',sys.argv[1]]); p=Path(sys.argv[2]); deadline=time.monotonic()+5\nwhile not p.exists() and time.monotonic()<deadline: time.sleep(.01)\nraise SystemExit(7)"
            leader = subprocess.Popen([sys.executable, "-c", parent, child, str(ready)], start_new_session=True)
            child_pid = None
            try:
                self.assertEqual(leader.wait(timeout=7), 7)
                self.assertTrue(ready.exists())
                child_pid = int(ready.read_text())
                os.kill(child_pid, 0)
                module.terminate_owned_group(leader, grace=0.2)
                deadline = time.monotonic() + 3
                while time.monotonic() < deadline:
                    state = subprocess.run(["ps", "-o", "stat=", "-p", str(child_pid)], capture_output=True, text=True).stdout.strip()
                    if not state or state.startswith("Z"):
                        break  # A zombie has stopped; its parent is already reaped.
                    time.sleep(0.02)
                self.assertTrue(not state or state.startswith("Z"), "Owned descendant is still running")
                self.assertEqual(leader.returncode, 7)
            finally:
                # Even a failure before reading child-ready must reclaim the
                # complete process group created by this test.
                try: os.killpg(leader.pid, signal.SIGKILL)
                except ProcessLookupError: pass
                leader.wait()

    def test_child_output_and_exit_status_are_preserved(self):
        result = subprocess.run([sys.executable, str(TOOL), "synthetic stage", sys.executable,
                                 "-c", "print('synthetic output'); raise SystemExit(7)"],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 7)
        self.assertLess(result.stdout.index("TIMING start"), result.stdout.index("synthetic output"))
        self.assertLess(result.stdout.index("synthetic output"), result.stdout.index("TIMING finish"))
        self.assertIn("elapsed=", result.stdout)

    @unittest.skipUnless(os.name == "posix", "macOS process groups")
    def test_cancellation_reaches_child_and_allows_its_cleanup(self):
        with tempfile.TemporaryDirectory() as directory:
            ready, cleaned = Path(directory) / "ready", Path(directory) / "cleaned"
            marker = Path(directory) / "deadline"
            script = """
import signal, sys, time
from pathlib import Path
def stop(*_):
    Path(sys.argv[2]).touch()
    raise SystemExit(0)
signal.signal(signal.SIGTERM, stop)
Path(sys.argv[1]).touch()
time.sleep(30)
"""
            process = subprocess.Popen([sys.executable, str(TOOL), "--timeout", "30", "--timeout-marker", str(marker), "synthetic cancellation",
                sys.executable, "-c", script, str(ready), str(cleaned)], stdout=subprocess.DEVNULL)
            try:
                deadline = time.monotonic() + 5
                while not ready.exists() and time.monotonic() < deadline:
                    time.sleep(0.02)
                self.assertTrue(ready.exists())
                process.send_signal(signal.SIGTERM)
                self.assertEqual(process.wait(timeout=5), 143)
                self.assertTrue(cleaned.exists())
                self.assertFalse(marker.exists())
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=5)


class ZombieGroupTests(unittest.TestCase):
    """macOS answers EPERM for a group of zombies; cleanup must reap the leader, not crash."""

    def load(self):
        spec = importlib.util.spec_from_file_location("timed_command_under_test", TOOL)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module

    def test_permission_error_from_the_group_reaps_the_leader(self):
        from unittest.mock import MagicMock, patch
        module = self.load()
        for alive in (True, False):
            process = MagicMock(pid=4242)
            process.poll.return_value = None if alive else 0
            with self.subTest(alive=alive), patch.object(module.os, "killpg", side_effect=PermissionError):
                module.terminate_owned_group(process, grace=0.1)
            process.wait.assert_called_once_with()
            self.assertEqual(process.kill.called, alive)

    def test_permission_error_while_observing_the_group_ends_the_wait(self):
        from unittest.mock import MagicMock, patch
        module = self.load()
        process = MagicMock(pid=4242)
        calls = []
        def killpg(pid, sig):
            calls.append(sig)
            if sig == 0:
                raise PermissionError
        with patch.object(module.os, "killpg", side_effect=killpg):
            module.terminate_owned_group(process, grace=5)
        self.assertEqual(calls, [module.signal.SIGTERM, 0])
        process.wait.assert_called_once_with()
