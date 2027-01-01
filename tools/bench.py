#!/usr/bin/env python3
"""Times goblin the way you'd feel it: from a key going into a terminal to the last of what it draws.

    ./build.sh && tools/bench.py        and beside Helix, if that's installed
    tools/bench.py --goblin PATH        another build of goblin

Takes about 40 seconds, and fails if goblin is far worse than it was when the limits were set. They
are loose, mostly around ten times what one desktop needed, so going over one means something now takes
time or memory in proportion to the whole file or the square of the cursors, not that the machine is
slow. Run it before and after anything that touches editing, colours or drawing.
"""
import argparse, fcntl, os, pty, select, shutil, signal, statistics, struct, subprocess, sys, tempfile, termios, time

HOME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROWS, COLS = 50, 150


class Editor:
    """An editor in a terminal of its own."""

    def __init__(self, command, path, env):
        self.start = time.perf_counter()
        self.out = b""
        self.answered = 0
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", ROWS, COLS, 0, 0))
            os.execve(command, [command, path], env)

    def read(self, wait):
        if not select.select([self.fd], [], [], wait)[0]:
            return False
        try:
            self.out += os.read(self.fd, 1 << 20)
        except OSError:
            sys.exit("the editor stopped by itself")
        # Both ask what the terminal is, and Helix waits for the answer.
        asked = self.out.count(b"\x1b[c")
        while self.answered < asked:
            os.write(self.fd, b"\x1b[?62;22c")
            self.answered += 1
        return True

    def settle(self, since, quiet):
        """Milliseconds from `since` until the last output before `quiet` seconds without any."""
        last = time.perf_counter()
        while self.read(quiet):
            last = time.perf_counter()
        return (last - since) * 1000

    def opened(self, text):
        while text not in self.out:
            if time.perf_counter() - self.start > 20:
                sys.exit(f"{text} never appeared")
            self.read(1)
        return self.settle(self.start, 0.06)

    def key(self, key, quiet=0.005, most=20):
        self.out, self.answered = b"", 0
        start = time.perf_counter()
        os.write(self.fd, key)
        if not self.read(most):
            sys.exit(f"nothing happened after {key}")
        return self.settle(start, quiet)

    def keys(self, keys, times):
        took = []
        for i in range(times):
            took.append(self.key(keys[i % len(keys)]))
            time.sleep(0.01)
        return took

    def memory(self):
        """In MB."""
        return int(subprocess.check_output(["ps", "-o", "rss=", "-p", str(self.pid)])) / 1024

    def close(self):
        os.kill(self.pid, signal.SIGKILL)
        os.waitpid(self.pid, 0)
        os.close(self.fd)


def c_file(functions, broken):
    """C, and if `broken` with things in it that the parser can't read, as macros often are."""
    out = ["#include <stdio.h>\n\n"]
    for i in range(functions):
        out.append(f"/// Adds {i} to what it is given.\nstatic int add_{i}(int value, const char *name)\n{{\n"
                   f"  for (int k = 0; k < {i % 9 + 1}; k++) {{\n    value += table[k] * {i};\n  }}\n"
                   f"  if (value > {i} && name != NULL) {{\n    printf(\"%s: %d\\n\", name, value);\n  }}\n  return value;\n}}\n\n")
        if broken and i % 3 == 2:
            out.append(f"static void all_{i}(void)\n{{\n  FOR_ALL_THINGS(thing, list) use(thing);\n  int x = = {i};\n}}\n\n")
    return "".join(out)


def middle(took):
    return statistics.median(took)


