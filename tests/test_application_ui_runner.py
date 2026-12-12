from collections import Counter
"""Run the actual UI shell orchestration with isolated Apple command doubles."""
import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import ui_test_manifest as manifest
from test_ui_warning_evidence import PNG as FICTIONAL_SCREENSHOT


@unittest.skipUnless(os.name == "posix", "macOS CI Bash runner")
class ShellRunnerTests(unittest.TestCase):
    def test_actual_shutdown_helper_only_accepts_verified_target_state_after_exit_149(self):
        source=(ROOT / "tools/test-app-ui.sh").read_text()
        helper="shutdown_simulator() {"+source.split("shutdown_simulator() {",1)[1].split("collect_launch_trace() {",1)[0]
        for status, confirmed, expected in ((0,1,0),(149,0,0),(149,1,149),(143,0,143),(7,0,7)):
            with self.subTest(status=status, confirmed=confirmed):
                script='''set -euo pipefail
simulator_id=00000000-0000-0000-0000-000000000001
runtime=com.apple.CoreSimulator.SimRuntime.iOS-26-5
xcrun() { [[ "$*" == "simctl shutdown $simulator_id" ]] || exit 91; return "$SHUTDOWN_STATUS"; }
python3() { [[ "$*" == "-B tools/notification_service_trace.py --confirm-shutdown $simulator_id $runtime" ]] || exit 92; echo CONFIRM; return "$CONFIRM_STATUS"; }
'''+helper+'\nshutdown_simulator\n'
                result=subprocess.run(["bash","-c",script],capture_output=True,text=True,
                    env=os.environ | {"SHUTDOWN_STATUS":str(status),"CONFIRM_STATUS":str(confirmed)},timeout=5)
                self.assertEqual(result.returncode,expected,result.stdout+result.stderr)
                self.assertEqual(result.stdout.count("CONFIRM"),int(status==149))

    def test_diagnosis_defaults_to_27_without_adding_26_matrix_rows(self):
        workflow = (ROOT / ".github/workflows/application-relaunch-native-probe.yml").read_text()
        selection = workflow.split("      ios:\n", 1)[1].split("      sdk27:\n", 1)[0]
        self.assertIn("default: '27'", selection)
        self.assertIn("options: ['27', '26', 'both']", selection)
        matrix = workflow.split("      matrix:\n", 1)[1].split("    runs-on:", 1)[0]
        arrays = re.findall(r"'(\[[\d,]+\])'", matrix)
        self.assertEqual([json.loads(value) for value in arrays], [[27, 26], [26], [27]])
        self.assertIn("inputs.ios == 'both'", matrix)
        self.assertIn("inputs.ios == '26'", matrix)
        self.assertNotIn("include:", matrix)
        recovery = "parallel-recovery"
        self.assertEqual(manifest.PROBE_GROUPS[recovery], ("testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis",))
        self.assertIn(f"inputs.case == 'release-b-failures' && '[\"countdown-calendar\",\"{recovery}\"]'", matrix)
        self.assertIn(f"exclude:\n          - ios: 26\n            probe_case: {recovery}", matrix)
        self.assertIn("- ios: 26\n            probe_case: voiceover-card", matrix)
        self.assertEqual(manifest.PROBE_GROUPS["voiceover-card"], (manifest.VOICEOVER_TEST,))
        headings = "localization-english-headings"
        self.assertEqual(manifest.PROBE_GROUPS[headings], (
            "testNativeLocalizedTabRoutesKeepSchoolData", "testNativeLocalizedDataSettingsRoutes"))
        self.assertIn(f"matrix.probe_case == '{headings}' && 'en' || inputs.language", workflow)
        self.assertEqual(manifest.PROBE_GROUPS["warning-countdown-input"], (manifest.COUNTDOWN_WARNING_TESTS[0],))
        self.assertIn(
            "runs-on: ${{ matrix.ios == 26 && inputs.sdk26 == '26.6' && 'macos-26' || 'xcode-27' }}",
            workflow)
        sdk27 = workflow.split("      sdk27:\n", 1)[1].split("      sdk26:\n", 1)[0]
        self.assertIn("default: '27.1'", sdk27)
        for version in ("27.0", "27.1", "27.2"):
            self.assertIn("          - '" + version + "'", sdk27)
        sdk26 = workflow.split("      sdk26:\n", 1)[1].split("\npermissions:", 1)[0]
        self.assertIn("default: '26.6'", sdk26)
        self.assertIn("options: ['26.6', '27.0', '27.1', '27.2']", sdk26)

        capture_step = workflow.split("- name: Require the focused capture environment\n", 1)[1]
        capture_script = textwrap.dedent(capture_step.split("        run: |\n", 1)[1].split("\n      - name:", 1)[0])
        for probe, ios, sdk, accepted in (("countdown-calendar", "26", "27.2", True),
                                         ("countdown-calendar", "27", "27.2", True),
                                         ("countdown-calendar", "26", "26.5", False),
                                         (headings, "26", "27.2", True),
                                         (headings, "27", "27.2", True),
                                         ("week-layout", "27", "27.2", True),
                                         ("week-layout", "26", "27.2", False),
                                         (recovery, "27", "27.2", True),
                                         (recovery, "26", "27.2", False),
                                         ("warning-picker", "26", "27.2", True),
                                         ("warning-picker", "27", "27.2", True),
                                         ("warning-countdown-input", "27", "27.2", True),
                                         ("timetable-clocks", "26", "27.2", True),
                                         ("voiceover-card", "27", "27.2", True),
                                         ("voiceover-card", "26", "27.2", False),
                                         ("all", "27", "27.2", False)):
            with self.subTest(capture_probe=probe, ios=ios, sdk=sdk):
                result = subprocess.run(["bash", "-euc", capture_script], capture_output=True, timeout=5,
                                        env=os.environ | {"TKPK_UI_PROBE_CASE": probe, "TKPK_TEST_IOS": ios,
                                                          "TKPK_EXPECTED_IOS_SDK": sdk})
                self.assertEqual(result.returncode == 0, accepted)

    def test_alternate_toolchain_preflight_requires_requested_sdk_and_same_runtime(self):
        workflow = (ROOT / ".github/workflows/application-relaunch-native-probe.yml").read_text()
        block = workflow.split("- name: Require comparison toolchain and unchanged runtime\n        run: |\n", 1)[1]
        script = textwrap.dedent(block.split("\n      - name:", 1)[0])
        self.assertIn("if: always() && matrix.ios == 26\n        run: python3 -B tools/prepare-ios26-runtime.py --cleanup-export\n", workflow)
        with tempfile.TemporaryDirectory(prefix="takupoke-sdk-preflight-") as directory:
            root = Path(directory)
            fake = "#!" + sys.executable + "\n" + '''
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
marker = Path(os.environ['IMPORT_MARKER'])
downloaded = marker.with_name('downloaded')
removed = marker.with_name('asset-removed')
local = marker.with_name('local-imported')
download_id = '11111111-1111-4111-8111-111111111111'
local_id = '22222222-2222-4222-8222-222222222222'
asset = '/System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime/' + 'a'*40 + '.asset/AssetData'
with open(os.environ['COMMAND_LOG'], 'a') as log:
    log.write(json.dumps(args) + '\\n')
if Path(sys.argv[0]).name == 'sudo':
    owned = Path(os.environ['RUNNER_TEMP'])/'takupoke-ios26-runtime-export-owned'
    assert args == ['-n','/usr/bin/xcodebuild','-importPlatform',str(owned/'fictional-runtime.exportedBundle')]
    os.environ['FAKE_DIRECTORY_COPY_ALLOWED']='1'
    os.execv(str(Path(sys.argv[0]).with_name('xcodebuild')), ['xcodebuild',*args[2:]])
if sys.argv[1:2] == ['--sdk']: print(os.environ['OBSERVED_SDK'])
elif args[:3] == ['simctl','runtime','list']:
    images = {}
    if downloaded.exists() and not removed.exists():
        images[download_id] = {'identifier':download_id,'runtimeIdentifier':'com.apple.CoreSimulator.SimRuntime.iOS-26-5',
            'platformIdentifier':'com.apple.platform.iphonesimulator','version':'26.6' if os.environ['IMPORT_MODE']=='auto-wrong-version' else '26.5',
            'build':'23F77','state':'Ready','deletable':True,'path':asset}
    if local.exists():
        images[local_id] = {'identifier':local_id,'runtimeIdentifier':'com.apple.CoreSimulator.SimRuntime.iOS-26-5',
            'platformIdentifier':'com.apple.platform.iphonesimulator','version':marker.read_text(),
            'build':'23F77','state':'Ready','deletable':True,'path':'/Library/Developer/CoreSimulator/Cryptex/Images/'+local_id}
    print(json.dumps(images))
elif args[:3] == ['simctl','list','devices']: print(json.dumps({'devices':{}}))
elif args[:3] == ['simctl','runtime','delete']:
    assert args == ['simctl','runtime','delete',download_id] and downloaded.exists() and not local.exists()
    removed.write_text('owned asset reclaimed')
elif sys.argv[1:2] == ['simctl']:
    runtime = marker.read_text() if marker.exists() else os.environ['OBSERVED_RUNTIME']
    if runtime == '27.0+27.1':
        print(json.dumps({'runtimes':[{'isAvailable':True,'version':v,'identifier':'com.apple.CoreSimulator.SimRuntime.iOS-'+v.replace('.','-')} for v in ['27.0','27.1']]}));sys.exit()
    print(json.dumps({'runtimes': [{'isAvailable': os.environ['IMPORT_MODE'] != 'registered-unavailable', 'version': runtime,
        'buildversion':'23F73' if os.environ['IMPORT_MODE']=='wrong-build' else '23F77',
        'identifier': 'com.apple.CoreSimulator.SimRuntime.iOS-' + runtime.replace('.', '-')}]}))
elif args[:1] == ['-downloadPlatform']:
    assert args[:7] == ['-downloadPlatform','iOS','-buildVersion','23F77','-architectureVariant','arm64','-exportPath']
    if os.environ['IMPORT_MODE'] == 'download-fails': sys.exit(9)
    downloaded.write_text('new owned runtime')
    exported = Path(args[args.index('-exportPath') + 1])
    if os.environ['IMPORT_MODE'] in ('auto-install', 'auto-wrong-version'):
        bundle = exported / 'fictional-runtime.exportedBundle'
        bundle.mkdir(); (bundle/'image').write_bytes(b'fictional image')
        version = '26.6' if os.environ['IMPORT_MODE'] == 'auto-wrong-version' else '26.5'
        Path(os.environ['IMPORT_MARKER']).write_text(version)
    elif os.environ['IMPORT_MODE'] != 'no-image':
        (exported / 'fictional-runtime.dmg').write_bytes(b'fictional image')
elif args[:1] == ['-importPlatform']:
    assert removed.exists() and not local.exists()
    exported = Path(args[1]); image = exported/'image' if exported.is_dir() else exported
    if exported.is_dir() and os.environ.get('FAKE_DIRECTORY_COPY_ALLOWED')!='1':
        sys.exit('Code=23 Requires elevated privileges: Copying a directory source requires sudo')
    assert image.read_bytes() == b'fictional image'
    if os.environ['IMPORT_MODE'] == 'import-fails': sys.exit(10)
    if os.environ['IMPORT_MODE'] == 'unavailable': sys.exit(0)
    version = '26.6' if os.environ['IMPORT_MODE'] == 'wrong-version' else '26.5'
    Path(os.environ['IMPORT_MARKER']).write_text(version)
    local.write_text('one imported local runtime')
else: print('Synthetic Xcode version')
'''
            for name in ("xcodebuild", "xcrun", "sudo"):
                path = root / name
                path.write_text(fake)
                path.chmod(0o755)
            cases = (
                (27, "26.6", "27.1", "27.0", "unused", True),
                (27, "26.6", "27.1", "27.0+27.1", "unused", True),
                (27, "26.6", "27.2", "27.0", "unused", False),
                (27, "26.6", "27.2", "27.0", "unused", True, "27.2"),
                (27, "26.6", "27.2", "27.0+27.1", "unused", True, "27.2"),
                (27, "26.6", "27.1", "27.0", "unused", False, "27.2"),
                (27, "26.6", "27.0", "27.0", "unused", True, "27.0"),
                (26, "27.1", "27.1", "26.5", "unused", True),
                (26, "27.2", "27.2", "26.5", "unused", True),
                (26, "27.2", "27.2", "26.5", "wrong-build", False),
                (26, "27.1", "27.0", "26.5", "unused", False),
                (26, "26.6", "26.6", "26.5", "unused", False),
                (27, "26.6", "27.0", "27.0", "unused", False),
                (27, "26.6", "27.1", "27.1", "unused", False),
                (27, "26.6", "27.1", "26.5", "unused", False),
                (26, "26.6", "26.5", "26.5", "unused", True),
                (26, "27.0", "27.0", "26.5", "unused", True),
                (26, "27.0", "26.6", "26.5", "unused", False),
                (26, "27.0", "27.0", "26.6", "unused", False),
                (26, "27.0", "27.0", "26.4", "registered-unavailable", False),
                (26, "27.0", "27.0", "27.0", "success", True),
                (26, "27.0", "27.0", "27.0", "auto-install", True),
                (26, "27.0", "27.0", "27.0", "auto-wrong-version", False),
                (26, "27.0", "27.0", "27.0", "download-fails", False),
                (26, "27.0", "27.0", "27.0", "import-fails", False),
                (26, "27.0", "27.0", "27.0", "no-image", False),
                (26, "27.0", "27.0", "27.0", "wrong-version", False),
                (26, "27.0", "27.0", "27.0", "unavailable", False),
            )
            command_log, marker = root / "commands.jsonl", root / "imported-version"
            for ios, sdk26, sdk, runtime, mode, success, *requested in cases:
                sdk27 = requested[0] if requested else "27.1"
                with self.subTest(ios=ios, sdk26=sdk26, requested=sdk27, sdk=sdk, runtime=runtime, mode=mode):
                    command_log.unlink(missing_ok=True)
                    marker.unlink(missing_ok=True)
                    for name in ('downloaded','asset-removed','local-imported'):
                        (root/name).unlink(missing_ok=True)
                    env = os.environ | {"PATH": directory + os.pathsep + os.environ["PATH"],
                        "TKPK_TEST_IOS": str(ios), "TKPK_UI_PROBE_SDK27": sdk27,
                        "TKPK_UI_PROBE_SDK26": sdk26,
                        "TKPK_EXPECTED_IOS_SDK": sdk26 if ios == 26 else sdk27,
                        "RUNNER_TEMP": directory, "IMPORT_MODE": mode, "RUNNER_OS": "macOS", "GITHUB_ACTIONS": "true",
                        "COMMAND_LOG": str(command_log), "IMPORT_MARKER": str(marker),
                        "OBSERVED_SDK": sdk, "OBSERVED_RUNTIME": runtime}
                    result = subprocess.run(["bash", "-c", script], env=env, cwd=ROOT,
                                            capture_output=True, text=True, timeout=5)
                    # Each row is a separate job: exercise its new always cleanup
                    # before reusing this test's synthetic RUNNER_TEMP.
                    cleaned = subprocess.run([sys.executable,"-B",str(ROOT/"tools/prepare-ios26-runtime.py"),"--cleanup-export"],
                        env=env,cwd=ROOT,capture_output=True,text=True,timeout=5)
                    self.assertEqual(cleaned.returncode,0,cleaned.stdout+cleaned.stderr)
                    self.assertFalse((root/"takupoke-ios26-runtime-export-owned").exists())
                    self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
                    commands = [json.loads(line) for line in command_log.read_text().splitlines()]
                    downloads = [args for args in commands if args[:1] == ["-downloadPlatform"]]
                    imports = [args for args in commands if args[:1] == ["-importPlatform"]]
                    elevated = [args for args in commands if args[:1] == ["-n"]]
                    self.assertEqual(elevated, [["-n", "/usr/bin/xcodebuild", "-importPlatform",
                        str(root/"takupoke-ios26-runtime-export-owned"/"fictional-runtime.exportedBundle")]]
                        if mode == "auto-install" else [])
                    removals = [args for args in commands if args[:3] == ['simctl','runtime','delete']]
                    if mode in ("unused", "registered-unavailable", "wrong-build"):
                        self.assertEqual(downloads, [])
                        self.assertEqual(imports, [])
                        self.assertEqual(removals, [])
                    else:
                        self.assertEqual(len(downloads), 1)
                        self.assertEqual(downloads[0][:7],
                                         ["-downloadPlatform", "iOS", "-buildVersion", "23F77", "-architectureVariant", "arm64", "-exportPath"])
                        no_import = mode in ("download-fails", "no-image", "auto-wrong-version")
                        self.assertEqual(len(imports), 0 if no_import else 1)
                        self.assertEqual(removals, [] if no_import else [['simctl','runtime','delete','11111111-1111-4111-8111-111111111111']])
                        if not no_import:
                            self.assertLess(commands.index(removals[0]), commands.index(imports[0]))
                    self.assertEqual(list(root.glob("takupoke-runtime-owned-*")), [])

    def run_synthetic_runner(self, ios, shard, *, omit_result=False, fail_build=False,
                             fail_frontend=False, fail_device_window=False,
                             missing_frontend=False, probe_case=None, fail_tests=False,
                             duplicate_result=False, fail_notification=False,
                             fail_notification_boot=False, fail_case=None, omit_identity=False,
                             failure_evidence=False, warm_launch=False, extra_env=None, runtime_preparation=None,
                             before_device=False):
        with tempfile.TemporaryDirectory(prefix="takupoke-shard-check-") as directory:
            repo = Path(directory)
            (repo / "tools").mkdir()
            (repo / "tests/ui").mkdir(parents=True)
            (repo / "bin").mkdir()
            (repo / "scratch").mkdir()
            for name in ("test-app-ui.sh", "resolve-xcode-packages.sh", "ui_test_manifest.py", "timed_command.py",
                         "notification_service_trace.py", "manual_ui_diagnostics.py", "watch_app_hang.py",
                         "boot-simulator-ui.sh", "simulator-ci-trace.sh", "simulator_ci_trace.py",
                         "simulator_failure_screenshot.py", "ui_warning_evidence.py",
                         "watch_silent_log.py", "ci_failure_summary.py", "xctest_spindump_excerpt.py"):
                shutil.copyfile(ROOT / "tools" / name, repo / "tools" / name)
            shutil.copyfile(ROOT / "tests/ui-warning-evidence.json", repo / "tests/ui-warning-evidence.json")
            if runtime_preparation is not None:
                # Synthetic iOS 26.5 preparation: records itself and exits with the requested status.
                (repo / "tools/prepare-ios26-runtime.py").write_text(
                    "import json, os, sys\n"
                    "with open(os.environ['CALLS'], 'a') as output:\n"
                    "    output.write(json.dumps(['prepare-ios26'] + sys.argv[1:]) + '\\n')\n"
                    f"sys.exit({int(runtime_preparation)})\n")
            for name in manifest.CHECK_SOURCES:
                shutil.copyfile(ROOT / "tests/ui" / name, repo / "tests/ui" / name)
            (repo / "tools/app_test_project.py").write_text(
                "import json, os\n"
                "with open(os.environ['CALLS'], 'a') as output:\n"
                "    output.write(json.dumps(['project', os.environ['TKPK_VOICEOVER_AUTOMATION']]) + '\\n')\n"
                "    if os.environ.get('TKPK_UI_SMALL_SE') == '1':\n"
                "        output.write(json.dumps(['small-se-project']) + '\\n')\n")
            fake = "#!" + sys.executable + "\n" + '''
import base64, json, os, plistlib, sys
from pathlib import Path
args = sys.argv[1:]
with open(os.environ['CALLS'], 'a') as output:
    output.write(json.dumps([Path(sys.argv[0]).name] + args) + '\\n')
if Path(sys.argv[0]).name == 'xcodebuild':
    if 'build-for-testing' in args and os.environ.get('FAIL_BUILD'): sys.exit(42)
    tests = [arg.rsplit('/', 1)[1] for arg in args if arg.startswith('-only-testing:')]
    if os.environ.get('OMIT_RESULT'): tests = tests[1:]
    if os.environ.get('DUPLICATE_RESULT') and tests: tests += tests[:1]
    for test in tests:
        status = 'skipped' if os.environ['TKPK_TEST_IOS'] == '26' and test == 'testVoiceOverReadsTimetableCard' else 'passed'
        if not os.environ.get('OMIT_IDENTITY'):
            owned=args[args.index('-destination')+1].split('id=',1)[1]
            record={'case':'-[PickerTapChecks.ApplicationChecks '+test+']','udid':owned,
                    'runtime':'26.5.0' if os.environ['TKPK_TEST_IOS']=='26' else '27.0.0',
                    'simulatorCompileTarget':True,'pid':123}
            print('TAKUPOKE_UI_EXECUTION_IDENTITY '+json.dumps(record),
                  file=sys.stderr if os.environ['TKPK_TEST_IOS']=='26' else sys.stdout)
            # xcodebuild forwards TEST_RUNNER_ variables to the runner (the Japanese build follows it).
            print('TAKUPOKE_UI_RUNNER_LANGUAGE '+{'pseudo':'en'}.get(os.environ.get('TEST_RUNNER_TKPK_UI_LANGUAGE','ja'),
                  os.environ.get('TEST_RUNNER_TKPK_UI_LANGUAGE','ja')))
        print(f"Test Case '-[PickerTapChecks.ApplicationChecks {test}]' {status} (1.234 seconds).",
              file=sys.stderr if os.environ['TKPK_TEST_IOS'] == '26' else sys.stdout)
    if 'test-without-building' in args and os.environ.get('FAIL_TESTS'): sys.exit(45)
    if os.environ.get('FAIL_CASE') in tests: sys.exit(49)
    if os.environ.get('FAIL_NOTIFICATION') and 'testNotificationControlsAndAppearance' in tests: sys.exit(46)
elif Path(sys.argv[0]).name == 'log': print('[]')
elif Path(sys.argv[0]).name == 'xcode-select': print(os.environ['SYNTHETIC_DEVELOPER'])
elif Path(sys.argv[0]).name == 'git' and args == ['rev-parse', 'HEAD']: print(os.environ['GITHUB_SHA'])
elif args == ['--sdk', 'iphonesimulator', '--show-sdk-version']: print('27.2')
elif Path(sys.argv[0]).name == 'defaults': print('1' if args[1] == 'com.apple.iphonesimulator' else '0')
elif Path(sys.argv[0]).name == 'open' and os.environ.get('FAIL_FRONTEND'): sys.exit(43)
elif (Path(sys.argv[0]).name == 'open' and os.environ.get('FAIL_DEVICE_WINDOW')
      and any(arg.startswith('devices://') for arg in args)): sys.exit(44)
elif args[:2] == ['simctl', 'list']:
    major = os.environ['TKPK_TEST_IOS']
    runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-' + major + ('-0' if major == '27' else '-5')
    se = 'com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation'
    device_type = se if os.environ.get('TKPK_UI_TEST_DEVICE') == 'iPhone SE (3rd generation)' else 'synthetic-device'
    actual_type = 'synthetic-device' if os.environ.get('WRONG_OWNED_SE_PROFILE') else device_type
    print(json.dumps({'runtimes': [{'isAvailable': True, 'identifier': runtime, 'version': major + ('.0' if major == '27' else '.5'), 'buildversion': '24A001' if major == '27' else '23F77'}, {'isAvailable': True, 'identifier': 'com.apple.CoreSimulator.SimRuntime.iOS-27-1', 'version': '27.1'}],
                      'devicetypes': [{'name': 'iPhone 16', 'identifier': 'synthetic-device'},
                                      {'name': 'iPhone SE (3rd generation)', 'identifier': se}],
                      'devices': {runtime: [{'udid': value, 'state': 'Shutdown' if args[2:3] == ['devices'] else 'Booted',
                          'dataPath': str(Path(os.environ['TAKUPOKE_FAKE_SIMULATOR_DEVICES']) / value / 'data'),
                          'deviceTypeIdentifier': actual_type, 'isAvailable': True}
                          for value in ['00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000002']]}}))
elif args[:2] == ['simctl', 'create']:
    creates = sum(json.loads(line)[1:3] == ['simctl', 'create']
                  for line in Path(os.environ['CALLS']).read_text().splitlines())
    udid = f'00000000-0000-0000-0000-{creates:012d}'
    preferences = Path(os.environ['TAKUPOKE_FAKE_SIMULATOR_DEVICES']) / udid / 'data/Library/Preferences'
    preferences.mkdir(parents=True)
    (preferences / '.GlobalPreferences.plist').write_bytes(plistlib.dumps({'UnrelatedSetting': 42}))
    print(udid)
elif args[:2] == ['simctl', 'boot']:
    path = Path(os.environ['TAKUPOKE_FAKE_SIMULATOR_DEVICES']) / args[2] / 'data/Library/Preferences/.GlobalPreferences.plist'
    expected = {'UnrelatedSetting': 42}
    if os.environ.get('TKPK_UI_PROBE_CASE') in ('localization-settings', 'localization-notification-language-change'):
        expected.update(AppleLanguages=['en-US', 'ja'], AppleLocale='en_US')
    assert plistlib.loads(path.read_bytes()) == expected
elif (args[:3] == ['simctl', 'bootstatus', '00000000-0000-0000-0000-000000000002']
      and os.environ.get('FAIL_NOTIFICATION_BOOT')): sys.exit(47)
elif args[:2] == ['simctl', 'io'] and args[3] == 'screenshot' and os.environ.get('FAKE_FAILURE_SCREENSHOT'):
    Path(args[4]).write_bytes(base64.b64decode(os.environ['FAKE_FAILURE_SCREENSHOT']))
elif args[:2] == ['simctl', 'get_app_container']: print(os.environ['APP_CONTAINER'])
'''
            for tool in ("xcrun", "xcodebuild", "xcode-select", "open", "defaults", "codesign", "log", "git"):
                path = repo / "bin" / tool
                path.write_text(fake)
                path.chmod(0o755)
            developer = repo / "Xcode.app/Contents/Developer"
            developer.mkdir(parents=True)
            frontend = (developer / "Applications/Simulator.app" if ios == 26 else
                        developer.parent / "Applications/DeviceHub.app")
            if not missing_frontend:
                frontend.mkdir(parents=True)
            calls_file = repo / "calls"
            environment = os.environ | {
                "PATH": str(repo / "bin") + os.pathsep + os.environ["PATH"],
                "TAKUPOKE_FAKE_SIMULATOR_DEVICES": str(repo.resolve() / "simulator-devices"),
                "TMPDIR": str(repo / "scratch"), "TKPK_TEST_IOS": str(ios),
                "TKPK_UI_SHARD": shard, "CALLS": str(calls_file),
                "APP_CONTAINER": str(repo / "container"), "SYNTHETIC_DEVELOPER": str(developer), "DEVELOPER_DIR": str(developer),
            }
            if fail_case:
                environment["FAIL_CASE"] = fail_case
            if warm_launch:
                environment["TKPK_UI_WARM_LAUNCH"] = "1"
            if fail_notification:
                environment["FAIL_NOTIFICATION"] = "1"
            if fail_notification_boot:
                environment["FAIL_NOTIFICATION_BOOT"] = "1"
            if fail_tests:
                environment["FAIL_TESTS"] = "1"
            if duplicate_result:
                environment["DUPLICATE_RESULT"] = "1"
            if omit_result:
                environment["OMIT_RESULT"] = "1"
            if omit_identity:
                environment["OMIT_IDENTITY"] = "1"
            if fail_build:
                environment["FAIL_BUILD"] = "1"
            if fail_frontend:
                environment["FAIL_FRONTEND"] = "1"
            if fail_device_window:
                environment["FAIL_DEVICE_WINDOW"] = "1"
            if probe_case:
                environment.update(TKPK_UI_RELAUNCH_PROBE="1", TKPK_UI_PROBE_CASE=probe_case)
            environment.update(extra_env or {})
            if failure_evidence:
                environment.update(TKPK_UI_EVIDENCE_DIR=str(repo / "evidence"), GITHUB_SHA="a" * 40,
                                   GITHUB_RUN_ID="123", GITHUB_RUN_ATTEMPT="2",
                                   FAKE_FAILURE_SCREENSHOT=base64.b64encode(FICTIONAL_SCREENSHOT).decode("ascii"))
            result = subprocess.run(["bash", "tools/test-app-ui.sh"], cwd=repo, env=environment,
                                    capture_output=True, text=True, timeout=15)
            calls = [json.loads(line) for line in calls_file.read_text().splitlines()] if calls_file.exists() else []
            screenshots = [call for call in calls if call[:3] == ["xcrun", "simctl", "io"] and call[4] == "screenshot"]
            # A failure captures the owned device's screen; a failure before any device exists has none.
            created = any(call[:3] == ["xcrun", "simctl", "create"] for call in calls)
            if before_device:
                # Stopped before any owned device existed: nothing to capture, shut down or delete.
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(created, result.stdout + result.stderr)
                self.assertEqual(list((repo / "scratch").iterdir()), [], "Owned scratch data must be removed")
                return result, calls
            self.assertEqual(len(screenshots), int(result.returncode != 0 and created), result.stdout + result.stderr)
            # A failed runner states its short summary exactly once.
            self.assertEqual(result.stdout.count("::group::TAKUPOKE failure summary"), int(result.returncode != 0),
                             result.stdout + result.stderr)
            if result.returncode != 0:
                self.assertIn(f"TAKUPOKE_FAILURE_SUMMARY Exit status: {result.returncode}", result.stdout)
            if screenshots:
                deletion = ["xcrun", "simctl", "delete", screenshots[0][3]]
                self.assertLess(calls.index(screenshots[0]), calls.index(deletion))
            self.assertEqual(list((repo / "scratch").iterdir()), [], "Owned scratch data must be removed")
            self.assertIn(["xcrun", "simctl", "shutdown", "00000000-0000-0000-0000-000000000001"], calls)
            self.assertIn(["xcrun", "simctl", "delete", "00000000-0000-0000-0000-000000000001"], calls)
            if len([call for call in calls if call[:3] == ["xcrun", "simctl", "create"]]) == 2:
                self.assertIn(["xcrun", "simctl", "shutdown", "00000000-0000-0000-0000-000000000002"], calls)
                self.assertIn(["xcrun", "simctl", "delete", "00000000-0000-0000-0000-000000000002"], calls)
            if failure_evidence:
                output = repo / "evidence" / "ios-27-runner-failure"
                self.assertTrue((output / "manifest.json").is_file(), result.stdout + result.stderr)
                evidence = json.loads((output / "manifest.json").read_text())
                self.assertEqual((evidence["result"], evidence["commit"], evidence["runID"], evidence["attempt"]),
                                 ("failed", "a" * 40, 123, 2))
                self.assertEqual(evidence["tests"], [])
                [capture] = evidence["screenshots"]
                self.assertEqual(capture["id"], "failure-diagnostic")
                self.assertEqual(capture["test"], "simulator-runner")
                self.assertEqual((output / capture["file"]).read_bytes(), FICTIONAL_SCREENSHOT)
            return result, calls

    def test_app_language_probes_prepare_only_the_owned_device_before_boot(self):
        for probe, test in (
            ("localization-settings", "testNativeSettingsLanguageChangeKeepsSavedClass"),
            ("localization-notification-language-change", "testNativeSettingsLanguageChangeDeliversExistingCountdownOnce"),
            ("localization-screens", "testNativeLocalizedDataSettingsRoutes"),
        ):
            with self.subTest(probe=probe):
                result, calls = self.run_synthetic_runner(27, "all", probe_case=probe)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                selectors = [arg.rsplit("/", 1)[1] for call in calls if "test-without-building" in call
                             for arg in call if arg.startswith("-only-testing:")]
                self.assertIn(test, selectors)
                prepared = "simulator-preferred-languages-complete" in result.stderr
                self.assertEqual(prepared, probe != "localization-screens")

    def test_english_voiceover_uses_a_fresh_device_after_screen_checks(self):
        probe = "localization-screens-and-voiceover"
        result, calls = self.run_synthetic_runner(27, "all", probe_case=probe)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        screens, voiceover = [call for call in calls if "test-without-building" in call]
        command = "-only-testing:PickerTapChecks/ApplicationChecks/"
        self.assertEqual([arg.removeprefix(command) for arg in screens if arg.startswith(command)],
                         list(manifest.LOCALIZED_SCREENS))
        self.assertEqual([arg.removeprefix(command) for arg in voiceover if arg.startswith(command)],
                         [manifest.VOICEOVER_TEST])
        first = "00000000-0000-0000-0000-000000000001"
        second = "00000000-0000-0000-0000-000000000002"
        retired = ["xcrun", "simctl", "delete", first]
        ready = ["xcrun", "simctl", "bootstatus", second, "-b"]
        self.assertIn(f"platform=iOS Simulator,id={first}", screens)
        self.assertIn(f"platform=iOS Simulator,id={second}", voiceover)
        self.assertLess(calls.index(screens), calls.index(retired))
        self.assertLess(calls.index(retired), calls.index(ready))
        self.assertLess(calls.index(ready), calls.index(voiceover))

    def test_week_warning_se_branch_requires_the_created_device_to_match_its_profile(self):
        for device, wrong_profile in (("iPhone SE (3rd generation)", ""), ("iPhone SE (3rd generation)", "1"), ("iPhone 16", "")):
            with self.subTest(device=device, wrong_profile=wrong_profile), patch.dict(os.environ, {
                "TKPK_UI_TEST_DEVICE": device, "WRONG_OWNED_SE_PROFILE": wrong_profile, "TKPK_UI_SMALL_SE": "1",
            }):
                result, calls = self.run_synthetic_runner(26, "all", probe_case="warning-timetable-boundary")
                self.assertEqual(result.returncode, int(bool(wrong_profile)), result.stdout + result.stderr)
                is_se = device.startswith("iPhone SE")
                self.assertEqual(["small-se-project"] in calls, is_se)
                observed = ["xcrun", "simctl", "list", "devices", "-j"]
                self.assertEqual(observed in calls, is_se)
                builds = [call for call in calls if call[0] == "xcodebuild" and "build-for-testing" in call]
                tests = [call for call in calls if call[0] == "xcodebuild" and "test-without-building" in call]
                if wrong_profile:
                    self.assertNotIn("Verified the owned iPhone SE Simulator device type and runtime.", result.stdout)
                    self.assertFalse(builds or tests)
                else:
                    self.assertEqual(len(builds), 1)
                    self.assertEqual(len(tests), 1)
                    if is_se:
                        self.assertLess(calls.index(observed), calls.index(builds[0]))
                    self.assertIn("-only-testing:PickerTapChecks/ApplicationChecks/" + manifest.TIMETABLE_WARNING_TEST, tests[0])

    def test_optional_hang_observer_preserves_phase_results_and_owned_cleanup(self):
        for failed in (False, True):
            with self.subTest(failed=failed), patch.dict(os.environ, {"TKPK_UI_HANG_DIAGNOSTICS": "1"}):
                result, calls = self.run_synthetic_runner(27, "all", probe_case="rows-context", fail_tests=failed)
                self.assertEqual(result.returncode, 1 if failed else 0, result.stdout + result.stderr)
                self.assertNotIn("TAKUPOKE_APP_STACK ", result.stdout)
                batches = [call for call in calls if call[0] == "xcodebuild" and "test-without-building" in call]
                self.assertEqual(len(batches), 1)
                self.assertEqual([arg.rsplit("/",1)[1] for arg in batches[0] if arg.startswith("-only-testing:")],
                                 list(manifest.PROBE_GROUPS["rows-context"]))

    def test_input_probe_runs_each_original_case_once_on_the_same_owned_device(self):
        cases = ("testSettingsAccountDataAndFileDetails", "testVoiceOverReadsTimetableCard")
        for failed in (None, *cases):
            with self.subTest(failed=failed):
                result, calls = self.run_synthetic_runner(27, "all", probe_case="input-delivery", fail_case=failed)
                self.assertEqual(result.returncode, 0 if failed is None else 1, result.stdout + result.stderr)
                builds = [call for call in calls if call[0] == "xcodebuild" and
                          "-resolvePackageDependencies" not in call]
                expected = cases  # the second case still runs after a failed first case
                self.assertEqual(len(builds), 1 + len(expected))
                self.assertEqual(builds[0][-1], "build-for-testing")
                for build, test in zip(builds[1:], expected, strict=True):
                    self.assertEqual(build[-1], "test-without-building")
                    self.assertEqual([arg for arg in build if arg.startswith("-only-testing:")],
                                     ["-only-testing:PickerTapChecks/ApplicationChecks/" + test])
                    self.assertIn("platform=iOS Simulator,id=00000000-0000-0000-0000-000000000001", build)
                self.assertEqual(sum(call[:3] == ["xcrun", "simctl", "create"] for call in calls), 1)

    def test_year_input_probe_keeps_preceding_case_and_reads_keyboard_settings_without_writes(self):
        cases = ("testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates",
                 "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair")
        for failed in (None, *cases):
            with self.subTest(failed=failed):
                result, calls = self.run_synthetic_runner(27, "all", probe_case="event-cache-input", fail_case=failed)
                self.assertEqual(result.returncode, 0 if failed is None else 1, result.stdout + result.stderr)
                reads = [call for call in calls if call[0] == "defaults"]
                self.assertEqual(reads, [["defaults", "read", domain, "ConnectHardwareKeyboard"]
                                       for domain in ("com.apple.iphonesimulator", "com.apple.DeviceHub")])
                for value in ("0", "1"):
                    self.assertIn('"connected": "' + value + '"', result.stdout)
                batches = [call for call in calls if call[0] == "xcodebuild" and "test-without-building" in call]
                self.assertEqual(len(batches), 1)
                self.assertEqual([arg.rsplit("/", 1)[1] for arg in batches[0] if arg.startswith("-only-testing:")], list(cases))
                self.assertEqual(sum(call[:3] == ["xcrun", "simctl", "create"] for call in calls), 1)

    def test_successful_notification_probe_observes_os_before_deleting_simulator(self):
        for ios in (26, 27):
            with self.subTest(ios=ios):
                result, calls = self.run_synthetic_runner(ios, "all", probe_case="notifications")
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                build = next(call for call in calls if call[0] == "xcodebuild" and
                             "test-without-building" in call)
                tests = [arg.rsplit("/", 1)[1] for arg in build if arg.startswith("-only-testing:")]
                self.assertEqual(tests, list(manifest.NOTIFICATION_PROBE_TESTS))
                observation = [call for call in calls if call[:6] ==
                    ["xcrun", "simctl", "spawn", "00000000-0000-0000-0000-000000000001", "log", "show"]]
                self.assertEqual(len(observation), 1)
                self.assertLess(calls.index(build), calls.index(observation[0]))
                self.assertLess(calls.index(observation[0]), calls.index(
                    ["xcrun", "simctl", "shutdown", "00000000-0000-0000-0000-000000000001"]))
                self.assertIn("TAKUPOKE_NOTIFICATION_SERVICES ", result.stdout)

    def test_headless_runner_keeps_all_selected_ui_cases_and_actual_size_commands(self):
        for ios in (26, 27):
            with self.subTest(ios=ios), patch.dict(os.environ, {"TKPK_SIMULATOR_FRONTEND": "headless"}):
                result, calls = self.run_synthetic_runner(ios, "A")
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse(any(call[0] in ("open", "xcode-select") for call in calls))
                selected = [arg.rsplit("/", 1)[1] for call in calls if call[0] == "xcodebuild"
                            and call[-1] == "test-without-building" for arg in call if arg.startswith("-only-testing:")]
                self.assertCountEqual(selected, manifest.SHARDS["A"])
                self.assertIn(["xcrun", "simctl", "ui", "00000000-0000-0000-0000-000000000001",
                               "content_size", "large"], calls)

    def test_passing_ui_completions_without_native_case_identities_fail_closed(self):
        for ios in (26, 27):
            with self.subTest(ios=ios):
                result, _ = self.run_synthetic_runner(ios, "A", omit_identity=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("exactly one native identity", result.stdout + result.stderr)

    def test_all_shards_on_both_os_preserve_selection_and_os_size_checks(self):
        short_phases = ("remaining", "notifications")
        expected_phases = {
            "A": short_phases,
            "B": ("week-motion", "before-settings", "settings", "after-settings", "voiceover", "notifications"),
            "W1": short_phases,
            "W2": ("remaining",),
        }
        self.assertEqual(set(expected_phases), set(manifest.SHARDS))
        for ios in (26, 27):
            for shard in manifest.SHARDS:
                with self.subTest(ios=ios, shard=shard):
                    phases = expected_phases[shard]
                    phase_count = len(phases)
                    separate_notifications = ios == 26 and "notifications" in phases
                    result, calls = self.run_synthetic_runner(ios, shard)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertNotIn("TAKUPOKE_AX_SERVICES ", result.stdout)
                    self.assertIn(["project", "1" if ios == 27 else "0"], calls)
                    resolutions = [call for call in calls if call[0] == "xcodebuild" and "-resolvePackageDependencies" in call]
                    self.assertEqual(len(resolutions), 1)
                    builds = [call for call in calls if call[0] == "xcodebuild" and "-resolvePackageDependencies" not in call]
                    self.assertEqual(len(builds), 1 + phase_count + (3 if shard == "B" else 0))
                    self.assertEqual(builds[0][-1], "build-for-testing")
                    self.assertFalse(any(arg.startswith("-only-testing:") for arg in builds[0]))
                    boot = ["xcrun", "simctl", "boot", "00000000-0000-0000-0000-000000000001"]
                    self.assertLess(calls.index(builds[0]), calls.index(boot))
                    frontends = [call for call in calls if call[0] == "open"]
                    self.assertEqual(len(frontends), 2 if ios == 27 or separate_notifications else 1)
                    frontend = frontends[0]
                    self.assertEqual(Path(frontend[2]).name, "Simulator.app" if ios == 26 else "DeviceHub.app")
                    self.assertEqual(frontend[3:], ["--args", "-CurrentDeviceUDID", "00000000-0000-0000-0000-000000000001"]
                                     if ios == 26 else [])
                    self.assertLess(calls.index(boot), calls.index(frontend))
                    self.assertLess(calls.index(frontend), calls.index(builds[1]))
                    if ios == 27:
                        window = frontends[1]
                        self.assertEqual(window[1:3], frontend[1:3])
                        self.assertEqual(window[3:], ["devices://device/open?id=00000000-0000-0000-0000-000000000001"])
                        ready = ["xcrun", "simctl", "bootstatus", "00000000-0000-0000-0000-000000000001", "-b"]
                        self.assertLess(calls.index(ready), calls.index(window))
                        self.assertLess(calls.index(window), calls.index(builds[1]))
                    self.assertTrue(all(build[-1] == "test-without-building" for build in builds[1:]))
                    batches = builds[1:1 + phase_count]
                    selected = []
                    for phase, batch in zip(phases, batches, strict=True):
                        tests = [arg.rsplit("/", 1)[1] for arg in batch if arg.startswith("-only-testing:")]
                        self.assertEqual(tests, list(manifest.phase_tests(manifest.SHARDS[shard], phase)))
                        selected.extend(tests)
                    self.assertEqual(len(selected), len(manifest.SHARDS[shard]))
                    self.assertEqual(sorted(selected), sorted(manifest.SHARDS[shard]))
                    if separate_notifications:
                        notification = batches[-1]
                        retired = ["xcrun", "simctl", "delete", "00000000-0000-0000-0000-000000000001"]
                        ready = ["xcrun", "simctl", "bootstatus", "00000000-0000-0000-0000-000000000002", "-b"]
                        self.assertLess(calls.index(batches[-2]), calls.index(retired))
                        self.assertLess(calls.index(retired), calls.index(ready))
                        self.assertLess(calls.index(ready), calls.index(notification))
                        self.assertTrue(all("platform=iOS Simulator,id=00000000-0000-0000-0000-000000000001" in batch
                                            for batch in batches[:-1]))
                        self.assertTrue(all("platform=iOS Simulator,id=00000000-0000-0000-0000-000000000002"
                                            in build for build in builds[phase_count:]))
                        self.assertEqual(frontends[1][3:],
                                         ["--args", "-CurrentDeviceUDID", "00000000-0000-0000-0000-000000000002"])
                    else:
                        self.assertEqual(sum(call[:3] == ["xcrun", "simctl", "create"] for call in calls), 1)
                        self.assertTrue(all("platform=iOS Simulator,id=00000000-0000-0000-0000-000000000001" in build
                                            for build in builds))
                    sizes = [call[-1] for call in calls if call[:2] == ["xcrun", "simctl"]
                             and "content_size" in call]
                    self.assertEqual(sizes, ["large"] * (2 if separate_notifications else 1) + (["extra-small", "extra-extra-extra-large",
                        "accessibility-extra-extra-extra-large"] if shard == "B" else []))
                    for build in builds[1 + phase_count:]:
                        self.assertEqual(build[-1], "test-without-building")
                        self.assertIn("-only-testing:PickerTapChecks/ApplicationChecks/" + manifest.SYSTEM_SIZE_TEST, build)

    def test_missing_xctest_completion_fails_shell_and_cleans_up(self):
        result, calls = self.run_synthetic_runner(27, "B", omit_result=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("XCTest completion differs", result.stderr)
        # One build and each of the nine phases once; none is accepted without its completion.
        self.assertEqual(len([call for call in calls if call[0] == "xcodebuild" and "-resolvePackageDependencies" not in call]), 10)
        self.assertIn("TAKUPOKE_UI_FAILED_PHASES ", result.stdout)

    def test_english_pass_reuses_the_build_and_device_after_the_japanese_shard(self):
        for shard in ("A", "W1"):
            with self.subTest(shard=shard):
                result, calls = self.run_synthetic_runner(27, shard, extra_env={"TKPK_UI_ENGLISH_PROBE": f"localization-errors-{shard}"})
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(sum("build-for-testing" in call for call in calls), 1)
                ran = Counter(arg.rsplit("/", 1)[1] for call in calls if "test-without-building" in call
                              for arg in call if arg.startswith("-only-testing:"))
                english = manifest.probe_groups()[f"localization-errors-{shard}"]
                system_size = 3 if manifest.SYSTEM_SIZE_TEST in manifest.SHARDS[shard] else 0
                self.assertEqual(ran, Counter(manifest.SHARDS[shard]) + Counter(english)
                                 + Counter({manifest.SYSTEM_SIZE_TEST: system_size}))
                # Each pass's results come from its own section of the runner log, in order.
                output = result.stdout
                self.assertLess(output.index("TAKUPOKE_UI_LANGUAGE_PASS END ja"), output.index("TAKUPOKE_UI_LANGUAGE_PASS BEGIN en"))
                with tempfile.NamedTemporaryFile("w", suffix=".log") as log:
                    log.write(output)
                    log.flush()
                    for arguments in (["--shard", shard, "--language-pass", "ja"],
                                      ["--relaunch-probe", "--probe-case", f"localization-errors-{shard}", "--language-pass", "en"]):
                        verified = subprocess.run([sys.executable, "-B", str(ROOT / "tools/ui_test_manifest.py"), *arguments,
                                                   "--mode", "verify", "--ios", "27", "--runner-log", "--log", log.name],
                                                  cwd=ROOT, capture_output=True, text=True)
                        self.assertEqual(verified.returncode, 0, verified.stdout + verified.stderr)
                # A notification phase never reuses a device that already answered the permission prompt.
                phases = [manifest.runner_phases(manifest.SHARDS[shard]), manifest.runner_phases(english)]
                creates = sum(call[:3] == ["xcrun", "simctl", "create"] for call in calls)
                self.assertEqual(creates, 1 + int(all("notifications" in pass_phases for pass_phases in phases)))

    def test_english_pass_requires_the_same_japanese_shard(self):
        for extra in ({"TKPK_UI_ENGLISH_PROBE": "localization-errors-B"},
                      {"TKPK_UI_ENGLISH_PROBE": "localization-errors-A", "TKPK_UI_LANGUAGE": "en"},
                      {"TKPK_UI_ENGLISH_PROBE": "localization-screens"}):
            with self.subTest(extra=extra):
                result, calls = self.run_synthetic_runner(27, "A", extra_env=extra, before_device=True)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertFalse(any("build-for-testing" in call for call in calls))

    def test_ios26_runtime_is_prepared_while_the_generic_build_runs(self):
        result, calls = self.run_synthetic_runner(26, "B", runtime_preparation=0,
                                                  extra_env={"TKPK_IOS26_RUNTIME_IN_PARALLEL": "1"})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual([call for call in calls if call[0] == "prepare-ios26"], [["prepare-ios26", "--hold-export"]])
        builds = [call for call in calls if "build-for-testing" in call]
        self.assertEqual(len(builds), 1)
        self.assertEqual(builds[0][builds[0].index("-destination") + 1], "generic/platform=iOS Simulator")
        self.assertIn("ARCHS=arm64", builds[0])
        create = next(i for i, call in enumerate(calls) if call[:3] == ["xcrun", "simctl", "create"])
        self.assertLess(calls.index(builds[0]), create)
        self.assertLess(next(i for i, call in enumerate(calls) if call[0] == "prepare-ios26"), create)
        # A failed preparation or build never creates or boots a device.
        for failing in ({"runtime_preparation": 1}, {"runtime_preparation": 0, "fail_build": True}):
            with self.subTest(failing=failing):
                result, calls = self.run_synthetic_runner(26, "B", extra_env={"TKPK_IOS26_RUNTIME_IN_PARALLEL": "1"},
                                                          before_device=True, **failing)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(any(call[:3] in (["xcrun", "simctl", "create"], ["xcrun", "simctl", "boot"]) for call in calls))
        # iOS 27 ignores the option.
        result, calls = self.run_synthetic_runner(27, "B", runtime_preparation=1, extra_env={"TKPK_IOS26_RUNTIME_IN_PARALLEL": "1"})
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(any(call[0] == "prepare-ios26" for call in calls))

    def test_warm_launch_is_opt_in_and_runs_once_before_the_first_test(self):
        _, calls = self.run_synthetic_runner(27, "B")
        self.assertFalse(any(call[:3] in (["xcrun", "simctl", "install"], ["xcrun", "simctl", "launch"]) for call in calls))
        result, calls = self.run_synthetic_runner(27, "B", warm_launch=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        warm = [i for i, call in enumerate(calls)
                if call[:3] in (["xcrun", "simctl", "install"], ["xcrun", "simctl", "launch"], ["xcrun", "simctl", "terminate"])]
        self.assertEqual([calls[i][2] for i in warm], ["install", "launch", "terminate"])
        boot = next(i for i, call in enumerate(calls) if call[:3] == ["xcrun", "simctl", "boot"])
        first_test = next(i for i, call in enumerate(calls) if "test-without-building" in call)
        self.assertLess(boot, warm[0])
        self.assertLess(warm[-1], first_test)
        self.assertEqual(calls[warm[1]][-1], "jp.n624.takupoke.app-checks")

    def test_failed_ui_build_does_not_boot_or_run_tests_and_still_cleans_up(self):
        result, calls = self.run_synthetic_runner(27, "A", fail_build=True)
        self.assertEqual(result.returncode, 42, result.stdout + result.stderr)
        self.assertNotIn(["xcrun", "simctl", "boot", "00000000-0000-0000-0000-000000000001"], calls)
        builds = [call for call in calls if call[0] == "xcodebuild" and "-resolvePackageDependencies" not in call]
        self.assertEqual(len(builds), 1)
        self.assertEqual(builds[0][-1], "build-for-testing")

    def test_failed_frontend_launch_does_not_run_ui_and_cleans_owned_device(self):
        result, calls = self.run_synthetic_runner(27, "A", fail_frontend=True)
        self.assertEqual(result.returncode, 43, result.stdout + result.stderr)
        self.assertFalse(any("test-without-building" in call for call in calls))
        self.assertTrue(any(call[0] == "open" for call in calls))

    def test_owned_failure_before_xctest_uses_the_artifact_without_printing_the_png(self):
        result, calls = self.run_synthetic_runner(27, "A", fail_frontend=True, failure_evidence=True)
        self.assertEqual(result.returncode, 43, result.stdout + result.stderr)
        self.assertFalse(any("test-without-building" in call for call in calls))
        self.assertNotIn("TAKUPOKE_UI_IMAGE", result.stdout + result.stderr)

    def test_missing_selected_xcode_frontend_fails_without_running_ui(self):
        result, calls = self.run_synthetic_runner(27, "A", missing_frontend=True)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("No supported simulator frontend", result.stderr)
        self.assertFalse(any("test-without-building" in call for call in calls))
        self.assertFalse(any(call[0] == "open" for call in calls))

    def test_failed_owned_device_window_does_not_run_ui_and_cleans_up(self):
        result, calls = self.run_synthetic_runner(27, "A", fail_device_window=True)
        self.assertEqual(result.returncode, 44, result.stdout + result.stderr)
        self.assertFalse(any("test-without-building" in call for call in calls))
        self.assertTrue(any("devices://device/open?id=00000000-0000-0000-0000-000000000001" in call for call in calls))

    def test_failed_or_duplicate_batches_run_each_remaining_phase_once_and_fail(self):
        # Since 2026-12-08 a failed phase no longer stops the remaining phases, so every
        # selected case has a result; nothing is retried and the runner still fails.
        for flags, message in (({"fail_tests": True}, None),
                               ({"duplicate_result": True}, "XCTest completion differs")):
            with self.subTest(flags=flags):
                result, calls = self.run_synthetic_runner(26, "B", **flags)
                self.assertNotEqual(result.returncode, 0)
                if message:
                    self.assertIn(message, result.stderr)
                self.assertIn("TAKUPOKE_AX_SERVICES ", result.stdout)
                observations = [i for i, call in enumerate(calls) if call[-2:] == ["launchctl", "list"]]
                # iOS 26 B replaces the device before notifications; diagnose the device in use at the end.
                self.assertEqual(sum(call[:3] == ["xcrun", "simctl", "create"] for call in calls), 2)
                deletion = len(calls) - 1 - calls[::-1].index(["xcrun", "simctl", "delete", "00000000-0000-0000-0000-000000000002"])
                self.assertTrue(observations and all(i < deletion for i in observations))
                attempts = [tuple(arg for arg in call if arg.startswith("-only-testing:"))
                            for call in calls if "test-without-building" in call]
                self.assertEqual(len(attempts), 9)
                self.assertEqual(attempts[0], ("-only-testing:PickerTapChecks/ApplicationChecks/" + manifest.WEEK_MOTION_TEST,))
                batches = attempts[:6]
                self.assertEqual(len(set(batches)), 6, "A failed phase is never retried")
                self.assertEqual(set(attempts[6:]),
                                 {("-only-testing:PickerTapChecks/ApplicationChecks/testTimetableUsesSystemTextSize",)})
                self.assertIn("TAKUPOKE_UI_FAILED_PHASES week-motion ", result.stdout)
                sizes = [call[-1] for call in calls if "content_size" in call]
                self.assertEqual(sizes, ["large", "large"] + ["extra-small", "extra-extra-extra-large", "accessibility-extra-extra-extra-large"])

    def test_failed_final_notification_batch_is_not_rescued_by_passed_scenarios(self):
        for ios in (26, 27):
            with self.subTest(ios=ios):
                result, calls = self.run_synthetic_runner(ios, "B", fail_notification=True)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout.count('TAKUPOKE_HOST_BOOT_FAILURE '), 1)
                host = next(i for i, call in enumerate(calls) if call[:2] == ["log", "show"])
                guest = next(i for i, call in enumerate(calls)
                             if call[:3] == ["xcrun", "simctl", "spawn"] and call[4:6] == ["log", "show"])
                self.assertLess(host, guest)
                attempts = [call for call in calls if "test-without-building" in call]
                # The OS text-size phases still run after the failed notification batch.
                self.assertEqual(len(attempts), 9)
                selected = [arg.rsplit("/", 1)[1] for arg in attempts[5]
                            if arg.startswith("-only-testing:")]
                self.assertEqual(selected, ["testNotificationControlsAndAppearance", manifest.COUNTDOWN_NOTIFICATION_TEST])
                self.assertIn("TAKUPOKE_UI_FAILED_PHASES notifications\n", result.stdout)
                self.assertEqual([call[-1] for call in calls if "content_size" in call],
                                 ["large"] * (2 if ios == 26 else 1) + ["extra-small", "extra-extra-extra-large", "accessibility-extra-extra-extra-large"])

    def test_failed_fresh_notification_device_boot_stops_and_cleans_both_devices(self):
        result, calls = self.run_synthetic_runner(26, "B", fail_notification_boot=True)
        self.assertEqual(result.returncode, 47, result.stdout + result.stderr)
        attempts = [call for call in calls if "test-without-building" in call]
        self.assertEqual(len(attempts), 5, "Do not start or retry notifications after failed boot")
        self.assertEqual([call[-1] for call in calls if "content_size" in call], ["large"])
