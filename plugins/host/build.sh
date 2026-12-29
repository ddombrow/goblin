#!/bin/sh
# Builds goblin's half of a plugin for this system, into ../platform/targets. With that there, `roc build` makes a whole
# plugin by itself. This needs Blood and clang.
set -eu
cd "$(dirname "$0")"
name=$(./target.sh)
targets=../platform/targets
mkdir -p "$targets"
new=$(cd "$(mktemp -d "$targets/new.XXXXXX")" && pwd)
trap 'rm -rf "$new"' EXIT
chmod 755 "$new"
target=
if [ "$(uname -s)" = Linux ]; then
    [ -e ../../.tools/musl/fpic ] || ../../tools/get-musl.sh
    export BLOOD_MUSL_SYSROOT="$(cd ../../.tools/musl && pwd)"
    target="--target $(uname -m)-unknown-linux-musl"
    for f in rcrt1.o crti.o crtn.o libc.a; do cp "$BLOOD_MUSL_SYSROOT/lib/$f" "$new/"; done
    # musl's printf uses numbers that ARM has no instructions for.
    [ "$name" != arm64musl ] || cp "$(clang -print-libgcc-file-name)" "$new/libgcc.a"
fi
../../blood build plugin_host --emit staticlib $target -o "$new/libhost.a"
clang -O2 -fPIC -Wall -Wextra -Werror ${BLOOD_MUSL_SYSROOT:+-nostdinc -isystem "$BLOOD_MUSL_SYSROOT/include"} -c start.c -o "$new/start.o"
rm -rf "$targets/$name"
mv "$new" "$targets/$name"
