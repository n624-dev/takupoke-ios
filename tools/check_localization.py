"""Check the Japanese/English String Catalogs and their actual Apple build resources."""
import argparse
from collections import Counter
import json
from pathlib import Path
import plistlib
import re
import subprocess

from localization_source_checks import checked_sources

ROOT = Path(__file__).resolve().parents[1]
LANGUAGES = {"ja", "en"}
TABLES = ("Localizable", "InfoPlist")
FORMAT = re.compile(
    r"%%|%(?:(\d+)\$)?(?:#@([A-Za-z0-9_]+)@|[-+ #0']*\d*(?:\.\d+)?"
    r"((?:hh|ll|[hljztLq])?[@diouxXfFeEgGaAcCsSp]))"
)
JAPANESE = re.compile(r"[\u3040-\u30ff\u3400-\u9fff]")
# These keys quote the exact labels in the school workbook. Keep only
# these original strings exempt here; the surrounding English is checked.
WORKBOOK_QUOTATIONS = {
    "「全」の一部または全部を確認してください。%@。": ("全",),
    "「全」の対象クラスを確認し、この行に入力してください。": ("全",),
    "「時間割変更」シートが見つからないか、重複しています。": ("時間割変更",),
    "必要な見出し（学 年・学科・クラス・月日）がないか、見出しが重複しています。": ("学 年", "学科", "クラス", "月日"),
}
ENGLISH_SPELLING = re.compile(r"\b(?:colour\w*|analys(?:e|ed|es|ing|er|ers))\b", re.IGNORECASE)


def read_json(path):
    def entries(pairs):
        output = {}
        for key, value in pairs:
            if key in output:
                raise ValueError(f"{path.name}: repeated JSON key {key!r}")
            output[key] = value
        return output

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=entries)


def signature(value, substitutions=None):
    result = Counter()
    next_argument = 1
    positional = set()
    for match in FORMAT.finditer(value):
        if match[0] == "%%":
            continue
        index, substitution, kind = match.groups()
        positional.add(index is not None)
        if substitution:
            if not substitutions or substitution not in substitutions:
                raise ValueError(f"undefined substitution {substitution!r}")
            rule = substitutions[substitution]
            if index and int(index) != rule["argNum"]:
                raise ValueError(f"incorrect argument position for substitution {substitution!r}")
            result[(rule["argNum"], rule["formatSpecifier"])] += 1
        else:
            result[(int(index) if index else next_argument, kind)] += 1
            next_argument += index is None
    if len(positional) > 1:
        raise ValueError("numbered and unnumbered placeholders are mixed")
    return result


def translated(record):
    if (not isinstance(record, dict) or set(record) != {"stringUnit"}
            or record["stringUnit"].get("state") != "translated"
            or not isinstance(record["stringUnit"].get("value"), str)
            or not record["stringUnit"]["value"].strip()):
        raise ValueError("a nonempty, translated stringUnit is required")
    return record["stringUnit"]["value"]


def plurals(record, language):
    if set(record) != {"variations"} or set(record["variations"]) != {"plural"}:
        raise ValueError("invalid plural form structure")
    forms = record["variations"]["plural"]
    if set(forms) != ({"one", "other"} if language == "en" else {"other"}):
        raise ValueError(f"missing or invalid {language} plural categories")
    results = [translated(form) for form in forms.values()]
    if language == "en" and len(set(results)) != len(results):
        raise ValueError("English singular and plural forms are identical")
    return results


def localization(record, language):
    if "substitutions" in record:
        if set(record) != {"stringUnit", "substitutions"} or not record["substitutions"]:
            raise ValueError("invalid substitution structure")
        substitutions = record["substitutions"]
        for name, rule in substitutions.items():
            if (set(rule) != {"argNum", "formatSpecifier", "variations"}
                    or type(rule["argNum"]) is not int or rule["argNum"] < 1
                    or not isinstance(rule["formatSpecifier"], str)
                    or not re.fullmatch(r"(?:hh|ll|[hljztLq])?[diouxX]", rule["formatSpecifier"])):
                raise ValueError(f"invalid numeric argument for {name!r}")
            variants = plurals({"variations": rule["variations"]}, language)
            if any(signature(value) != {(1, rule["formatSpecifier"]): 1} for value in variants):
                raise ValueError(f"placeholder mismatch in plural substitution {name!r}")
            yield from ((value, None) for value in variants)
        outer = translated({"stringUnit": record["stringUnit"]})
        references = Counter(match[2] for match in FORMAT.finditer(outer) if match[2])
        if references != Counter({name: 1 for name in substitutions}):
            raise ValueError("each plural substitution must occur once in the enclosing format")
        yield outer, signature(outer, substitutions)
    elif "variations" in record:
        for value in plurals(record, language):
            if not any(kind not in ("@", "s", "p") for _, kind in signature(value)):
                raise ValueError("plural form lacks a numeric placeholder")
            yield value, signature(value)
    else:
        value = translated(record)
        yield value, signature(value)


def glossary(path):
    entries = []
    concepts = False
    in_glossary = False
    # Labels quoted from the public site keep its words; None marks them.
    aliases = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line == "## 英語統一用語集":
            in_glossary = True
        if in_glossary and line.startswith("### "):
            concepts = line == "### 同じ概念に使わない語"
            aliases = None if line == "### シラバスの項目" else []
        if in_glossary and line.startswith("| "):
            cells = [cell.strip().strip('`') for cell in line.strip('|').split('|')]
            if len(cells) == 3 and cells[0] not in ("概念", "日本語"):
                entries.append((cells[0], cells[1], re.split(r"[、,] *", cells[2])))
            elif len(cells) == 2 and cells[0] != "日本語":
                entries.append((cells[0], cells[1], aliases))
    return entries


