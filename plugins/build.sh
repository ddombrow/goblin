#!/bin/sh
# Builds each plugin (plugins/*.roc, or the ones named) into plugins/build/.
set -eu
cd "$(dirname "$0")"
mkdir -p build platform/targets/wasm32v1
if [ ! -e platform/targets/wasm32v1/libhost.a ] || [ platform/host.c -nt platform/targets/wasm32v1/libhost.a ]; then
    clang --target=wasm32 -O2 -nostdlib -ffreestanding -fno-builtin -Wall -Wextra -c platform/host.c -o build/host.o
    rm -f platform/targets/wasm32v1/libhost.a
    llvm-ar rcs platform/targets/wasm32v1/libhost.a build/host.o 2>/dev/null || ar rcs platform/targets/wasm32v1/libhost.a build/host.o
fi
[ $# -gt 0 ] || set -- *.roc
# wasm32v1 is WebAssembly without vector instructions, which wasm3 lacks. Roc 0.1.0 crashes building
# it with --opt=size or --opt=speed.
for f in "$@"; do
    name=$(basename "$f" .roc)
    # Built aside and moved into place, so a running editor never loads half a file.
    roc build "$name.roc" --opt=dev --target=wasm32v1 --output="build/$name.new.wasm"
    mv "build/$name.new.wasm" "build/$name.wasm"
done
