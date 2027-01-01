#!/usr/bin/env python3
"""A language server that knows nothing, to test the client with. `bad` in the text is an error and `TODO` a warning, a
definition is `func NAME`, and hovering says the word. Formatting indents by the braces, takes blanks off the ends of lines
and has one empty line where there were several, but not with UNFINISHED in the text. What it was asked is in --dump with
`.format` after it.

A definition may also be in another file of the project, open or not. What uses a word is wherever it is in those, and what
implements it is each `impl NAME`, as links. It has no declarations. Renaming changes
all of those, but a name has to be a word, and with the name `files` it wants to rename a file too. Names
are those after `func` and `type`, and a `func` with blanks before it is in the `type` above. It says what's wrong in all
files of the project once the first is open.

It offers to mend each `bad` that it's told is at the place, to put a word in capitals everywhere, and for `swap` and `odd`
to run commands, of which it has only some. What a function takes is what's in brackets after `func NAME`, once for each
of those, and the one with as many arguments is the likeliest.

It keeps its own text from the changes it's told, and writes that to --dump, where it has to be what the editor has. Which
files are open is in --dump with `.open` after it, and which were saved in `.saved`.
In the text, CRASH ends it, HANG makes it stop answering, RUBBISH has it say something that isn't a message, and NOISE a lot
of it without an end. Asking where `crash` or `rubbish` is defined does the same as those."""
import argparse, json, os, re, sys, time, urllib.parse

args = argparse.ArgumentParser()
args.add_argument("--utf16", action="store_true", help="count columns as most servers do")
args.add_argument("--full", action="store_true", help="want the whole text at each change")
args.add_argument("--slow", type=float, default=0, help="wait this many seconds before each answer")
args.add_argument("--split", action="store_true", help="write a few bytes at a time")
args.add_argument("--busy", type=int, default=0, help="have each question asked again this many times")
args.add_argument("--markdown", action="store_true", help="hover in Markdown, whatever was asked for")
args.add_argument("--parts", action="store_true", help="hover in several parts, as older servers do")
args.add_argument("--snippets", action="store_true", help="complete with what functions take, if the editor can fill that in")
args.add_argument("--part", action="store_true", help="complete with only what starts with what's typed, and say there's more")
args.add_argument("--format", choices=["lines", "whole", "no"], default="lines", help="format with an edit for each line, one for it all, or not at all")
args.add_argument("--no-part", action="store_true", help="format only whole files")
args.add_argument("--by-file", action="store_true", help="rename with the older of the two shapes")
args.add_argument("--one-link", action="store_true", help="give a single place as a link by itself")
args.add_argument("--flat", action="store_true", help="list names as older servers do, and none without a letter")
args.add_argument("--no-names", action="store_true", help="don't list names")
args.add_argument("--no-actions", action="store_true", help="offer nothing to do")
args.add_argument("--no-rename", action="store_true", help="don't rename")
args.add_argument("--no-argument", choices=["own", "all"], help="say that it's at none of the arguments, for each way to call it or for all")
args.add_argument("--dump", help="write the text there after each change")
o = args.parse_args()
docs, versions, languages = {}, {}, {}
root = "."
left = o.busy
# What came while it waited for an answer.
later = []


def note_open():
    if o.dump:
        with open(o.dump + ".open", "w") as f:
            f.write(" ".join(sorted(os.path.basename(x) + ("" if languages[x] == "go" else ":" + languages[x]) for x in docs)))


def texts(first):
    """All there are, the one asked about first."""
    yield first, docs[first]
    for uri in docs:
        yield uri, docs[uri]
    for name in sorted(os.listdir(root)):
        uri = "file://" + urllib.parse.quote(os.path.join(root, name))
        # What it writes for --dump, and what goblin keeps for recovery, isn't part of the project.
        if uri not in docs and not name.startswith(("dump", ".")) and os.path.isfile(os.path.join(root, name)):
            yield uri, open(os.path.join(root, name), errors="replace").read()


