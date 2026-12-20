"""Prepare exact iOS 26.5 in a disposable hosted runner: the preinstalled runtime with Xcode 26.6, or a download for a newer SDK."""
import argparse, json, os, re, shutil, subprocess, tempfile, time, uuid
from contextlib import contextmanager
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--hold-export", action="store_true")
mode.add_argument("--cleanup-export", action="store_true")
args = parser.parse_args()
OWNER = b"takupoke-ios26-runtime-export-v1\n"
IOS26_BUILD = "23F77"
IOS26_RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-26-5"

def owned_export():
    return Path(os.environ["RUNNER_TEMP"]).resolve(strict=True) / "takupoke-ios26-runtime-export-owned"

def cleanup_export():
    owned = owned_export()
    if owned.is_symlink():
        raise SystemExit("Refusing symlink runtime export")
    if not owned.exists():
        return
    marker = owned / ".takupoke-owner"
    if not owned.is_dir() or marker.is_symlink() or not marker.is_file() or marker.read_bytes() != OWNER:
        raise SystemExit("Refusing unowned runtime export")
    shutil.rmtree(owned)

@contextmanager
def export_directory():
    if args.hold_export:
        # CoreSimulator may still use an exported image after registration.
        # Keep its backing files through all tests and device cleanup in this job.
        owned = owned_export()
        owned.mkdir(mode=0o700)
        (owned / ".takupoke-owner").write_bytes(OWNER)
        yield str(owned)
    else:
        with tempfile.TemporaryDirectory(prefix="takupoke-runtime-owned-", dir=os.environ["RUNNER_TEMP"]) as owned:
            yield owned

if args.cleanup_export:
    cleanup_export()
    raise SystemExit(0)

expected_sdk = os.environ.get("TKPK_EXPECTED_IOS_SDK", "27.0")
if expected_sdk not in ("26.5", "27.0", "27.1", "27.2"):
    raise SystemExit("Unsupported explicit comparison SDK")
actual_sdk = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"],
                            check=True, capture_output=True, text=True, timeout=120).stdout.strip()
if actual_sdk != expected_sdk:
    raise SystemExit("iOS 26.5 comparison requires the exact requested SDK " + expected_sdk)

def available26():
    # The first listing on a fresh macos-26 runner took over 30 seconds (run 50528258326).
    result = subprocess.run(["xcrun", "simctl", "list", "runtimes", "-j"],
                            check=True, capture_output=True, text=True, timeout=120)
    registered = [r for r in json.loads(result.stdout)["runtimes"]
            if r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")
            and r["version"].split(".")[0] == "26"]
    available = [r for r in registered if r.get("isAvailable")]
    exact = [r for r in available if r["version"] == "26.5"]
    pinned = len(exact) == 1 and exact[0].get("buildversion") == IOS26_BUILD
    return [tuple(map(int, r["version"].split("."))) for r in available], bool(registered), pinned

def runtime_images(stage, timeout=30):
    result = subprocess.run(["xcrun", "simctl", "runtime", "list", "-j"],
                            check=True, capture_output=True, text=True, timeout=timeout)
    images = json.loads(result.stdout)
    print("TAKUPOKE_IOS26_RUNTIME_IMAGES stage=" + stage + " " +
          json.dumps(images, separators=(",", ":")), flush=True)
    return images

def target_images(images):
    return {key: item for key, item in images.items() if item.get("runtimeIdentifier") == IOS26_RUNTIME}

def exact_image(key, image):
    return (str(uuid.UUID(key)).upper() == key and image.get("identifier") == key
            and image.get("runtimeIdentifier") == IOS26_RUNTIME and image.get("build") == IOS26_BUILD
            and image.get("version") == "26.5"
            and image.get("platformIdentifier") == "com.apple.platform.iphonesimulator")

def known_preference_state(image):
    return (image.get("state") == "Ready" or image.get("state") == "Unusable"
            and image.get("unusableSubstate") == "Cryptex Mount Preferred")

