#!/bin/sh
# Says what Roc calls this system, which is also the folder in ../platform/targets that goblin's half goes in.
case "$(uname -sm)" in
    "Linux x86_64") echo x64musl ;;
    "Linux aarch64") echo arm64musl ;;
    "Darwin arm64") echo arm64mac ;;
    *) echo "extensions can't be built for $(uname -sm)" >&2; exit 1 ;;
esac
