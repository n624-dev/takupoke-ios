"""Check literal UI entry points and state comparisons in production Swift."""
from pathlib import Path
import re

# Keep the role list separate from ordinary Swift arguments such as IDs, URLs,
# SF Symbols, format patterns, file extensions, database names and protocol keys.
UI_CALLS = frozenset("""
Text Label Button Toggle Picker Section NavigationLink LabeledContent Menu Link
ProgressView TextField SecureField ContentUnavailableView SectionHeader
navigationTitle accessibilityLabel accessibilityHint accessibilityValue
alert confirmationDialog LoadingRow InlineWarning LocalizedStringKey
LocalizedStringResource NSLocalizedString dataLabel
""".split())
CALL = re.compile(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*(?:([a-z][A-Za-z]*)\s*:\s*)?$")
CONDITIONAL_CALL = re.compile(
    r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(\s*(?:([a-z][A-Za-z]*)\s*:\s*)?"
    r'[^,;{}()\n]*?\?\s*(?:"[^"\n]*"\s*:\s*)?$'
)
RESOURCE_DECLARATION = re.compile(
    r"\b(?:let|var)\s+\w+\s*:\s*(LocalizedStringKey|LocalizedStringResource)\s*=\s*"
    r'(?:[^;{}()]*?\?\s*(?:"[^"\n]*"\s*:\s*)?)?$'
)
NESTED_VERBATIM = re.compile(r"\b(Text|Label|Button|Section|InlineWarning|LoadingRow)\s*\(\s*String\s*\(\s*$")
ASSIGNMENT = re.compile(r"\.(text|title|message|accessibilityLabel|accessibilityHint|accessibilityValue)\s*=\s*$")
STATE_COMPARISON = re.compile(
    r"\b([\w.]*?(?:state|status|label|summary|message|title|display(?:Text|Name)?|localizedDescription))\s*(?:[!=]=)\s*$",
    flags=re.IGNORECASE,
)
REVERSE_STATE_COMPARISON = re.compile(
    r"^\s*(?:[!=]=)\s*[\w.?]*?(?:state|status|label|summary|message|title|display(?:Text|Name)?|localizedDescription)\b",
    flags=re.IGNORECASE,
)
# A full-width space is a Japanese separator whose English form differs (": "), so it still needs a catalog entry.
STRUCTURAL_LABEL = re.compile(r"(?:<arg>|(?!\u3000)[\d\s./:–—−…%·+-])+")
JAPANESE = re.compile(r"[\u3040-\u30ff\u3400-\u9fff]")
STRING_OPEN = re.compile(r'(?P<hash>#{0,8})(?P<quote>"""|")')
CLOSE_CALL = re.compile(r"^\s*\)\s*[!=]=")


def quoted(source, match, nested_literals):
    """Read one literal and replace interpolation expressions with an argument marker."""
    position = match.end()
    closing = match["quote"] + match["hash"]
    escape = "\\" + match["hash"]
    parts = []
    while position < len(source):
        if source.startswith(closing, position):
            return position + len(closing), "".join(parts)
        if source.startswith(escape, position):
            position += len(escape)
            if position < len(source) and source[position] == "(":
                depth = 1
                position += 1
                while position < len(source) and depth:
                    nested = STRING_OPEN.match(source, position)
                    if nested:
                        nested_start = position
                        position, nested_value = quoted(source, nested, nested_literals)
                        nested_literals.append((nested_start, position, nested_value))
                    else:
                        depth += (source[position] == "(") - (source[position] == ")")
                        position += 1
                parts.append("<arg>")
                continue
            if unicode_escape := re.match(r"u\{([0-9A-Fa-f]{1,8})}", source[position:position + 11]):
                parts.append(chr(int(unicode_escape[1], 16)))
                position += len(unicode_escape[0])
                continue
            if position < len(source):
                parts.append({"n": "\n", "r": "\r", "t": "\t", "0": "\0"}.get(source[position], source[position]))
                position += 1
            continue
        parts.append(source[position])
        position += 1
    raise ValueError("unclosed Swift string")


def comments_end(source, position):
    depth = 1
    position += 2
    while position < len(source) and depth:
        if source.startswith("/*", position):
            depth += 1
            position += 2
        elif source.startswith("*/", position):
            depth -= 1
            position += 2
        else:
            position += 1
    return position


def literals(source):
    position = 0
    while position < len(source):
        # Ignore comments, including nested Swift block comments.
        if source.startswith("//", position):
            end = source.find("\n", position)
            position = len(source) if end == -1 else end
        elif source.startswith("/*", position):
            position = comments_end(source, position)
        elif source[position] in '#"' and (match := STRING_OPEN.match(source, position)):
            nested_literals = []
            end, literal = quoted(source, match, nested_literals)
            yield position, end, literal
            yield from sorted(nested_literals)
            position = end
        else:
            position += 1


def known_role(prefix):
    if match := NESTED_VERBATIM.search(prefix):
        return match[1] + ":verbatim"
    if match := (CALL.search(prefix) or CONDITIONAL_CALL.search(prefix)):
        function, argument = match.groups()
        if function in UI_CALLS or (function == "String" and argument == "localized"):
            if argument not in (None, "title", "localized", "verbatim", "label", "placeholder"):
                return None
            return function + (":" + argument if argument else "")
    if match := ASSIGNMENT.search(prefix):
        return "assignment:" + match[1]
    if match := RESOURCE_DECLARATION.search(prefix):
        return match[1]
    return None


def scan_swift(path, keys, localized_states=None):
    """Yield exact (file, role, literal) candidates and their source lines."""
    text = path.read_text(encoding="utf-8")
    localized_states = keys if localized_states is None else localized_states
    for start, end, literal in literals(text):
        line = text.count("\n", 0, start) + 1
        prefix = text[max(0, start - 300):start]
        suffix = text[end:end + 120]
        if (STATE_COMPARISON.search(prefix) or REVERSE_STATE_COMPARISON.match(suffix)) and (
                JAPANESE.search(literal) or literal in localized_states):
            yield (path.name, "state-comparison", literal), line
        if role := known_role(prefix):
            if role in ("String:localized", "LocalizedStringKey", "LocalizedStringResource", "NSLocalizedString") and (
                    re.search(r"[!=]=\s*[\w.]*$", prefix[:prefix.rfind(role.split(':')[0])])
                    or CLOSE_CALL.match(text[end:end + 60])):
                yield (path.name, "localized-state-comparison", literal), line
            if not literal.strip() or STRUCTURAL_LABEL.fullmatch(literal):
                continue
            if role.startswith("assignment") or role.endswith(":verbatim") or literal not in keys:
                yield (path.name, role, literal), line


def checked_sources(folder, allowlist, keys, localized_states=None):
    exceptions = {}
    for entry in allowlist:
        if (set(entry) != {"file", "role", "literal", "kind", "reason"}
                or not Path(entry["file"]).name == entry["file"]
                or entry["kind"] not in ("school", "parser", "diagnostic")
                or not entry["reason"].strip() or not entry["literal"].strip()):
            raise ValueError("Invalid localization exclusion")
        key = (entry["file"], entry["role"], entry["literal"])
        if key in exceptions:
            raise ValueError("Duplicate localization exclusion")
        exceptions[key] = entry
    used = set()
    for path in sorted(folder.glob("*.swift")):
        for identity, line in scan_swift(path, keys, localized_states):
            if identity in exceptions:
                used.add(identity)
            else:
                _, role, value = identity
                yield f"{path.name}:{line}: {role} must use a catalog key or an exact school/parser/diagnostic exclusion: {value!r}"
    for name, role, value in sorted(set(exceptions) - used):
        yield f"{name}: unused localization exclusion for {role} {value!r}"
