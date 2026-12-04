"""Parse Swift after running the same source generation used by native UI tests."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

from app_test_project import generate_app_sources
from manual_ui_project import instrument_manual_sources
from ui_test_manifest import CHECK_SOURCES, MANUAL_CHECK_SOURCES, check_source, manual_check_source, validate_source

ROOT = Path(__file__).resolve().parents[1]


def check(profile, probe_case=None):
    compiler = shutil.which("swiftc")
    if not compiler:
        raise SystemExit("swiftc is required for generated UI source checks")
    subprocess.run([compiler, "--version"], check=True)
    with tempfile.TemporaryDirectory(prefix="takupoke-generated-ui-") as scratch:
        app = generate_app_sources(scratch, probe_case=probe_case,
                                   mapping_baseline=probe_case == "mapping-performance-baseline")
        if profile == "manual":
            manual_check_source(ROOT)
            instrument_manual_sources(app)
            test_sources = MANUAL_CHECK_SOURCES
        else:
            validate_source(check_source())
            test_sources = CHECK_SOURCES
        generated = sorted(app.glob("*.swift"))
        tests = [ROOT / "tests/ui" / name for name in test_sources]
        tests.extend(ROOT / "tests/Support" / name for name in (
            "ObservedScreenGeometry.swift", "SimulatorIdentityTestCase.swift"))
        for group, files in (("application", generated), ("XCTest", tests)):
            if not files or any(not source.is_file() for source in files):
                raise ValueError(f"Missing generated {profile} {group} sources")
            subprocess.run([compiler, "-frontend", "-parse", *files], check=True)
            print(f"Generated Swift syntax: profile={profile} group={group} files={len(files)}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", choices=("app", "manual"))
    parser.add_argument("--probe-case")
    args = parser.parse_args()
    if args.probe_case and args.profile != "app":
        parser.error("--probe-case applies only to app source generation")
    check(args.profile, args.probe_case)
