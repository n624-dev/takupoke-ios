import copy
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, call, patch
import xml.etree.ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import ui_test_manifest as manifest
import week_landing_profiler as profiler


class WeekLandingProfileTests(unittest.TestCase):
    def test_focus_runs_only_the_original_case_in_its_first_phase(self):
        tests = manifest.PROBE_GROUPS["week-landing-profile"]
        self.assertEqual(tests, (manifest.WEEK_MOTION_TEST,))
        phases = manifest.runner_phases(tests)
        self.assertEqual(len(phases), 1)
        self.assertEqual(manifest.phase_tests(tests, phases[0]), tests)

    def test_matches_owned_trace_clock_and_counts_only_main_thread_stacks_in_each_phase(self):
        toc = ET.fromstring("""
        <trace-toc><run number="1"><info>
          <target><process pid="123"/></target>
          <summary><start-date>1970-01-01T00:01:40.000+00:00</start-date><duration>10</duration></summary>
        </info></run></trace-toc>
        """)
        start, duration = profiler.trace_bounds(toc, 123)
        with self.assertRaisesRegex(profiler.ProfileError, "trace-target-pid-mismatch"):
            profiler.trace_bounds(toc, 456)
        records, events = recorded_motion()
        windows = profiler.landing_windows(records, events, 123, start, duration)
        self.assertAlmostEqual(windows[0][-1] - windows[0][0], .133)
        samples = ET.fromstring("""
        <trace-query-result><node><schema name="time-profile"/>
          <row><sample-time>3001000000</sample-time>
            <thread id="1" fmt="Main Thread (0x10) (Takupoke, pid: 123)"><tid>16</tid></thread>
            <process id="2"><pid>123</pid></process>
            <thread-state id="3">Running</thread-state>
            <tagged-backtrace id="4"><backtrace>
              <frame name="Layout"><binary name="SwiftUICore" path="/fictional/redacted"/></frame>
              <frame name="WeekPageMotion.fictionalCaller"><binary name="Takupoke"/></frame>
            </backtrace></tagged-backtrace>
          </row>
          <row><sample-time>3040000000</sample-time>
            <thread id="5" fmt="Main Thread 0x10 (Takupoke, pid: 123)"><tid>16</tid></thread><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3080000000</sample-time><thread ref="5"/><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3081000000</sample-time><thread ref="5"/><process ref="2"/>
            <thread-state>Waiting</thread-state><tagged-backtrace ref="4"/></row>
          <row><sample-time>3050000000</sample-time><thread fmt="A background thread"/><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3090000000</sample-time><thread ref="1"/><process><pid>456</pid></process>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3091000000</sample-time>
            <thread fmt="Main Thread 0x11 (Takupoke, pid: 1234)"/><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3092000000</sample-time>
            <thread fmt="Main Thread 0x11 (Takupoke, pid: 123)"><tid>999</tid></thread><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
          <row><sample-time>3150000000</sample-time><thread ref="1"/><process ref="2"/>
            <thread-state ref="3"/><tagged-backtrace ref="4"/></row>
        </node></trace-query-result>
        """)
        thread_id, direction = profiler.sample_window(samples, 123, windows[0])
        self.assertEqual(thread_id, 16)
        self.assertEqual(direction["arrivalToFirstFrameMs"], 133)
        self.assertEqual([phase["sampleStates"] for phase in direction["phases"]],
                         [{"Running": 1}, {}, {"Running": 2, "Waiting": 1}])
        self.assertEqual(direction["phases"][2]["stackGroups"], {"SwiftUI": 2, "WeekPageMotion": 2})
        self.assertEqual(direction["phases"][2]["leafGroups"], {"SwiftUI": 2})
        self.assertNotIn("/fictional", repr(direction))
        self.assertNotIn("fictionalCaller", repr(direction))

    def test_exports_bounded_xcode_time_ranges_for_each_direction_and_requires_one_thread(self):
        trace = Path("fictional.trace")
        windows = [(3, 3.02, 3.03, 3.133), (7, 7.02, 7.03, 7.1)]
        with (patch.object(profiler, "xctrace_export", side_effect=["outward XML", "return XML"]) as export,
              patch.object(profiler, "sample_window", side_effect=[(16, {}), (16, {})]) as sample):
            self.assertEqual(profiler.landing_samples(trace, 123, windows, 10),
                             [{"directionIndex": 0}, {"directionIndex": 1}])
            self.assertEqual(export.call_args_list, [
                call(trace, ["--xpath", profiler.PROFILE_TABLE, "--time-start", "3000000000ns",
                             "--time-end", "3133000000ns"], 64 * 1024 * 1024),
                call(trace, ["--xpath", profiler.PROFILE_TABLE, "--time-start", "7000000000ns",
                             "--time-end", "7100000000ns"], 64 * 1024 * 1024),
            ])
            self.assertEqual(sample.call_args_list, [call("outward XML", 123, windows[0]),
                                                      call("return XML", 123, windows[1])])
        with (patch.object(profiler, "xctrace_export") as export,
              patch.object(profiler, "sample_window", side_effect=[(16, {}), (17, {})])):
            with self.assertRaisesRegex(profiler.ProfileError, "owned-main-thread-unavailable"):
                profiler.landing_samples(trace, 123, windows, 10)
            export.reset_mock()
            with self.assertRaisesRegex(profiler.ProfileError, "invalid-time-profile-export-window"):
                profiler.landing_samples(trace, 123, [windows[1]], 7)
            export.assert_not_called()

    def test_owned_fixture_readiness_shares_eight_minutes_across_container_and_ready_observation(self):
        path = Path("/fictional/owned")
        test = Mock()
        with (patch.object(profiler.time, "monotonic", side_effect=[100, 490]),
              patch.object(profiler, "watch_until", side_effect=[path, 123]) as watch,
              patch.object(profiler, "owned_container", return_value=path / "Takupoke.app"),
              patch.object(profiler, "owns_process", return_value=True)):
            self.assertEqual(profiler.owned_target(test, "fictional-simulator"),
                             (123, path / "Takupoke.app/Takupoke", path))
            self.assertEqual([invocation.args[1] for invocation in watch.call_args_list], [480, 90])

    def test_rejects_missing_geometry_inconsistent_clock_and_truncated_trace(self):
        records, events = recorded_motion()
        candidates = copy.deepcopy(records)
        candidates[0]["missingGeometryFrames"] = [.1]
        with self.assertRaisesRegex(profiler.ProfileError, "motion-geometry-samples-unavailable"):
            profiler.landing_windows(candidates, events, 123, 100, 10)
        with self.assertRaisesRegex(profiler.ProfileError, "motion-clock-mismatch"):
            profiler.landing_windows(records, events.replace("uptime=53.0", "uptime=53.3"), 123, 100, 10)
        with self.assertRaisesRegex(profiler.ProfileError, "first-landing-window-not-covered"):
            profiler.landing_windows(records, events, 123, 100, 3.12)

    def test_recording_marker_requires_a_fresh_start_and_still_owned_pid(self):
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            (directory / "tmp").mkdir()
            (directory / "week-landing.trace").mkdir()
            marker = directory / "tmp" / "takupoke-week-profile-recording"
            test = Mock()
            test.poll.return_value = None
            process = Mock()
            process.poll.side_effect = [None, None, None]
            process.returncode = 0
            started = Mock()
            started.name = "fictional-darwin-notification"
            started.received.side_effect = [True, False, True]
            with (patch.object(profiler, "owned_target", return_value=(123, directory / "Takupoke", directory)),
                  patch.object(profiler, "owns_process", return_value=True),
                  patch.object(profiler, "RecordingStarted", return_value=started),
                  patch.object(profiler.subprocess, "Popen", return_value=process) as launch,
                  patch.object(profiler.time, "sleep")):
                test.wait.side_effect = lambda timeout: self.assertEqual(marker.read_text(), "123")
                profiler.record(test, "fictional-simulator", directory)
                self.assertIn("--attach", launch.call_args.args[0])
                self.assertIn("123", launch.call_args.args[0])
                self.assertIn("--notify-tracing-started", launch.call_args.args[0])
                self.assertEqual(started.received.call_count, 3)
                started.close.assert_called_once()
            marker.unlink()
            started.received.side_effect = [False, True]
            process.poll.side_effect = None
            process.poll.return_value = None
            with (patch.object(profiler, "owned_target", return_value=(123, directory / "Takupoke", directory)),
                  patch.object(profiler, "owns_process", return_value=False),
                  patch.object(profiler, "RecordingStarted", return_value=started),
                  patch.object(profiler.subprocess, "Popen", return_value=process)):
                with self.assertRaisesRegex(profiler.ProfileError, "recording-app-process-mismatch"):
                    profiler.record(test, "fictional-simulator", directory)
                self.assertFalse(marker.exists())
            started.received.side_effect = [False]
            process.poll.return_value = 7
            with (patch.object(profiler, "owned_target", return_value=(123, directory / "Takupoke", directory)),
                  patch.object(profiler, "RecordingStarted", return_value=started),
                  patch.object(profiler.subprocess, "Popen", return_value=process)):
                with self.assertRaisesRegex(profiler.ProfileError, "exited-before-recording"):
                    profiler.record(test, "fictional-simulator", directory)
                self.assertFalse(marker.exists())

    def test_profiler_start_failures_report_only_fixed_categories(self):
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            test = Mock()
            process = Mock()
            process.poll.return_value = None
            started = Mock()
            started.name = "fictional-darwin-notification"
            for text, exit_code, stage in [
                (b'Permission denied for fictional path', 1, 'authorization-denied'),
                (b'Starting recording with the Time Profiler template', 1, 'exited-before-recording'),
                (b'Starting recording with the Time Profiler template', None, 'launch-acknowledged-without-start-notification'),
                (b'Another fictional message', None, 'recording-start-not-observed'),
            ]:
                process.poll.return_value = exit_code
                def launch(*args, **kwargs):
                    output = kwargs['stdout']
                    output.write(text)
                    output.flush()
                    return process
                with (patch.object(profiler, "owned_target", return_value=(123, directory / "Takupoke", directory)),
                      patch.object(profiler, "RecordingStarted", return_value=started),
                      patch.object(profiler.subprocess, "Popen", side_effect=launch),
                      patch.object(profiler, "watch_until", side_effect=profiler.ProfileError('time-profiler-recording-start-not-observed'))):
                    with self.assertRaisesRegex(profiler.ProfileError, 'time-profiler-' + stage):
                        profiler.record(test, "fictional-simulator", directory)


def recorded_motion():
    report = [{
        "arrived": .25, "finished": .5, "missingGeometryFrames": [],
        "samples": [{"t": .22}, {"t": .383}, {"t": .51}],
        "checkpoints": [{"name": "configuration-begin", "t": .255}, {"name": "configuration-end", "t": .26}],
    }]
    events = "\n".join([
        "CI_SIMULATOR_EVENT pid=123 seq=1 time=102.5 uptime=52.5 stage=week-motion-contact",
        "CI_SIMULATOR_EVENT pid=123 seq=2 time=102.75 uptime=52.75 stage=week-motion-release",
        "CI_SIMULATOR_EVENT pid=123 seq=3 time=103.0 uptime=53.0 stage=week-motion-horizontal-arrival",
        "CI_SIMULATOR_EVENT pid=123 seq=4 time=103.005 uptime=53.005 stage=week-motion-configuration-begin",
        "CI_SIMULATOR_EVENT pid=123 seq=5 time=103.01 uptime=53.01 stage=week-motion-configuration-end",
    ])
    return report, events
