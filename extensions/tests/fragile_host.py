#!/usr/bin/env python3
"""The plugin host, for src/roc_plugins_tests.blood, but it goes as soon as it's given something with KILLS THE HOST in it."""
import os
import struct
import subprocess
import sys

goblin = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../goblin")
host = subprocess.Popen([goblin, *sys.argv[1:]], stdin=subprocess.PIPE, stdout=subprocess.PIPE)


def carry(source, to):
    size = source.read(4)
    if len(size) < 4:
        return False
    body = source.read(struct.unpack("<I", size)[0])
    if b"KILLS THE HOST" in body:
        return False
    to.write(size + body)
    to.flush()
    return True


while carry(sys.stdin.buffer, host.stdin) and carry(host.stdout, sys.stdout.buffer):
    pass
host.kill()
