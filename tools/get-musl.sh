#!/bin/sh
# Downloads musl, a small C library, and builds it into .tools/musl (10 seconds or so). Extensions on Linux are linked with it,
# so that they need nothing from the system: goblin doesn't let them open any files, not even libraries. Roc makes programs
# that can be loaded anywhere in memory, hence -fPIC.
set -eu
cd "$(dirname "$0")/.."
version=1.2.6
sum=d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a
[ "$(uname -s)" = Linux ] || { echo "only Linux needs musl"; exit 0; }
[ ! -e .tools/musl/fpic ] || [ ! -e .tools/musl/COPYRIGHT ] || { echo ".tools/musl is already there"; exit 0; }

mkdir -p .tools
tmp=$(cd "$(mktemp -d .tools/new.XXXXXX)" && pwd)
trap 'rm -rf "$tmp"' EXIT
curl -fL --progress-bar -o "$tmp/musl.tar.gz" "https://musl.libc.org/releases/musl-$version.tar.gz"
got=$(sha256sum "$tmp/musl.tar.gz")
[ "${got%% *}" = "$sum" ] || { echo "the download doesn't match its checksum, so it wasn't used" >&2; exit 1; }

mkdir "$tmp/src"
tar -xzf "$tmp/musl.tar.gz" -C "$tmp/src" --strip-components 1
echo "building musl $version"
(cd "$tmp/src" && CC=clang CFLAGS=-fPIC ./configure --prefix="$tmp/out" --disable-shared && make -j"$(nproc)" && make install) > "$tmp/log" 2>&1 ||
    { tail -20 "$tmp/log" >&2; echo "musl couldn't be built" >&2; exit 1; }
cp "$tmp/src/COPYRIGHT" "$tmp/out/"
touch "$tmp/out/fpic"
# What may be there is broken, or from an older version of this script, or this would have stopped above.
rm -rf .tools/musl
mv "$tmp/out" .tools/musl
echo "musl $version is in .tools/musl"
