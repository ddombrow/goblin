#!/bin/sh
# Builds each extension (extensions/*.roc, or the ones named) into extensions/build/NAME.extension. This only needs Roc:
# goblin's half was built by host/build.sh. Builds none if any is on a platform that isn't goblin's.
set -eu
cd "$(dirname "$0")"
mkdir -p build
[ $# -gt 0 ] || set -- *.roc
for f in "$@"; do ./check.sh "$(basename "$f" .roc).roc"; done
target=$(host/target.sh)
[ -e "platform/targets/$target/libhost.a" ] || { echo "goblin's half of extensions isn't built: run extensions/host/build.sh" >&2; exit 1; }
# All at once, each telling of its own failure.
building=
for f in "$@"; do
    name=$(basename "$f" .roc)
    # Built aside and moved into place, so a running editor never starts half a file.
    {
        roc build "$name.roc" --opt=speed --output="build/$name.new" && mv "build/$name.new" "build/$name.extension" ||
            { rm -f "build/$name.new"; exit 1; }
    } &
    building="$building $!"
done
failed=0
for one in $building; do wait "$one" || failed=1; done
exit $failed
