#!/bin/sh
# Builds each extension (extensions/*.roc, or the ones named) into extensions/build/NAME.extension. This only needs Roc:
# goblin's half was built by host/build.sh. Builds none if any is on a platform that isn't goblin's. Without names it also builds
# those in tests/, for src/contract_tests.blood, into build/tests, where goblin doesn't look.
set -eu
cd "$(dirname "$0")"
mkdir -p build/tests
[ $# -gt 0 ] || set -- *.roc tests/*.roc
name_of() { case "$1" in tests/*) echo "tests/$(basename "$1" .roc)" ;; *) basename "$1" .roc ;; esac; }
for f in "$@"; do ./check.sh "$(name_of "$f").roc"; done
target=$(host/target.sh)
[ -e "platform/targets/$target/libhost.a" ] || { echo "goblin's half of extensions isn't built: run extensions/host/build.sh" >&2; exit 1; }
# All at once, each telling of its own failure.
building=
for f in "$@"; do
    name=$(name_of "$f")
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
