"""Counts two-way dependencies between Swift source files (docs/modular-monolith-plan.md).

A file depends on another when it names a type declared there. Two files that name each other's
types form a two-way pair. The count may only go down from Tools/deps-baseline and must be zero
once the modules are enforced in phase 7.

Usage, from Native/:
    python3 -I Tools/deps.py            check against the baseline
    python3 -I Tools/deps.py --list     also print every pair and each file's fan-in
    python3 -I Tools/deps.py --update   lower the baseline after removing pairs
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE = ROOT / "Tools" / "deps-baseline"
DECLARATION = re.compile(r"^\s*(?:(?:private|fileprivate|public|internal|final|indirect)\s+)*"
                         r"(?:struct|enum|class|protocol|actor)\s+(\w+)", re.M)


def sources():
    # Shared/ until phase 1, then one folder per module under Sources/.
    files = sorted(ROOT.glob("Shared/*.swift")) + sorted(ROOT.glob("Sources/*/**/*.swift"))
    return {path.relative_to(ROOT).as_posix(): path.read_text(encoding="utf-8") for path in files}


def strip(code):
    code = re.sub(r"/\*.*?\*/", " ", code, flags=re.S)
    code = re.sub(r'"""(?:.|\n)*?"""', '""', code)
    code = re.sub(r'"(?:\\.|[^"\\\n])*"', '""', code)
    return re.sub(r"//[^\n]*", " ", code)


def graph():
    code = {name: strip(text) for name, text in sources().items()}
    owner = {}
    for name, text in code.items():
        for match in DECLARATION.finditer(text):
            owner.setdefault(match.group(1), name)
    edges = {name: set() for name in code}
    for name, text in code.items():
        words = set(re.findall(r"\b[A-Z]\w*\b", text))
        edges[name] = {owner[word] for word in words if word in owner and owner[word] != name}
    return edges


def main():
    edges = graph()
    pairs = sorted({tuple(sorted((a, b))) for a in edges for b in edges[a] if a in edges[b]})
    if "--list" in sys.argv:
        for a, b in pairs:
            print(f"  {a} <-> {b}")
        fan_in = {name: sum(name in targets for targets in edges.values()) for name in edges}
        print("Fan-in:")
        for name, count in sorted(fan_in.items(), key=lambda item: (-item[1], item[0])):
            print(f"  {count:3}  {name}")
    baseline = int(BASELINE.read_text().split()[0])
    if "--update" in sys.argv:
        if len(pairs) > baseline:
            sys.exit(f"Refusing to raise the baseline from {baseline} to {len(pairs)}.")
        BASELINE.write_text(f"{len(pairs)}\n")
        print(f"Baseline set to {len(pairs)}.")
        return
    print(f"{len(pairs)} two-way pairs across {len(edges)} files. Baseline: {baseline}.")
    if len(pairs) > baseline:
        sys.exit(f"FAILED: the two-way count went up from {baseline} to {len(pairs)}. Run with --list to see the pairs.")
    if len(pairs) < baseline:
        print("The count went down. Lower the baseline with --update in the same commit.")


if __name__ == "__main__":
    main()