def measure(command, env, folder):
    """What there is to report, as {name: (value, unit)}."""
    found = {}
    typing = [bytes([c]) for c in b"int x; "]

    def path(name, text):
        # A copy for each run, as an editor may leave things beside the file.
        full = os.path.join(folder, name)
        with open(full, "w") as f:
            f.write(text)
        return full

    def source(what, file):
        opens = []
        for _ in range(5):
            e = Editor(command, file, env)
            opens.append(e.opened(b"stdio"))
            e.close()
        e = Editor(command, file, env)
        e.opened(b"stdio")
        found[f"{what}: open"] = (middle(opens), "ms")
        found[f"{what}: move down"] = (middle(e.keys([b"j"], 60)), "ms")
        found[f"{what}: page down"] = (middle(e.keys([b"\x06", b"\x06", b"\x02"], 12)), "ms")
        e.key(b"o")
        found[f"{what}: type a letter"] = (middle(e.keys(typing, 60)), "ms")
        found[f"{what}: memory"] = (e.memory(), "MB")
        e.close()

    source("small C file", path("small.c", c_file(25, False)))
    source("large C file", path("large.c", c_file(1500, False)))
    source("large C file with errors", path("errors.c", c_file(1500, True)))

    # Coloured by a plugin, which has to start first.
    with open(os.path.join(HOME, "plugins/goblish-syntax.goblish")) as f:
        source("Goblish file", path("a.goblish", "// stdio\n" + f.read()))

    e = Editor(command, path("cursors.txt", "some words on a line\n" * 20000), env)
    e.opened(b"words")
    e.key(b"%", 0.05)
    found["20,000 cursors: make them"] = (e.key(b"\x1bs", 0.05), "ms")
    e.key(b"i", 0.05)
    e.key(b"x", 0.05)
    found["20,000 cursors: type a letter"] = (middle([e.key(b"y", 0.05) for _ in range(12)]), "ms")
    found["20,000 cursors: memory"] = (e.memory(), "MB")
    e.key(b"\x1b", 0.08)
    found["20,000 cursors: undo"] = (e.key(b"u", 0.05), "ms")
    e.close()

    # Each time a search, a change and a move.
    e = Editor(command, path("macro.txt", "some words on a line\n" * 20000), env)
    e.opened(b"words")
    for key in b"Q", b"/", b"words", b"\r", b"c", b"x", b"\x1b", b"Q":
        e.key(key, 0.05)
    e.key(b"1000", 0.05)
    found["macro of 7 keys, 1,000 times"] = (e.key(b"q", 0.3), "ms")
    e.close()

    e = Editor(command, path("huge.txt", "".join(f"line {i} of a big file with some text here\n" for i in range(500000))), env)
    found["24 MB of text: open"] = (e.opened(b"line"), "ms")
    e.key(b"ge", 0.05)
    e.key(b"i", 0.05)
    found["24 MB of text: type a letter"] = (middle(e.keys(typing, 30)), "ms")
    found["24 MB of text: memory"] = (e.memory(), "MB")
    e.key(b"\x1b", 0.08)
    e.key(b"gg", 0.05)
    # At the far end, so all of it is searched.
    e.key(b"/", 0.05)
    e.key(b"line 49999", 0.2)
    found["24 MB of text: search as you type"] = (e.key(b"8", 0.2), "ms")
    e.key(b"\x1b", 0.1)
    # One match near each end, so going to both means searching all of it.
    e.key(b"/", 0.05)
    e.key(b"line (9|499998) of", 0.3)
    e.key(b"\r", 0.2)
    for name, key in ("next", b"n"), ("previous", b"N"):
        found[f"24 MB of text: {name} match, both ways"] = (middle([e.key(key, 0.1) + e.key(key, 0.1) for _ in range(3)]), "ms")
    e.key(b"%", 0.1)
    e.key(b"s", 0.1)
    e.key(b"big fil", 0.5)
    found["24 MB of text: select 500,000 matches"] = (e.key(b"e", 0.5), "ms")
    e.close()
    return found


LIMITS = {
    "small C file: open": 50,
    "small C file: type a letter": 6,
    "small C file: memory": 80,
    "large C file: open": 300,
    "large C file: move down": 6,
    "large C file: type a letter": 8,
    "large C file: memory": 400,
    "large C file with errors: open": 300,
    "large C file with errors: move down": 6,
    "large C file with errors: type a letter": 8,
    "large C file with errors: memory": 80,
    "Goblish file: open": 50,
    "Goblish file: move down": 10,
    "Goblish file: type a letter": 10,
    "Goblish file: memory": 80,
    "20,000 cursors: make them": 200,
    "20,000 cursors: type a letter": 50,
    "20,000 cursors: memory": 200,
    "20,000 cursors: undo": 20,
    "macro of 7 keys, 1,000 times": 1500,
    "24 MB of text: open": 400,
    "24 MB of text: type a letter": 6,
    "24 MB of text: memory": 300,
    "24 MB of text: search as you type": 30,
    "24 MB of text: next match, both ways": 200,
    "24 MB of text: previous match, both ways": 200,
    "24 MB of text: select 500,000 matches": 300,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--goblin", default=os.path.join(HOME, "goblin"), help="the goblin to time")
    goblin = os.path.abspath(parser.parse_args().goblin)
    if not os.access(goblin, os.X_OK):
        sys.exit(f"{goblin} isn't there: run ./build.sh")
    helix = shutil.which("hx") or shutil.which("helix")

    with tempfile.TemporaryDirectory(prefix="goblin-bench-") as folder:
        # Nobody's own settings, and no language servers.
        os.makedirs(os.path.join(folder, "config/helix"))
        with open(os.path.join(folder, "config/helix/config.toml"), "w") as f:
            f.write("[editor.lsp]\nenable = false\n")
        env = dict(os.environ, TERM="xterm-256color", COLORTERM="truecolor", GOBLIN_RUNTIME=os.path.join(HOME, "runtime"),
                   GOBLIN_PLUGINS=os.path.join(HOME, "plugins"))
        for name in ("CONFIG", "CACHE", "STATE", "DATA"):
            env[f"XDG_{name}_HOME"] = os.path.join(folder, name.lower())
        ours = measure(goblin, env, folder)
        theirs = measure(helix, env, folder) if helix else {}

    over = []
    print(f"{'':42}{'goblin':>10}{'limit':>8}{'Helix' if helix else '':>10}")
    for name, (value, unit) in ours.items():
        limit = LIMITS.get(name)
        if limit and value > limit:
            over.append(name)
        other = f"{theirs[name][0]:.1f}" if helix else ""
        print(f"{name:42}{value:>10.1f}{limit or '':>8}{other:>10} {unit}{'  OVER' if name in over else ''}")
    if over:
        sys.exit(f"\nover the limit: {', '.join(over)}")


if __name__ == "__main__":
    main()
