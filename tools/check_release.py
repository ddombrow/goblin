#!/usr/bin/env python3
"""Unpacks a release and uses it as somebody would who has nothing else of goblin's.

    tools/check_release.py dist/goblin-VERSION-SYSTEM.tar.gz
"""
import fcntl, os, pty, select, struct, subprocess, sys, tarfile, tempfile, termios, time


def edit(goblin, path, keys, home):
    """Opens the file, sends each of the keys once goblin is done with the one before, and returns what's in the file."""
    pid, fd = pty.fork()
    if pid == 0:
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))
        os.execve(goblin, [goblin, path], {"HOME": home, "TERM": "xterm-256color", "PATH": "/usr/bin:/bin"})
    seen, end = b"", time.time() + 30
    for key in [b""] + keys + [b":wq\r"]:
        os.write(fd, key)
        quiet = 1.0
        while time.time() < end and select.select([fd], [], [], quiet)[0]:
            # Once goblin is gone this fails on Linux, and on macOS there is nothing.
            try:
                got = os.read(fd, 1 << 16)
            except OSError:
                got = b""
            if not got:
                break
            seen += got
    while not (gone := os.waitpid(pid, os.WNOHANG)[0]) and time.time() < end:
        time.sleep(0.02)
    os.close(fd)
    if not gone:
        os.kill(pid, 9)
        sys.exit(f"goblin didn't quit. It showed: {seen[-2000:]!r}")
    with open(path) as f:
        return f.read()


def main():
    with tempfile.TemporaryDirectory(prefix="goblin release ") as folder:
        with tarfile.open(sys.argv[1]) as t:
            t.extractall(folder, filter="data")
        (name,) = os.listdir(folder)
        home = os.path.join(folder, "home")
        os.mkdir(home)
        # Through a link, as its README says to.
        goblin = os.path.join(home, "goblin")
        os.symlink(os.path.join(folder, name, "goblin"), goblin)
        version = subprocess.check_output([goblin, "--version"], text=True).split()[1]
        if f"goblin-{version}-" not in name:
            sys.exit(f"{name} has goblin {version} in it")
        # One in Heme needs nothing but its text.
        os.makedirs(os.path.join(home, ".config/goblin/plugins"))
        with open(os.path.join(home, ".config/goblin/plugins/hello.heme"), "w") as f:
            f.write('let plugin = [Command { name = "hello", doc = "", gets = Selections, run = fun _ -> [Insert "hello "] }]\n')
        failed = False
        for what, file, text, keys, wanted in [
            ("a plugin", "a.txt", "a 1\n", [b"%", b":shout\r"], "A 1\n"),
            ("another", "b.txt", "7\n", [b"\x01"], "8\n"),
            ("a plugin in Heme", "h.txt", "you\n", [b":hello\r"], "hello you\n"),
            ("a grammar", "c.c", "int f(void) { return a + b; }\n", [b"fa", b";", b"\x1bo", b"d"], "int f(void) { return ; }\n"),
            ("a plugin's syntax", "d.roc", "x = [1, 2]\n", [b"f1", b";", b"mdm"], "x = 1, 2\n"),
        ]:
            path = os.path.join(home, file)
            with open(path, "w") as f:
                f.write(text)
            got = edit(goblin, path, keys, home)
            print(f"{what}: {'works' if got == wanted else f'{got!r} instead of {wanted!r}'}")
            failed |= got != wanted
        sys.exit(failed)


main()
