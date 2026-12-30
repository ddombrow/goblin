#!/bin/sh
# Builds goblin's half of an extension for this system, into ../platform/targets. With that there, `roc build` makes a whole
# extension by itself. This needs Blood and clang.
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
    ../../tools/get-musl.sh
    export BLOOD_MUSL_SYSROOT="$(cd ../../.tools/musl && pwd)"
    target="--target $(uname -m)-unknown-linux-musl"
    for f in rcrt1.o crti.o crtn.o libc.a; do cp "$BLOOD_MUSL_SYSROOT/lib/$f" "$new/"; done
    if [ "$name" = arm64musl ]; then
        # musl's printf uses numbers that ARM has no instructions for.
        cp "$(clang -print-libgcc-file-name)" "$new/libgcc.a"
        chmod u+w "$new/libgcc.a"
        # C's decimal numbers, which nothing here uses, are most of it on some systems. Roc takes packages of up to 10 MB.
        decimal=$(ar t "$new/libgcc.a" | grep bid || true)
        [ -z "$decimal" ] || ar d "$new/libgcc.a" $decimal
    fi
fi
../../blood build extension_host --emit staticlib $target -o "$new/libhost.a"
clang -O2 -fPIC -Wall -Wextra -Werror ${BLOOD_MUSL_SYSROOT:+-nostdinc -isystem "$BLOOD_MUSL_SYSROOT/include"} -c start.c -o "$new/start.o"
rm -rf "$targets/$name"
mv "$new" "$targets/$name"