def require_no_started_devices():
    result = subprocess.run(["xcrun", "simctl", "list", "devices", "-j"],
                            check=True, capture_output=True, text=True, timeout=30)
    devices = json.loads(result.stdout)["devices"]
    if any(device.get("state") != "Shutdown" for group in devices.values() for device in group):
        raise SystemExit("Refusing runtime removal while a device is started or unknown")

def owned_asset_image(key, image, asset_path):
    return (exact_image(key, image) and image.get("path") == str(asset_path)
            and image.get("deletable") is True and known_preference_state(image))

def owned_rescanned_image(key, image, asset_path, before):
    # Ownership is independent of an asynchronously registered image's state.
    # Callers must observe an allowed deletion state before mutating it.
    if (exact_image(key, image) and image.get("path") == str(asset_path)
            and image.get("deletable") is True):
        return True
    path = Path(image.get("path", ""))
    parent = image.get("parentIdentifier", "")
    return (exact_image(key, image) and image.get("deletable") is True
            and path.parent == asset_path / "Restore"
            and re.fullmatch(r"[0-9]{3}-[0-9]{5}-[0-9]{3}\.dmg", path.name) is not None
            and not path.is_symlink() and not path.parent.is_symlink()
            and image.get("parentMountPath") == str(asset_path)
            and str(uuid.UUID(parent)).upper() == parent and parent != key and parent not in before
            and image.get("signatureState") == "Verified" and image.get("supportedArchitectures") == ["arm64"])

def pending_owned_verification(key, image, asset_path, before):
    # An incomplete signature check is evidence of preparation progress only.
    # It never authorizes deletion, import, or use as the requested runtime.
    path = Path(image.get("path", ""))
    parent = image.get("parentIdentifier", "")
    try:
        new_ids = (str(uuid.UUID(key)).upper() == key and image.get("identifier") == key
                   and key not in before and str(uuid.UUID(parent)).upper() == parent
                   and parent != key and parent not in before)
    except (ValueError, AttributeError, TypeError):
        return False
    return (new_ids and image.get("deletable") is True
            and image.get("state") == "Verifying" and image.get("signatureState") == "Personalized"
            and image.get("kind") == "Patchable Cryptex Disk Image"
            and path.parent == asset_path / "Restore"
            and re.fullmatch(r"[0-9]{3}-[0-9]{5}-[0-9]{3}\.dmg", path.name) is not None
            and not path.is_symlink() and not path.parent.is_symlink()
            and image.get("parentMountPath") == str(asset_path)
            and not any(field in image for field in
                        ("runtimeIdentifier", "build", "version", "platformIdentifier", "supportedArchitectures")))

def delete_owned_asset_image(key, asset_path):
    removal = subprocess.run(["xcrun", "simctl", "runtime", "delete", key],
                             capture_output=True, text=True, timeout=180)
    print(removal.stdout + removal.stderr, end="", flush=True)
    if removal.returncode:
        # Preserve targeted host evidence if Apple's prescribed cleanup fails.
        # This read-only diagnostic never changes cleanup acceptance.
        asset_hash = asset_path.parent.name.removesuffix(".asset")
        predicate = ('(process == "simdiskimaged" OR process == "mobileassetd" OR process == "simctl") AND '
                     '(eventMessage CONTAINS "' + asset_hash + '" OR '
                     'eventMessage CONTAINS "reclaim" OR eventMessage CONTAINS "purge")')
        try:
            with tempfile.TemporaryFile() as output:
                diagnostic = subprocess.run(["/usr/bin/log", "show", "--last", "2m", "--info", "--debug", "--style", "compact",
                                             "--predicate", predicate], stdout=output, stderr=subprocess.STDOUT,
                                            timeout=15)
                output.seek(0, os.SEEK_END)
                size = output.tell()
                output.seek(max(0, size - 32768))
                raw = output.read(32768)
                print("TAKUPOKE_IOS26_ASSET_FAILURE " + json.dumps({"exit": diagnostic.returncode,
                      "truncated": size > 32768, "text": raw.decode("utf-8", errors="replace")}), flush=True)
        except (OSError, subprocess.TimeoutExpired) as error:
            print("TAKUPOKE_IOS26_ASSET_FAILURE " + json.dumps({"unknown": type(error).__name__}), flush=True)
    return removal