def send(m):
    b = json.dumps(m, ensure_ascii=False).encode()
    b = b"Content-Length: %d\r\n\r\n" % len(b) + b
    step = 7 if o.split else len(b)
    for i in range(0, len(b), step):
        sys.stdout.buffer.write(b[i:i + step])
        sys.stdout.buffer.flush()


def read():
    size = None
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            sys.exit(0)
        if line == b"\r\n":
            return json.loads(sys.stdin.buffer.read(size))
        name, value = line.split(b":")
        if name.lower() == b"content-length":
            size = int(value)


code = "utf-16-le" if o.utf16 else "utf-8"
width = 2 if o.utf16 else 1


def offset(text, p):
    lines = text.split("\n")
    row = lines[p["line"]].encode(code)
    assert p["character"] * width <= len(row), f"{p} is past the end of the line"
    return sum(len(x) + 1 for x in lines[:p["line"]]) + len(row[:p["character"] * width].decode(code))


def place(text, at):
    before = text[:at]
    return {"line": before.count("\n"), "character": len(before[before.rfind("\n") + 1:].encode(code)) // width}


def changed(uri):
    text = docs[uri]
    if o.dump:
        with open(o.dump, "w", newline="") as f:
            f.write(text)
    if "CRASH" in text:
        sys.exit(1)
    if "HANG" in text:
        time.sleep(1000)
    if "RUBBISH" in text:
        sys.stdout.buffer.write(b"Hello: there\r\n\r\n{}")
        sys.stdout.buffer.flush()
        return
    if "NOISE" in text:
        for _ in range(300):
            sys.stdout.buffer.write(b"something for a log\n" * 1000)
        sys.stdout.buffer.flush()
        return
    time.sleep(o.slow)
    found = [{"range": {"start": place(text, m.start()), "end": place(text, m.end())}, "severity": 1 if m[0] == "bad" else 2,
              "message": f"{m[0]} isn't good\nat all"} for m in re.finditer(r"bad|TODO", text)]
    send({"jsonrpc": "2.0", "method": "textDocument/publishDiagnostics", "params": {"uri": uri, "version": versions[uri], "diagnostics": found}})


def names(text):
    """Each `func` and `type`, with what's in it."""
    out = []
    for m in re.finditer(r"^( *)(func|type) (\w+)", text, re.M):
        r = {"start": place(text, m.start(3)), "end": place(text, m.end(3))}
        x = {"name": m[3], "kind": 12 if m[2] == "func" else 23, "range": r, "selectionRange": r, "children": []}
        (out[-1]["children"] if m[1] and out else out).append(x)
    return out


def flat(uri):
    for x in names(docs[uri] if uri in docs else dict(texts(next(iter(docs))))[uri]):
        for y in [x] + x["children"]:
            yield {"name": y["name"], "kind": y["kind"], "location": {"uri": uri, "range": y["range"]}}


def word_at(uri, p):
    text = docs[uri]
    at = offset(text, p)
    return next((m[0] for m in re.finditer(r"\w+", text) if m.start() <= at <= m.end()), "")


def formatted(text, options, first, last):
    """The edits for the lines from `first` to `last`."""
    unit = " " * options["tabSize"] if options["insertSpaces"] else "\t"
    depth, at, out, blank = 0, 0, [], False
    for n, line in enumerate(text.split("\n")):
        bare = line.strip()
        end = at + len(line) + (at + len(line) < len(text))
        depth -= bare.startswith("}")
        new = unit * depth + bare if bare else ""
        depth += bare.endswith("{")
        if first <= n <= last:
            if not bare and blank and end > at + len(line):
                out.append((at, end, ""))
            elif new != line:
                out.append((at, at + len(line), new))
        blank, at = not bare, end
    return out


while True:
    m = later.pop(0) if later else read()
    method, p = m.get("method"), m.get("params")
    if method in ("textDocument/definition", "textDocument/hover") and left:
        # As rust-analyzer does while it's reading the project.
        left -= 1
        send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32801, "message": "content modified"}})
        continue
    if method in ("textDocument/definition", "textDocument/hover"):
        left = o.busy
    if method == "initialize":
        can_fill_in = p["capabilities"]["textDocument"]["completion"]["completionItem"]["snippetSupport"]
        time.sleep(o.slow)
        root = urllib.parse.unquote(p["rootUri"][7:])
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"capabilities": {
            "positionEncoding": "utf-16" if o.utf16 else "utf-8", "completionProvider": {"triggerCharacters": ["."], "resolveProvider": True}, "signatureHelpProvider": {"triggerCharacters": ["(", ","]}, "definitionProvider": True, "documentSymbolProvider": not o.no_names, "workspaceSymbolProvider": {} if not o.no_names else None, "codeActionProvider": not o.no_actions and {"resolveProvider": True}, "executeCommandProvider": {"commands": ["top", "nothing", "refuse", "browse", "tell", "chatty", "late", "slow", "half"]}, "renameProvider": None if o.no_rename else {"prepareProvider": True}, "referencesProvider": {}, "documentHighlightProvider": not o.no_rename, "implementationProvider": True, "declarationProvider": False, "documentFormattingProvider": o.format != "no", "documentRangeFormattingProvider": {} if o.format != "no" and not o.no_part else None, "textDocumentSync": {"openClose": True, "change": 1 if o.full else 2}}}})
    elif method == "initialized":
        # Some servers wait for this before they do anything.
        send({"jsonrpc": "2.0", "id": "a", "method": "workspace/configuration", "params": {"items": [{}, {}]}})
        r = read()
        while r.get("id") != "a":
            later.append(r)
            r = read()
        assert r["result"] == [None, None], r
    elif method == "textDocument/didOpen":
        d = p["textDocument"]
        docs[d["uri"]], versions[d["uri"]], languages[d["uri"]] = d["text"], d["version"], d["languageId"]
        note_open()
        if len(docs) == 1 and versions[d["uri"]] == 1:
            for uri, text in texts(d["uri"]):
                bad = [{"range": {"start": place(text, x.start()), "end": place(text, x.end())}, "message": "bad there"} for x in re.finditer("bad", text)]
                if uri not in docs and bad:
                    send({"jsonrpc": "2.0", "method": "textDocument/publishDiagnostics", "params": {"uri": uri, "diagnostics": bad}})
        changed(d["uri"])
    elif method == "textDocument/didSave" and o.dump:
        with open(o.dump + ".saved", "a") as f:
            f.write(os.path.basename(p["textDocument"]["uri"]) + " ")
    elif method == "textDocument/didClose":
        del docs[p["textDocument"]["uri"]]
        note_open()
    elif method == "textDocument/didChange":
        uri = p["textDocument"]["uri"]
        assert p["textDocument"]["version"] > versions[uri]
        versions[uri] = p["textDocument"]["version"]
        for c in p["contentChanges"]:
            if "range" in c:
                a, z = offset(docs[uri], c["range"]["start"]), offset(docs[uri], c["range"]["end"])
                docs[uri] = docs[uri][:a] + c["text"] + docs[uri][z:]
            else:
                docs[uri] = c["text"]
        changed(uri)
    elif method == "textDocument/definition":
        uri = p["textDocument"]["uri"]
        word = word_at(uri, p["position"])
        if word in ("crash", "rubbish"):
            time.sleep(o.slow)
            if word == "crash":
                sys.exit(1)
            sys.stdout.buffer.write(b"Hello: there\r\n\r\n{}")
            sys.stdout.buffer.flush()
            continue
        found = None
        for other, text in texts(uri) if word else []:
            at = re.search(rf"func ({re.escape(word)})\b", text)
            if at:
                found = [{"uri": other, "range": {"start": place(text, at.start(1)), "end": place(text, at.end(1))}}]
                break
        time.sleep(o.slow)
        send({"jsonrpc": "2.0", "id": m["id"], "result": found})
    elif method == "textDocument/documentSymbol":
        uri = p["textDocument"]["uri"]
        send({"jsonrpc": "2.0", "id": m["id"], "result": list(flat(uri)) if o.flat else names(docs[uri])})
    elif method == "workspace/symbol":
        time.sleep(o.slow)
        if p["query"] == "crash":
            sys.exit(1)
        found = [x for u in dict(texts(next(iter(docs)))) for x in flat(u) if p["query"] in x["name"] and (p["query"] or not o.flat)]
        send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -1, "message": "no"}} if p["query"] == "fail" else {"jsonrpc": "2.0", "id": m["id"], "result": found})
    elif method == "textDocument/signatureHelp":
        uri = p["textDocument"]["uri"]
        before = docs[uri][:offset(docs[uri], p["position"])].split("\n")[-1]
        call, ways = re.search(r"(?<!func )\b(\w+)\(([^()]*)$", before), []
        for _, text in dict(texts(uri)).items() if call else []:
            for at in re.finditer(rf"func {call[1]}\(([^()]*)\)", text):
                params, start, out = at[1].split(", "), len(f"func {call[1]}("), []
                for x in params:
                    units = [len(at[0][:k].encode("utf-16-le")) // 2 for k in (start, start + len(x))]
                    out.append({"label": units if o.utf16 else x})
                    start += len(x) + 2
                ways.append({**({"activeParameter": None} if o.no_argument == "own" else {}), "label": at[0], "parameters": out, "documentation": {"kind": "plaintext", "value": f"Does {call[1]}."}})
        time.sleep(o.slow)
        nth = call[2].count(",") if call else 0
        fits = [n for n, x in enumerate(ways) if len(x["parameters"]) > nth]
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"signatures": ways, "activeSignature": fits[0] if fits else 0, "activeParameter": None if o.no_argument == "all" else 0 if o.no_argument else nth} if ways else None})
    elif method == "textDocument/codeAction":
        uri, r = p["textDocument"]["uri"], p["range"]
        word, out = word_at(uri, r["start"]), []
        assert offset(docs[uri], r["start"]) <= offset(docs[uri], r["end"])
        if word:
            caps = [(u, [{"range": {"start": place(t, x.start()), "end": place(t, x.end())}, "newText": word.upper()} for x in re.finditer(rf"\b{word}\b", t)]) for u, t in dict(texts(uri)).items()]
            out.append({"title": f"Put {word} in capitals", "kind": "refactor.rewrite", "edit": {"changes": {u: x for u, x in caps if x}}})
            out.append({"title": "Not now", "kind": "quickfix", "disabled": {"reason": "no"}})
        if word == "swap":
            out.append({"title": "Put a line on top", "command": "top", "arguments": [uri]})
            out.append({"title": "Do nothing", "kind": "source.x", "command": {"title": "", "command": "nothing"}})
            out.append({"title": "Refuse", "kind": "source.x", "command": {"title": "", "command": "refuse"}})
            out.append({"title": "Browse it", "kind": "source.x", "command": {"title": "", "command": "browse"}})
            out.append({"title": "Tell me", "kind": "source.x", "command": {"title": "", "command": "tell"}})
            out.append({"title": "Something else", "kind": "source.x", "command": {"title": "", "command": "editor.thing"}})
            out.append({"title": "Make a file", "kind": "source.x", "edit": {"documentChanges": [{"kind": "create", "uri": uri + "x"}]}})
        for x in ("chatty", "late", "slow", "half") if word == "more" else ():
            out.append({"title": "Try " + x, "command": x, "arguments": [uri]})
        for d in p["context"]["diagnostics"]:
            if d["message"].startswith("bad"):
                out.append({"title": "Mend it", "kind": "quickfix", "diagnostics": [d], "data": {"uri": uri, "range": d["range"]}})
        time.sleep(o.slow)
        send({"jsonrpc": "2.0", "id": m["id"], "result": out or None})
    elif method == "codeAction/resolve":
        time.sleep(o.slow)
        d = p["data"]
        send({"jsonrpc": "2.0", "id": m["id"], "result": {**p, "edit": {"documentChanges": [{"textDocument": {"uri": d["uri"], "version": versions[d["uri"]]}, "edits": [{"range": d["range"], "newText": "good"}]}]}}})
    elif method == "workspace/executeCommand":
        if p["command"] == "refuse":
            send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32801, "message": "it won't"}})
            continue
        if p["command"] == "browse":
            send({"jsonrpc": "2.0", "id": "b", "method": "window/showDocument", "params": {"uri": "http://localhost/x", "external": True}})
            r = read()
            while r.get("id") != "b":
                later.append(r)
                r = read()
            assert r["result"] == {"success": False}, r
        if p["command"] == "tell":
            send({"jsonrpc": "2.0", "method": "window/showMessage", "params": {"type": 3, "message": "it's fine"}})
        if p["command"] in ("chatty", "late", "slow", "half"):
            # It says something first, replies too early, takes its time, or fails after the change.
            zero = {"line": 0, "character": 0}
            if p["command"] == "chatty":
                send({"jsonrpc": "2.0", "method": "window/showMessage", "params": {"type": 3, "message": "Organizing imports"}})
            if p["command"] == "late":
                send({"jsonrpc": "2.0", "id": m["id"], "result": None})
            if p["command"] == "slow":
                time.sleep(0.5)
            send({"jsonrpc": "2.0", "id": "x", "method": "workspace/applyEdit", "params": {"edit": {"changes": {p["arguments"][0]: [{"range": {"start": zero, "end": zero}, "newText": "top\n"}]}}}})
            r = read()
            while r.get("id") != "x":
                later.append(r)
                r = read()
            assert r["result"]["applied"] is (p["command"] in ("chatty", "half")), r
            if p["command"] == "half":
                send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -1, "message": "only half of it"}})
            elif p["command"] != "late":
                send({"jsonrpc": "2.0", "id": m["id"], "result": None})
            continue
        if p["command"] == "top":
            zero = {"line": 0, "character": 0}
            # The second time nobody has asked for it any more.
            for n, done in enumerate([True, False]):
                send({"jsonrpc": "2.0", "id": f"e{n}", "method": "workspace/applyEdit", "params": {"edit": {"changes": {p["arguments"][0]: [{"range": {"start": zero, "end": zero}, "newText": "top\n"}]}}}})
                r = read()
                while r.get("id") != f"e{n}":
                    later.append(r)
                    r = read()
                assert r["result"]["applied"] is done, r
        send({"jsonrpc": "2.0", "id": m["id"], "result": None})
    elif method == "textDocument/rename":
        uri, name = p["textDocument"]["uri"], p["newName"]
        word, by_file = re.escape(word_at(uri, p["position"])), {}
        for other, text in texts(uri) if word else []:
            edits = [{"range": {"start": place(text, x.start()), "end": place(text, x.end())}, "newText": name} for x in re.finditer(rf"\b{word}\b", text)]
            if edits:
                by_file[other] = edits
        time.sleep(o.slow)
        if not re.fullmatch(r"\w+", name):
            send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32602, "message": f"{name} isn't a name"}})
            continue
        changes = [{"textDocument": {"uri": u, "version": versions.get(u)}, "edits": x} for u, x in by_file.items()]
        if name == "files":
            changes.append({"kind": "rename", "oldUri": uri, "newUri": uri + "x"})
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"documentChanges": [], "changes": by_file} if o.by_file else {"documentChanges": changes}})
    elif method in ("textDocument/references", "textDocument/implementation"):
        uri = p["textDocument"]["uri"]
        word, found = re.escape(word_at(uri, p["position"])), {}
        before = "impl " if method.endswith("implementation") else ""
        assert before or p["context"] == {"includeDeclaration": True}
        for other, text in texts(uri) if word else []:
            for at in re.finditer(rf"{before}\b({word})\b", text):
                found[other, at.start(1)] = {"start": place(text, at.start(1)), "end": place(text, at.end(1))}
        places = [{"targetUri": u, "targetRange": r, "targetSelectionRange": r} if before or o.one_link else {"uri": u, "range": r} for (u, _), r in found.items()]
        send({"jsonrpc": "2.0", "id": m["id"], "result": places[0] if o.one_link and len(places) == 1 else places})
    elif method == "textDocument/documentHighlight":
        uri = p["textDocument"]["uri"]
        word, text = re.escape(word_at(uri, p["position"])), docs[uri]
        # In no order.
        send({"jsonrpc": "2.0", "id": m["id"], "result": [{"range": {"start": place(text, x.start()), "end": place(text, x.end())}, "kind": 2} for x in re.finditer(rf"\b{word}\b", text)][::-1] if word else None})
    elif method == "textDocument/hover":
        said = "word: " + word_at(p["textDocument"]["uri"], p["position"])
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"contents": [{"language": "go", "value": "  " + said}, "", "and more"] if o.parts else {"kind": "markdown", "value": f"\n```go\n{said}\n```\n\n\nand more"} if o.markdown else {"kind": "plaintext", "value": said}}})
    elif method in ("textDocument/formatting", "textDocument/rangeFormatting"):
        text, part = docs[p["textDocument"]["uri"]], p.get("range")
        if o.dump:
            with open(o.dump + ".format", "a") as f:
                f.write("%d%s%s " % (p["options"]["tabSize"], "s" if p["options"]["insertSpaces"] else "t", ":%d-%d" % (offset(text, part["start"]), offset(text, part["end"])) if part else ""))
        time.sleep(o.slow)
        if "UNFINISHED" in text:
            send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32603, "message": "it isn't\nfinished"}})
            continue
        edits = formatted(text, p["options"], *(part["start"]["line"], part["end"]["line"] - (part["end"]["character"] == 0)) if part else (0, 1 << 30))
        if o.format == "whole" and edits:
            new = text
            for a, z, t in edits[::-1]:
                new = new[:a] + t + new[z:]
            edits = [(0, len(text), new)]
        send({"jsonrpc": "2.0", "id": m["id"], "result": [{"range": {"start": place(text, a), "end": place(text, z)}, "newText": t} for a, z, t in edits[::-1]] or None})
    elif method == "textDocument/completion":
        uri, at = p["textDocument"]["uri"], p["position"]
        text = docs[uri]
        end = offset(text, at)
        start = end - len(re.search(r"\w*$", text[:end])[0])
        typed = text[start:end]
        names = ["field", "other_field"] if text[:start].endswith(".") else re.findall(r"func (\w+)", text) + ["far_away"]
        assert (p["context"].get("triggerCharacter") == ".") == (p["context"]["triggerKind"] == 2)
        where = {"start": place(text, start), "end": at}
        items = [{"label": n + "()", "kind": 3, "filterText": n, "sortText": "%04d" % i, "textEdit": {"range": where, "newText": n}, "data": n}
                 for i, n in enumerate(names) if n.startswith(typed) or not o.part]
        if o.snippets and can_fill_in:
            for i in items:
                i["insertTextFormat"] = 2
                i["textEdit"]["newText"] += "(${1:a}, ${2:b})$0"
        if o.snippets and "raw".startswith(typed):
            # What kind of thing it is says nothing about how it's written.
            items += [{"label": n, "kind": 15, "sortText": "9", "insertText": "${%s}" % n, "data": n, **more} for n, more in (("raw_a", {}), ("raw_b", {"insertTextFormat": 1}))]
        time.sleep(o.slow)
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"isIncomplete": o.part, "items": items[::-1]}})
    elif method == "completionItem/resolve":
        # What's far away has to be imported.
        time.sleep(o.slow)
        top = {"line": 0, "character": 0}
        more = [{"range": {"start": top, "end": top}, "newText": "use far\n"}] if p["data"] == "far_away" else []
        send({"jsonrpc": "2.0", "id": m["id"], "result": {**p, "detail": "func " + p["data"], "documentation": "Does it.", "additionalTextEdits": more}})
    elif "id" in m and method:
        send({"jsonrpc": "2.0", "id": m["id"], "error": {"code": -32601, "message": "no"}})
