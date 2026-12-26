"""Print the relevant part of a spindump that XCTest attached to a failed UI test.

XCTest records a spindump when, for example, launching the app times out. The
runner already exports a failed test's attachments; this prints a bounded
excerpt to the job log instead of keeping the file. Only the report header and
the blocks of the processes involved in launching and driving the fictional
test app are kept, without file paths.
"""
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

PREFIX = "TAKUPOKE_SPINDUMP "
WATCHED = ("Takupoke", "SpringBoard", "runningboardd", "FrontBoard", "backboardd", "testmanagerd",
           "PickerTapChecks-Runner", "XCTRunner", "launchd_sim", "assertiond", "CoreSimulatorBridge")
HEADER_LIMIT = 30
BLOCK_LIMIT = 60
TOTAL_LIMIT = 400
FILE_LIMIT = 64 * 1024 * 1024
PATH_LINE = re.compile(r"^\s*(Path|Parent Path|Responsible Path|Binary Images|Image):|/Users/|/private/|/var/folders/")


APP_FRAME = re.compile(r"^\s*(\d+)\s+(.+?\(.*\bin Takupoke(?:\.debug\.dylib)?\b.*)$")
APP_FRAME_LIMIT = 30


def app_frames(lines):
    """The test app's own frames below the first lines, heaviest first, once per symbol."""
    best = {}
    for line in lines:
        match = APP_FRAME.match(line)
        if not match:
            continue
        samples, frame = int(match[1]), re.sub(r"\s*\[0x[0-9a-f]+\].*$", "", match[2]).strip()
        symbol = frame.split(" (", 1)[0]
        if samples > best.get(symbol, (0, ""))[0]:
            best[symbol] = (samples, frame)
    ranked = sorted(best.values(), key=lambda item: -item[0])[:APP_FRAME_LIMIT]
    return ["app frames by samples:"] + [f"  {samples}  {frame}" for samples, frame in ranked] if ranked else []


def excerpt(text):
    lines = text.splitlines()
    starts = [index for index, line in enumerate(lines) if line.startswith("Process:")]
    header_end = starts[0] if starts else len(lines)
    kept = [line for line in lines[:header_end] if line.strip() and not PATH_LINE.search(line)][:HEADER_LIMIT]
    for position, start in enumerate(starts):
        end = starts[position + 1] if position + 1 < len(starts) else len(lines)
        name = lines[start].split(":", 1)[1].strip()
        if not any(watched in name for watched in WATCHED):
            continue
        block = [line for line in lines[start:end] if line.strip() and not PATH_LINE.search(line)]
        kept += block[:BLOCK_LIMIT]
        if len(block) > BLOCK_LIMIT:
            kept.append(f"... {len(block) - BLOCK_LIMIT} more lines of this process")
        kept += app_frames(block[BLOCK_LIMIT:])
    if len(kept) > TOTAL_LIMIT:
        kept = kept[:TOTAL_LIMIT] + [f"... {len(kept) - TOTAL_LIMIT} more lines omitted"]
    return [PREFIX + line.rstrip() for line in kept]


def print_from_export(export_dir, manifest, emit=print):
    """Print excerpts of Spindump attachments named in an exported attachment manifest."""
    printed = 0
    for group in manifest:
        for attachment in group.get("attachments", []):
            name = attachment.get("suggestedHumanReadableName", "")
            exported = attachment.get("exportedFileName", "")
            if not name.startswith("Spindump") or not re.fullmatch(r"[0-9A-Za-z._-]+\.txt", exported):
                continue
            path = export_dir / exported
            if path.is_symlink() or not path.is_file() or path.stat().st_size > FILE_LIMIT:
                emit(PREFIX + "unavailable: " + name, flush=True)
                continue
            emit(PREFIX + "begin " + group.get("testIdentifier", "unknown test"), flush=True)
            emit("\n".join(excerpt(path.read_text(encoding="utf-8", errors="replace"))), flush=True)
            emit(PREFIX + "end", flush=True)
            printed += 1
    return printed


def print_from_result(bundle, emit=print):
    """Print the spindumps of a result bundle that no evidence collection reads. Never fails the caller."""
    try:
        if not bundle.is_dir():
            return
        with tempfile.TemporaryDirectory(dir=bundle.parent, prefix="owned-spindumps-") as directory:
            export_dir = Path(directory)
            subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(bundle),
                            "--output-path", str(export_dir)], check=True, timeout=120)
            manifest = export_dir / "manifest.json"
            if manifest.is_file():
                print_from_export(export_dir, json.loads(manifest.read_text(encoding="utf-8")), emit=emit)
    except Exception as error:  # Diagnostics never change the test result.
        emit(f"{PREFIX}unavailable: {type(error).__name__}", flush=True)


if __name__ == "__main__":
    print_from_result(Path(sys.argv[1]))
