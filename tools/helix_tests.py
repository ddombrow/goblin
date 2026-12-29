#!/usr/bin/env python3
"""Turns Helix's integration tests into Blood tests.

    python3 tools/helix_tests.py ../helix > src/helix_tests.blood

Each Helix case is a text with its selections marked, some keys, and the text that should result.
SKIP marks the ones that need something goblin doesn't have yet, so they stay visible.
"""
import re, sys, os, json

root = sys.argv[1]
base = os.path.join(root, "helix-term/tests/test")
FILES = ["movement.rs", "commands.rs", "commands/insert.rs", "commands/movement.rs",
         "commands/reverse_selection_contents.rs", "commands/rotate_selection_contents.rs"]
# Cases whose keys match need a feature that isn't here yet.
SKIP = [
    (r"<C-c>$", "needs a plugin"),
    (r"^:lang \w+<ret>J$", "needs comments to go on"),
    (r"^:(?!indent|lang)", "needs that typed command"),
    (r"^[|!]|^<A-!>", "needs shell commands"),
]

# And those where the keys don't tell, by where they are.
SKIP_AT = {
    "commands.rs:590": "needs to know what ends a block",
    "commands/insert.rs:190": "needs comments to go on",
    "commands/insert.rs:206": "needs comments to go on",
    "commands/insert.rs:220": "needs comments to go on",
    "commands/insert.rs:250": "needs comments to go on",
    "commands/insert.rs:438": "needs comments to go on",
    "commands/insert.rs:498": "needs comments to go on",
    "commands/insert.rs:515": "needs comments to go on",
    "commands/insert.rs:540": "needs comments to go on",
    "commands/insert.rs:563": "needs comments to go on",
}

def unescape(s):
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c != "\\": out.append(c); i += 1; continue
        n = s[i + 1]; i += 2
        if n == "\n":
            while i < len(s) and s[i] in " \t\n": i += 1
        elif n == "u":
            e = s.index("}", i); out.append(chr(int(s[i + 1:e], 16))); i = e + 1
        elif n == "x": out.append(chr(int(s[i:i + 2], 16))); i += 2
        else: out.append({"n": "\n", "t": "\t", "r": "\r", "0": "\0"}.get(n, n))
    return "".join(out)

def dedent(s):
    """What Rust's indoc! does. It works on the literal as written, before escapes."""
    first, *rest = s.split("\n")
    ind = [len(l) - len(l.lstrip(" \t")) for l in rest if l.strip(" \t")]
    n = min(ind) if ind else 0
    rest = [l[n:] for l in rest]
    return "\n".join(rest if first.strip(" \t") == "" and rest else [first] + rest)

TOK = re.compile(r'\s+|//[^\n]*|(?P<indoc>(?:indoc::)?indoc!\s*[\{\(])|(?P<raw>r(?P<h>#*)"(?P<rb>.*?)"(?P=h))|(?P<s>"(?P<b>(?:[^"\\]|\\.)*)")|(?P<o>.)', re.S)

def triples(src):
    for m in re.finditer(r'\btest\(\(', src):
        if "//" in src[src.rfind("\n", 0, m.start()) + 1:m.start()]: continue
        i, out, ind = m.end(), [], False
        while len(out) < 3:
            t = TOK.match(src, i); i = t.end()
            if t.group("indoc"): ind = True
            elif t.group("raw") or t.group("s"):
                s = t.group("rb") if t.group("raw") else t.group("b")
                if ind: s = dedent(s)
                out.append(s if t.group("raw") else unescape(s)); ind = False
            elif t.group("o") and t.group("o") not in ",}).": break
            elif t.group("o") == ".": break
        if len(out) == 3: yield src.count("\n", 0, m.start()) + 1, out

def lit(s):
    q = "".join({"\\": "\\\\", '"': '\\"', "\n": "\\n", "\t": "\\t", "\r": "\\r", "$": "$$"}.get(c, c if " " <= c < "\x7f" else "\\u{%x}" % ord(c)) for c in s)
    return '"' + q + '"'

print("// Generated from Helix's tests by tools/helix_tests.py. Licensed under the MPL-2.0, like them.\nnamespace goblin\n")
for f in FILES:
    src = open(os.path.join(base, f)).read()
    for line, (a, keys, b) in triples(src):
        name = f"{f}:{line}"
        why = SKIP_AT.get(name) or next((w for pat, w in SKIP if re.search(pat, keys)), None)
        if why: print(f"@skip({lit(why)})")
        print(f'test "helix {name} {lit(keys)[1:-1]}" {{ helix_case({lit(a)}, {lit(keys)}, {lit(b)}) }}')
