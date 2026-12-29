#!/bin/sh
# Checks that goblin keeps a plugin to itself, with a program that tries to get out (confined.c).
set -eu
cd "$(dirname "$0")"
# Under here and not in /tmp, which may be a place with rules of its own.
mkdir -p build
tmp=$(cd "$(mktemp -d build/confined.XXXXXX)" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
if [ "$(uname -s)" = Linux ]; then
    # Without the system's libraries, as plugins are.
    [ -e ../.tools/musl/lib/libc.a ] || ../tools/get-musl.sh
    musl=../.tools/musl
    clang -w -static -nostdlib -nostdinc -isystem $musl/include -o "$tmp/plugin" $musl/lib/crt1.o $musl/lib/crti.o confined.c \
        $musl/lib/libc.a "$(clang -print-libgcc-file-name)" $musl/lib/crtn.o
else
    clang -w -o "$tmp/plugin" confined.c
fi
echo secret > "$tmp/plugin.secret"
export GOBLIN_TEST=secret
# Through a pipe, as goblin does it: a plugin can't write to files, even one that's open.
../goblin --confine "$tmp/plugin" run 2>&1 < /dev/null 3< "$tmp/plugin.secret" | cat > "$tmp/out"
# Without being confined most of it works, or the test wouldn't mean anything.
"$tmp/plugin" run > "$tmp/free" 2>&1 < /dev/null 3< "$tmp/plugin.secret" || true
failed=0
if grep ALLOWED "$tmp/out" >&2; then echo "a plugin can do that" >&2; failed=1; fi
grep -q "^become another program: " "$tmp/out" || { echo "it didn't get to the end:" >&2; cat "$tmp/out" >&2; failed=1; }
[ "$(grep -c ALLOWED "$tmp/free")" -ge 8 ] || { echo "too little of it works without being confined:" >&2; cat "$tmp/free" >&2; failed=1; }
# These end it, so it says nothing, but only where there are such calls.
if [ "$(uname -sm)" = "Linux x86_64" ]; then
    for what in x32 32-bit; do
        [ -n "$("$tmp/plugin" $what)" ] || { echo "the $what test says nothing without being confined" >&2; failed=1; }
        [ -z "$(../goblin --confine "$tmp/plugin" $what 2>/dev/null)" ] || { echo "a plugin lives after $what calls" >&2; failed=1; }
    done
fi
# One that needs the system's libraries can't have them, and goblin says so.
if [ "$(uname -s)" = Linux ]; then
    echo 'int main(void) { return 0; }' > "$tmp/shared.c"
    clang -o "$tmp/shared" "$tmp/shared.c"
    ../goblin --confine "$tmp/shared" run 2>&1 | grep -q "linked statically" || { echo "a plugin with libraries isn't explained" >&2; failed=1; }
fi
# Lower limits than goblin's own are fine, and stay. Only Linux has one for memory.
if [ "$(uname -s)" = Linux ]; then memory=400000; else memory=unlimited; fi
(ulimit -t 5; [ $memory = unlimited ] || ulimit -v $memory; ../goblin --confine "$tmp/plugin" run 2>&1 < /dev/null | grep -q "^become another program: ") ||
    { echo "lower limits stop plugins" >&2; failed=1; }
[ $failed = 0 ] && echo "A plugin can't do any of the $(grep -c : "$tmp/out") things it tried."
exit $failed
