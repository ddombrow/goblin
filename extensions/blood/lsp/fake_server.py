#!/usr/bin/env python3
"""A language server that knows nothing, to test the client with. `bad` in the text is an error and `TODO` a warning, a
definition is `func NAME`, and hovering says the word.

A definition may also be in another file of the project, open or not.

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
args.add_argument("--part", action="store_true", help="complete with only what starts with what's typed, and say there's more")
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
        if uri not in docs and os.path.isfile(os.path.join(root, name)):
            yield uri, open(os.path.join(root, name)).read()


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


def word_at(uri, p):
    text = docs[uri]
    at = offset(text, p)
    return next((m[0] for m in re.finditer(r"\w+", text) if m.start() <= at <= m.end()), "")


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
        time.sleep(o.slow)
        root = urllib.parse.unquote(p["rootUri"][7:])
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"capabilities": {
            "positionEncoding": "utf-16" if o.utf16 else "utf-8", "completionProvider": {"triggerCharacters": ["."], "resolveProvider": True}, "textDocumentSync": {"openClose": True, "change": 1 if o.full else 2}}}})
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
    elif method == "textDocument/hover":
        said = "word: " + word_at(p["textDocument"]["uri"], p["position"])
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"contents": [{"language": "go", "value": "  " + said}, "", "and more"] if o.parts else {"kind": "markdown", "value": f"\n```go\n{said}\n```\n\n\nand more"} if o.markdown else {"kind": "plaintext", "value": said}}})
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
