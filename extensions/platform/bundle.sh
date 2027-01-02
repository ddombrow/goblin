#!/bin/sh
# Packs goblin's platforms, so that an extension can be built from anywhere with only Roc:
#
#     extensions/platform/bundle.sh OUT
#
# Roc loads a bundle from its main.roc, so each platform gets its own: OUT/main/HASH.tar.zst and the same for the others.
# This needs goblin's half (../host/build.sh) for every system in `targets`, each built on its own.
set -eu
mkdir -p "$1"
out=$(cd "$1" && pwd)
cd "$(dirname "$0")"
for f in arm64mac/start.o arm64musl/libgcc.a x64musl/rcrt1.o; do
    [ -e "targets/$f" ] || { echo "goblin's half for ${f%/*} isn't in $(pwd)/targets" >&2; exit 1; }
done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for name in main listener highlighter language; do
    mkdir -p "$tmp/$name" "$out/$name"
    rm -f "$out/$name"/*.tar.zst
    cp -R targets "$tmp/$name/"
    # All of the modules are named there, also those that only another one uses.
    for module in $(sed -n 's/^import \([A-Z][A-Za-z]*\)$/\1/p' "$name.roc"); do cp "$module.roc" "$tmp/$name/"; done
    cp "$name.roc" "$tmp/$name/main.roc"
    (cd "$tmp/$name" && roc bundle main.roc $(find . -type f ! -name main.roc | sed 's|^\./||' | sort) --compression 19 --output-dir "$out/$name" >/dev/null)
    (cd "$out" && ls "$name"/*.tar.zst)
done