def reclaim_owned_asset(before, download_id, download_image, asset_path):
    if not owned_asset_image(download_id, download_image, asset_path):
        raise SystemExit("Refusing removal of an unowned or unknown runtime image")
    require_no_started_devices()
    removal = delete_owned_asset_image(download_id, asset_path)
    message = removal.stdout + removal.stderr
    if removal.returncode:
        partial = (removal.returncode == 30
            and "(domain=com.apple.CoreSimulator.simdiskimaged.SimDiskImageError, code=30):" in message
            and "Removed the runtime, but did not reclaim its MobileAsset: " + str(asset_path) + "/" in message.splitlines()
            and "Run 'xcrun simctl runtime scan-and-mount' to re-register the runtime, then delete it again." in message.splitlines())
        if not partial:
            raise subprocess.CalledProcessError(removal.returncode, removal.args,
                                                output=removal.stdout, stderr=removal.stderr)
        if target_images(runtime_images("after-partial-removal")):
            raise SystemExit("Partial removal left an unexpected target runtime registration")
        scan_started = time.monotonic()
        subprocess.run(["xcrun", "simctl", "runtime", "scan-and-mount"], check=True, timeout=180)
        observation_seconds = 30
        scan_deadline = time.monotonic() + observation_seconds
        while True:
            remaining_seconds = scan_deadline - time.monotonic()
            if remaining_seconds <= 0:
                raise SystemExit(f"Owned asset re-registration did not complete within {observation_seconds} seconds")
            try:
                images = runtime_images("after-owned-asset-rescan", timeout=remaining_seconds)
            except subprocess.TimeoutExpired:
                raise SystemExit(f"Owned asset re-registration did not complete within {observation_seconds} seconds") from None
            if time.monotonic() > scan_deadline:
                raise SystemExit("Owned asset re-registration exceeded its observation deadline")
            candidates = target_images(images)
            verifying = {key: image for key, image in images.items()
                         if pending_owned_verification(key, image, asset_path, before)}
            if verifying:
                if len(verifying) != 1 or candidates:
                    raise SystemExit("Rescan introduced ambiguous runtime verification")
                # N241: Apple has not supplied the final runtime identity yet.
                # Observe this one owned signature check within a fixed cap;
                # no command is repeated and none of the acceptance checks move.
                observation_seconds = 180
                scan_deadline = scan_started + observation_seconds
                if time.monotonic() >= scan_deadline:
                    raise SystemExit("Owned asset signature verification did not complete within 180 seconds from scan start")
            if len(candidates) > 1:
                raise SystemExit("Rescan introduced ambiguous runtime images")
            present = asset_path.exists()
            print("TAKUPOKE_IOS26_OWNED_ASSET present=" + str(present).lower(), flush=True)
            if not candidates:
                if not present:
                    if verifying:
                        raise SystemExit("Verifying runtime lost its owned backing asset")
                    break
                time.sleep(min(1, max(0, scan_deadline - time.monotonic())))
                continue
            recovered_id, recovered = next(iter(candidates.items()))
            if recovered_id in before or not owned_rescanned_image(recovered_id, recovered, asset_path, before):
                raise SystemExit("Refusing removal of an unowned re-registered runtime image")
            if recovered.get("state") == "Reading":
                # N234: this owned image is still being registered. Observe it
                # within the existing deadline; never delete a Reading image.
                time.sleep(min(1, max(0, scan_deadline - time.monotonic())))
                continue
            if not known_preference_state(recovered):
                raise SystemExit("Refusing removal of an unready re-registered runtime image")
            require_no_started_devices()
            delete_owned_asset_image(recovered_id, asset_path).check_returncode()
            break
    if target_images(runtime_images("after-owned-asset-removal")) or asset_path.exists():
        raise SystemExit("The newly owned MobileAsset must be fully reclaimed before import")

