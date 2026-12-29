#!/bin/sh
# Builds everything: the editor (./goblin) and the plugins (plugins/build/*.plugin).
#
#     ./build.sh            build
#     ./build.sh test       build, then run all the tests
#     ./build.sh install    build, then link goblin into ~/.local/bin and the plugins into ~/.config/goblin
set -eu
cd "$(dirname "$0")"
here=$(pwd)

# Downloads the Blood packages in package.lock, the first time.
./blood pkg fetch
./blood build goblin.main -o goblin
# Some tests write here, plugins or not.
mkdir -p plugins/build
if command -v roc >/dev/null; then plugins/host/build.sh; plugins/build.sh; else echo "roc isn't installed, so no plugins were built" >&2; fi

case "${1:-}" in
    "") ;;
    test)
        ./blood test
        plugins/check_tests.sh
        plugins/check_confined.sh
        if command -v roc >/dev/null; then for f in plugins/*.roc; do roc test "$f"; done; fi ;;
    install)
        config=${XDG_CONFIG_HOME:-$HOME/.config}/goblin
        mkdir -p "$HOME/.local/bin" "$config"
        # Links, so the next build is used straight away. Anything else that is there is left alone.
        for pair in "goblin:$HOME/.local/bin/goblin" "plugins/build:$config/plugins"; do
            to=${pair#*:}
            if [ -e "$to" ] && [ ! -L "$to" ]; then echo "$to already exists; not replacing it" >&2; exit 1; fi
            ln -sfn "$here/${pair%%:*}" "$to"
            echo "$to -> $here/${pair%%:*}"
        done ;;
    *) echo "usage: ./build.sh [test|install]" >&2; exit 2 ;;
esac