def english_errors(key, value, terms):
    remainder = value
    for quote in WORKBOOK_QUOTATIONS.get(key, ()):
        if remainder.count(quote) != 1:
            yield f"retain exactly one quoted workbook label {quote!r}"
        remainder = remainder.replace(quote, "", 1)
    if JAPANESE.search(remainder):
        yield "English app-owned translation contains Japanese text"
    for word in ENGLISH_SPELLING.findall(value):
        yield f"use American spelling in {word!r}"
    if any(aliases is None and source == key and value == preferred for source, preferred, aliases in terms):
        return
    for source, preferred, aliases in terms:
        if not aliases:
            if source == key and value != preferred:
                yield f"use the standalone glossary label {preferred!r}"
            continue
        if source not in key or re.search(r"\b" + re.escape(preferred) + r"(?:e?s)?\b", value, flags=re.I):
            continue
        for alias in aliases:
            if alias and re.search(r"\b" + re.escape(alias) + r"s?\b", value, flags=re.I):
                yield f"use {preferred!r} for {source!r} instead of {alias!r}"


def check_catalog(path, terms):
    contents = read_json(path)
    if contents.get("sourceLanguage") != "ja" or contents.get("version") != "1.0":
        raise ValueError(f"{path.name}: expected Japanese source language and String Catalog 1.0")
    if not isinstance(contents.get("strings"), dict) or not contents["strings"]:
        raise ValueError(f"{path.name}: empty String Catalog")
    issues = []
    for key, entry in contents["strings"].items():
        try:
            if not entry.get("comment", "").strip():
                raise ValueError("translation context comment is required")
            if set(entry.get("localizations", {})) != LANGUAGES:
                raise ValueError("Japanese and English translations are required")
            if entry.get("extractionState") not in (None, "manual", "extracted"):
                raise ValueError("stale or unknown extraction state")
            source = signature(key) if path.stem == "Localizable" else Counter()
            for language, record in entry["localizations"].items():
                for value, parameters in localization(record, language):
                    if parameters is not None and parameters != source:
                        raise ValueError(f"{language} format arguments {dict(parameters)} differ from {dict(source)}")
                    if language == "en":
                        issues.extend(f"{path.name} [{key!r}]: {problem}" for problem in english_errors(key, value, terms))
        except (KeyError, TypeError, ValueError, AttributeError) as problem:
            issues.append(f"{path.name} [{key!r}]: {problem}")
    return contents["strings"], issues


def read_plist(path):
    try:
        return plistlib.loads(path.read_bytes())
    except plistlib.InvalidFileException:
        return json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", str(path)], timeout=30))


# #252: iPhone (including iPhone Duo) and iPad, every orientation.
APPROVED_ORIENTATIONS = ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]


def check_app(app, catalogs):
    issues = []
    info = read_plist(app / "Info.plist")
    if info.get("CFBundleDevelopmentRegion") != "ja":
        issues.append("Built app development language is not Japanese")
    if info.get("UIDeviceFamily") != [1, 2] or info.get("UISupportedInterfaceOrientations") != APPROVED_ORIENTATIONS:
        issues.append("Built app no longer has the approved iPhone and iPad configuration in every orientation")
    available = {path.stem for path in app.glob("*.lproj") if path.is_dir()} - {"Base"}
    if available != LANGUAGES:
        issues.append(f"Built app has unexpected language resources: {sorted(available)}")
    for language in sorted(LANGUAGES):
        for table, entries in catalogs.items():
            directory = app / f"{language}.lproj"
            normal = directory / f"{table}.strings"
            plural = directory / f"{table}.stringsdict"
            strings = read_plist(normal) if normal.is_file() else {}
            variations = read_plist(plural) if plural.is_file() else {}
            for key, entry in entries.items():
                rule = entry["localizations"][language]
                if "variations" in rule or "substitutions" in rule:
                    compiled = variations.get(key, {})
                    expected = {value for value, _ in localization(rule, language) if "%#@" not in value}
                    variants = {value for item in compiled.values() if isinstance(item, dict)
                                for form, value in item.items() if form in ("one", "other")}
                    if variants != expected:
                        issues.append(f"Built {language}/{table} differs in plural entry {key!r}")
                elif strings.get(key) != rule["stringUnit"]["value"]:
                    # Xcode may omit an untranslated source unit when it equals its native localization key.
                    if not (language == "ja" and table == "Localizable" and key == rule["stringUnit"]["value"] and key not in strings):
                        issues.append(f"Built {language}/{table} differs at {key!r}")
    return issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="repository containing the catalogs and Swift sources")
    parser.add_argument("--app", type=Path, help="verify processed resources in an Apple-built .app")
    args = parser.parse_args()
    terms = glossary(args.root / "docs/localization.md")
    if not terms:
        raise SystemExit("English glossary rules are missing")
    catalogs = {}
    issues = []
    for table in TABLES:
        catalogs[table], failures = check_catalog(args.root / "Takupoke" / f"{table}.xcstrings", terms)
        issues.extend(failures)
    keys = set(catalogs["Localizable"]) | {FORMAT.sub("<arg>", key) for key in catalogs["Localizable"]}
    english = {unit["value"] for entry in catalogs["Localizable"].values()
               if (unit := entry.get("localizations", {}).get("en", {}).get("stringUnit"))}
    if not issues:
        allowlist = read_json(Path(__file__).with_name("localization_source_exclusions.json"))
        issues.extend(checked_sources(args.root / "Takupoke", allowlist, keys, keys | english))
    if not issues and args.app is not None:
        issues.extend(check_app(args.app, catalogs))
    if issues:
        raise SystemExit("\n".join(issues))
    print(f"Verified {sum(map(len, catalogs.values()))} Japanese and English String Catalog entries.")


if __name__ == "__main__":
    main()
