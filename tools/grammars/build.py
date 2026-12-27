#!/usr/bin/env python3
"""Fetches the grammars in grammars.txt and converts them to runtime/grammars/NAME.bstb.

    tools/grammars/build.py [NAME...]

Needs git, clang (or $CC), and Helix's source at ../helix (or $HELIX). A grammar whose repository leaves out the
generated parser also needs tree-sitter's command (or $TREE_SITTER). Only goblin's developers run this; the results
are checked in.
"""
import os, re, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
out = os.path.join(here, "../../runtime/grammars")
cache = os.environ.get("GRAMMAR_CACHE") or os.path.join(here, "../../.cache/grammars")

def breaks(source):
    """Every number past ASCII in the lexer, and its neighbours: nothing changes between them."""
    a = min(i for i in (source.find("static const TSCharacterRange"), source.find("static bool ts_lex(")) if i >= 0)
    lexer = source[a:source.index("ts_lex_modes[", a)]
    seen = {128, 0x10FFFF}
    for n in re.findall(r"\b(0x[0-9a-fA-F]+|\d+)\b", lexer):
        for v in (int(n, 0) - 1, int(n, 0), int(n, 0) + 1):
            if 128 <= v <= 0x10FFFF: seen.add(v)
    return sorted(seen)

def build(name, repo, rev, folder):
    top = os.path.join(cache, name)
    src = os.path.join(top, folder)
    if not os.path.exists(os.path.join(src, "src")):
        os.makedirs(top, exist_ok=True)
        for cmd in (["init", "-q"], ["fetch", "-q", "--depth", "1", repo, rev], ["checkout", "-q", "FETCH_HEAD"]):
            subprocess.run(["git", "-C", top, *cmd], check=True)
    if not os.path.exists(os.path.join(src, "src/parser.c")):
        subprocess.run([os.environ.get("TREE_SITTER", "tree-sitter"), "generate", "--abi", "15"], cwd=src, check=True)
    source = open(os.path.join(src, "src/parser.c")).read()
    symbol = re.search(r"const TSLanguage \*(tree_sitter_\w+)\(void\)", source).group(1)
    with tempfile.TemporaryDirectory() as tmp:
        with open(os.path.join(tmp, "breaks.h"), "w") as f:
            f.write("static const int32_t BREAKS[] = {" + ",".join(map(str, breaks(source))) + "};\n")
        exe = os.path.join(tmp, "bstb")
        files = [os.path.join(here, "bstb.c")]
        if os.path.exists(os.path.join(src, "src/scanner.c")): files.append(os.path.join(src, "src/scanner.c"))
        old = "abi_version" not in open(os.path.join(src, "src/tree_sitter/parser.h")).read()
        subprocess.run([os.environ.get("CC", "clang"), "-O1", "-w", f"-DGRAMMAR={symbol}", *(["-DOLD_HEADER"] if old else []), "-I", tmp, "-I", os.path.join(src, "src"), *files, "-o", exe], check=True)
        subprocess.run([exe, name, os.path.join(out, name + ".bstb")], check=True)
    with open(os.path.join(top, "LICENSE")) as f, open(os.path.join(out, name + ".LICENSE"), "w") as g: g.write(f.read())

def query(name, helix):
    """One of Helix's highlight queries, with the ones it inherits put in place."""
    text = open(os.path.join(helix, "runtime/queries", name, "highlights.scm")).read()
    return re.sub(r"^;+\s*inherits\s*:?\s*([a-z_,()-]+)\s*$", lambda m: "\n".join(query(n, helix) for n in m.group(1).split(",")), text, flags=re.M)

os.makedirs(out, exist_ok=True)
helix = os.environ.get("HELIX") or os.path.join(here, "../../../helix")
for line in open(os.path.join(here, "grammars.txt")):
    if line.strip() and not line.startswith("#"):
        name, repo, rev, folder = (line.split() + [""])[:4]
        if len(sys.argv) < 2 or name in sys.argv[1:]:
            build(name, repo, rev, folder)
            own = os.path.join(cache, name, folder, "queries/highlights.scm")
            if os.path.exists(os.path.join(helix, "runtime/queries", name)):
                text = "; From Helix's runtime/queries. Licensed under the MPL-2.0.\n" + query(name, helix)
            else:
                text = f"; From {repo}. See {name}.LICENSE.\n" + open(own).read()
            with open(os.path.join(out, name + ".scm"), "w") as f: f.write(text)
