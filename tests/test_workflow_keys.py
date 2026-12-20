"""Workflow mappings never repeat a key (2026-12-08: a moved `type:` line went unnoticed)."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
KEY = re.compile(r"^( *)(- )?([A-Za-z0-9_.-]+):(?:\s|$)")


def duplicate_keys(text):
    """Return (line, key) for keys repeated within one mapping; block scalars are skipped."""
    found = []
    scopes = []  # (indent, keys) from outer to inner
    scalar_indent = None
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        if scalar_indent is not None:
            if indent > scalar_indent:
                continue
            scalar_indent = None
        match = KEY.match(line)
        if not match:
            continue
        item = match[2] is not None
        key_indent = indent + (2 if item else 0)
        while scopes and (scopes[-1][0] > key_indent or (item and scopes[-1][0] >= key_indent)):
            scopes.pop()
        if not scopes or scopes[-1][0] < key_indent:
            scopes.append((key_indent, set()))
        keys = scopes[-1][1]
        if match[3] in keys:
            found.append((number, match[3]))
        keys.add(match[3])
        if re.search(r":\s*[|>][-+]?\s*(#.*)?$", line):
            scalar_indent = indent
    return found


class WorkflowKeyTests(unittest.TestCase):
    def test_detector_finds_a_repeated_input_type(self):
        sample = ("on:\n  workflow_dispatch:\n    inputs:\n      a:\n        description: x\n"
                  "        type: string\n        type: string\n      b:\n        type: string\n")
        self.assertEqual(duplicate_keys(sample), [(7, "type")])
        self.assertEqual(duplicate_keys("steps:\n  - name: a\n    run: |\n      name: b\n      name: c\n"
                                        "  - name: d\n"), [])

    def test_no_workflow_repeats_a_key(self):
        for path in sorted((ROOT / ".github/workflows").glob("*.yml")):
            with self.subTest(workflow=path.name):
                self.assertEqual(duplicate_keys(path.read_text(encoding="utf-8")), [])


class HermeticUnitTestTests(unittest.TestCase):
    def test_unit_tests_never_inherit_the_job_simulator_runtime(self):
        # 48015538217: the workflow-level TKPK_IOS27_RUNTIME reached the synthetic runner tests.
        for path in sorted((ROOT / ".github/workflows").glob("*.yml")):
            text = path.read_text(encoding="utf-8")
            if "TKPK_IOS27_RUNTIME" not in text and "TKPK_UI_WARM_LAUNCH" not in text:
                continue
            for line in text.splitlines():
                if "python3 -B -m unittest discover" in line:
                    with self.subTest(workflow=path.name, line=line.strip()):
                        command = line.split("run:", 1)[-1].split()
                        self.assertEqual(command[0], "env")
                        flags = command[:command.index("python3")]
                        for variable in ("TKPK_IOS27_RUNTIME", "TKPK_UI_WARM_LAUNCH"):
                            self.assertIn(["-u", variable], [flags[i:i + 2] for i in range(len(flags) - 1)])


if __name__ == "__main__":
    unittest.main()
