#!/bin/sh
# Builds each plugin (plugins/*.roc, or the ones named) into plugins/build/NAME.plugin, a program
# made of the plugin's Roc and the Blood in plugins/host. Builds none if any is on a platform that isn't goblin's.
set -eu
cd "$(dirname "$0")"
mkdir -p build host/lib
[ $# -gt 0 ] || set -- *.roc
for f in "$@"; do ./check.sh "$(basename "$f" .roc).roc"; done
target=
if [ "$(uname -s)" = Linux ]; then
    [ -e ../.tools/musl/lib/libc.a ] || ../tools/get-musl.sh
    export BLOOD_MUSL_SYSROOT="$(cd ../.tools/musl && pwd)"
    target="--target $(uname -m)-unknown-linux-musl"
fi
for f in "$@"; do
    name=$(basename "$f" .roc)
    roc build "$name.roc" --opt=speed --output=host/lib/libapp.a
    # Built aside and moved into place, so a running editor never starts half a file.
    ../blood build plugin_host.main $target -o "build/$name.new"
    mv "build/$name.new" "build/$name.plugin"
done