versions, registered, pinned = available26()
if expected_sdk == "26.5":
    # 2026-12-20 (user decision): iOS 26 jobs run on the macos-26 image with Xcode 26.6, whose
    # iOS 26.5 runtime is preinstalled. Nothing is downloaded, imported or replaced here.
    if args.hold_export:
        raise SystemExit("The preinstalled iOS 26.5 runtime needs no owned export")
    listed = json.loads(subprocess.run(["xcrun", "simctl", "list", "runtimes", "-j"], check=True,
                                       capture_output=True, text=True, timeout=120).stdout)["runtimes"]
    exact = [r for r in listed if r.get("isAvailable") and r.get("version") == "26.5"
             and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
    if not versions or max(versions) != (26, 5) or len(exact) != 1 or not exact[0].get("buildversion"):
        raise SystemExit("Require one available preinstalled iOS 26.5 runtime")
    print("Comparison runtime: preinstalled iOS 26.5 (build " + exact[0]["buildversion"] + ") with SDK " + expected_sdk)
    raise SystemExit(0)
if not versions:
    if registered:
        raise SystemExit("Registered iOS 26 runtime is unavailable; refusing replacement")
    with export_directory() as owned:
        before = runtime_images("before-download")
        if target_images(before):
            raise SystemExit("Refusing replacement of a pre-existing iOS 26.5 runtime image")
        asset_root = Path("/System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime")
        existing_assets = set(asset_root.glob("*.asset"))
        subprocess.run(["xcodebuild", "-downloadPlatform", "iOS", "-buildVersion", IOS26_BUILD,
                        "-architectureVariant", "arm64", "-exportPath", owned], check=True, timeout=600)
        downloaded = target_images(runtime_images("after-download"))
        if len(downloaded) != 1:
            raise SystemExit("Download must introduce one unambiguous owned runtime image")
        download_id, download_image = next(iter(downloaded.items()))
        asset_path = Path(download_image.get("path", ""))
        if (download_id in before or not exact_image(download_id, download_image)
                or asset_path.name != "AssetData" or asset_path.parent.parent != asset_root
                or not re.fullmatch(r"[0-9a-f]{40}\.asset", asset_path.parent.name)
                or asset_path.parent in existing_assets):
            raise SystemExit("Refusing an unowned downloaded runtime image")
        images = list(Path(owned).glob("*.exportedBundle")) + list(Path(owned).glob("*.dmg"))
        if len(images) != 1 or images[0].is_symlink() or not (
                images[0].is_dir() if images[0].suffix == ".exportedBundle" else images[0].is_file()):
            raise SystemExit("Comparison requires one owned exported runtime bundle or image")
        importer = ["xcodebuild"]
        if images[0].suffix == ".exportedBundle":
            # CoreSimulator requires elevated privileges to copy a directory source.
            if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_OS") != "macOS":
                raise SystemExit("Directory runtime import requires a macOS Actions runner")
            importer = ["sudo", "-n", "/usr/bin/xcodebuild"]
        # Keep the portable export, and remove our unused MobileAsset BEFORE
        # importing. This avoids creating the duplicate registrations (N226).
        reclaim_owned_asset(before, download_id, download_image, asset_path)
        subprocess.run([*importer, "-importPlatform", str(images[0])], check=True, timeout=180)
        imported = target_images(runtime_images("after-import"))
        if len(imported) != 1:
            raise SystemExit("Import must leave one unambiguous local runtime image")
        local_id, local_image = next(iter(imported.items()))
        if (local_id in before or local_id == download_id or not exact_image(local_id, local_image)
                or local_image.get("state") != "Ready"
                or local_image.get("path") != "/Library/Developer/CoreSimulator/Cryptex/Images/" + local_id
                or asset_path.exists()):
            raise SystemExit("Import did not preserve one ready local image without the owned MobileAsset")
    versions, _, pinned = available26()
if not versions or max(versions) != (26, 5) or not pinned:
    raise SystemExit("Comparison requires one available iOS 26.5 runtime with exact build " + IOS26_BUILD)
print("Comparison runtime: iOS 26.5 (build " + IOS26_BUILD + ")")
