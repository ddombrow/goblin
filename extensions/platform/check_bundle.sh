#!/bin/sh
# Builds an extension for every system from bundles that bundle.sh made in OUT, downloading them as somebody without goblin's
# source would. Roc's usual limit on how big a package may be applies.
#
#     extensions/platform/check_bundle.sh OUT
set -eu
out=$(cd "$1" && pwd)
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
python3 -I -u -m http.server 0 --bind 127.0.0.1 --directory "$out" > "$tmp/log" 2>&1 &
server=$!
trap 'kill $server; rm -rf "$tmp"' EXIT
port=
for _ in 1 2 3 4 5 6 7 8 9 10; do
    port=$(sed -n 's/^Serving HTTP on .* port \([0-9]*\) .*/\1/p' "$tmp/log")
    [ -z "$port" ] || break
    sleep 0.5
done
[ -n "$port" ] || { cat "$tmp/log" >&2; exit 1; }
# None of goblin's own is on this platform.
cat > "$tmp/quiet.roc" <<'END'
app [extensions, highlight] { pf: platform "platform/highlighter.roc" }

import pf.Syntax

extensions : List(Str)
extensions = ["quiet"]

highlight : Str -> List(Syntax.Span)
highlight = |line| [{ len: line.to_utf8().len(), tone: Comment }]
END
cp comment.roc roc-syntax.roc "$tmp/"
cp tests/probe.roc "$tmp/"
for pair in comment:main probe:listener quiet:highlighter roc-syntax:language; do
    extension=${pair%:*} platform=${pair#*:}
    url=http://127.0.0.1:$port/$(cd "$out" && ls "$platform"/*.tar.zst)
    sed "s|platform/$platform\.roc|$url|" "$tmp/$extension.roc" > "$tmp/$extension.new"
    mv "$tmp/$extension.new" "$tmp/$extension.roc"
    for target in x64musl arm64musl arm64mac; do
        roc build "$tmp/$extension.roc" --target=$target --output="$tmp/$extension.$target" > "$tmp/said" 2>&1 || { cat "$tmp/said" >&2; exit 1; }
    done
done
# Those for this system also have to run.
target=$(host/target.sh)
"$tmp/comment.$target" commands | grep -q "Turn line comments" || { echo "the extension doesn't work" >&2; exit 1; }
"$tmp/probe.$target" commands | grep -q ChangesChanged || { echo "the listeners don't work" >&2; exit 1; }
"$tmp/quiet.$target" commands | grep -q quiet || { echo "the highlighter doesn't work" >&2; exit 1; }
"$tmp/roc-syntax.$target" commands | grep -q roc || { echo "the language doesn't work" >&2; exit 1; }
echo "Extensions can be built from the bundles for every system."
