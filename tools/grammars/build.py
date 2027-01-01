#!/usr/bin/env python3
"""Fetches the grammars in grammars.txt and converts them to runtime/grammars/NAME.bstb.

    tools/grammars/build.py [NAME...]
    tools/grammars/build.py --objects [NAME...]     only NAME.objects.scm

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

def fetch(name, repo, rev, folder):
    """The folder with a grammar's source. It's fetched if it isn't there yet, or is of another commit."""
    top = os.path.join(cache, name)
    src = os.path.join(top, folder)
    have = subprocess.run(["git", "-C", top, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip() if os.path.exists(os.path.join(top, ".git")) else ""
    if have != rev:
        os.makedirs(top, exist_ok=True)
        for cmd in (["init", "-q"], ["fetch", "-q", "--depth", "1", repo, rev], ["checkout", "-q", "-f", "FETCH_HEAD"]):
            subprocess.run(["git", "-C", top, *cmd], check=True)
    return src

def build(name, src):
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
        if os.path.exists(os.path.join(src, "src/scanner.cc")): files += [os.path.join(src, "src/scanner.cc"), "-lstdc++"]
        old = "abi_version" not in open(os.path.join(src, "src/tree_sitter/parser.h")).read()
        subprocess.run([os.environ.get("CC", "clang"), "-O1", "-w", f"-DGRAMMAR={symbol}", *(["-DOLD_HEADER"] if old else []), *(["-DABI_13"] if "#define LANGUAGE_VERSION 13" in source else []), "-I", tmp, "-I", os.path.join(src, "src"), *files, "-o", exe], check=True)
        subprocess.run([exe, name, os.path.join(out, name + ".bstb")], check=True)
    with open(os.path.join(cache, name, "LICENSE")) as f, open(os.path.join(out, name + ".LICENSE"), "w") as g: g.write(f.read())

def query(name, helix, kind="highlights"):
    """One of Helix's queries, with the ones it inherits put in place."""
    # There, `markdown_inline` is the grammar's name and `markdown.inline` the language's.
    path = os.path.join(helix, "runtime/queries", name.replace("markdown_", "markdown."), kind + ".scm")
    text = open(path).read() if os.path.exists(path) else ""
    return re.sub(r"^;+\s*inherits\s*:?\s*([a-z_,()-]+)\s*$", lambda m: "\n".join(query(n, helix, kind) for n in m.group(1).split(",")), text, flags=re.M)

def found(name, helix, kind, repo, src):
    """Helix's query, or else the grammar's own, with where it's from. Nothing if neither has one."""
    theirs = query(name, helix, kind)
    if theirs: return "; From Helix's runtime/queries. Licensed under the MPL-2.0.\n" + theirs
    own = os.path.join(src, "queries", kind + ".scm")
    return f"; From {repo}. See {name}.LICENSE.\n" + open(own).read() if os.path.exists(own) else ""

def objects(name, helix, repo, src):
    """What functions, strings and the like are: the query for that, and then goblin's own NAME.objects.scm."""
    theirs = found(name, helix, "textobjects", repo, src)
    text = theirs + "\n" if theirs else ""
    text += "; goblin's own, from tools/grammars. `@text` is where brackets aren't code, and `@code` where they are again.\n"
    with open(os.path.join(out, name + ".objects.scm"), "w") as f: f.write(text + open(os.path.join(here, name + ".objects.scm")).read())

os.makedirs(out, exist_ok=True)
helix = os.environ.get("HELIX") or os.path.join(here, "../../../helix")
names = sys.argv[1:]
only_objects = "--objects" in names
if only_objects: names.remove("--objects")
for line in open(os.path.join(here, "grammars.txt")):
    if line.strip() and not line.startswith("#"):
        name, repo, rev, folder = (line.split() + [""])[:4]
        if names and name not in names: continue
        src = fetch(name, repo, rev, folder)
        objects(name, helix, repo, src)
        if only_objects: continue
        build(name, src)
        with open(os.path.join(out, name + ".scm"), "w") as f: f.write(found(name, helix, "highlights", repo, src))
        nested = query(name, helix, "injections")
        if nested:
            with open(os.path.join(out, name + ".injections.scm"), "w") as f: f.write("; From Helix's runtime/queries. Licensed under the MPL-2.0.\n" + nested)
