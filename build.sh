#!/bin/sh
# Builds everything: the editor (./goblin) and the extensions (extensions/build/*.extension).
#
#     ./build.sh            build
#     ./build.sh test       build, then run all the tests
#     ./build.sh install    build, then link goblin into ~/.local/bin, from where it finds its plugins here
set -eu
cd "$(dirname "$0")"
here=$(pwd)

# Downloads the Blood packages in package.lock, the first time.
./blood pkg fetch
./blood build goblin.main -o goblin
# Some tests write here, extensions or not.
mkdir -p extensions/build
extensions/blood/build.sh
if command -v roc >/dev/null; then extensions/host/build.sh; extensions/build.sh; else echo "roc isn't installed, so no extensions in Roc were built" >&2; fi

case "${1:-}" in
    "") ;;
    test)
        ./blood test
        ./blood test lsp
        extensions/check_tests.sh
        extensions/check_confined.sh
        if command -v roc >/dev/null; then for f in extensions/*.roc plugins/*.roc examples/*.roc; do roc test "$f"; done; fi ;;
    install)
        mkdir -p "$HOME/.local/bin"
        # A link, so the next build is used straight away. Anything else that is there is left alone.
        to=$HOME/.local/bin/goblin
        if [ -e "$to" ] && [ ! -L "$to" ]; then echo "$to already exists; not replacing it" >&2; exit 1; fi
        ln -sfn "$here/goblin" "$to"
        echo "$to -> $here/goblin"
        # What this used to do, which would now put goblin's older plugins before its own.
        old=${XDG_CONFIG_HOME:-$HOME/.config}/goblin/plugins
        if [ "$(readlink "$old" || true)" = "$here/plugins/build" ]; then rm "$old"; echo "removed the link $old, which isn't needed any more"; fi ;;
    *) echo "usage: ./build.sh [test|install]" >&2; exit 2 ;;
esac
