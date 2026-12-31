#!/bin/sh
# Builds the extensions written in Blood into extensions/build, where goblin finds them.
# `lsp` is for language servers. It needs to know which, in ~/.config/goblin/config.toml:
#     [language.go]
#     server = ["gopls"]
# lsp/fake_server.py is one to test with.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p extensions/build
target=
if [ "$(uname -s)" = Linux ]; then
    # Confined, it can't load the system's libraries, so it has all it needs in it.
    tools/get-musl.sh
    export BLOOD_MUSL_SYSROOT="$(pwd)/.tools/musl"
    target="--target $(uname -m)-unknown-linux-musl"
fi
for name in lsp; do
    ./blood build "$(echo $name | tr - _).main" --release $target -o "extensions/build/$name.new"
    mv "extensions/build/$name.new" "extensions/build/$name.extension"
done
