#!/bin/sh
# Tests extensions/check.sh.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
try() { # yes|no, and the start of an extension
    printf '%b\nimport pf.Editor\n' "$2" > "$tmp/extension.roc"
    if ./check.sh "$tmp/extension.roc" 2>/dev/null; then got=yes; else got=no; fi
    [ "$got" = "$1" ] || { echo "check.sh said $got to: $2" >&2; failed=1; }
}
ours='pf: platform "platform/main.roc"'
try yes "app [commands] { $ours }"
try yes 'app [commands, listeners] { pf: platform "platform/listener.roc" }'
try yes 'app [extensions, highlight] { pf: platform "platform/highlighter.roc" }'
try yes 'app [extensions, highlight, parts] { pf: platform "platform/language.roc" }'
try yes "# A comment\n\napp [\n\tcommands,\n\trun,\n] {\n\t# Another\n\t$ours,\n}"
try yes "app [commands] { a: \"a/main.roc\", $ours, b: \"https://b.example/}.tar\" }"
try yes 'app [commands] { pf: platform "https://github.com/ddombrow/goblin/releases/download/v0.1.0/EDy2z8.tar.zst" }'
try no ''
try no 'app [commands] { pf: platform "https://github.com/another/goblin/releases/download/v0.1.0/EDy2z8.tar.zst" }'
try no 'app [commands] { pf: platform "https://github.com/ddombrow/goblin/releases/download/v0.1.0/../../../../../another/x.tar.zst" }'
try no 'app [commands] { pf: platform "https://github.com/ddombrow/goblin/releases/download/v../EDy2z8.tar.zst" }'
try no 'app [commands] { pf: platform "https://github_com/ddombrow/goblin/releases/download/v0.1.0/EDy2z8.tar.zst" }'
try no 'app [commands] { pf: platform "https://a.example/?https://github.com/ddombrow/goblin/releases/download/v0.1.0/EDy2z8.tar.zst" }'
try no 'app [commands] { pf: platform "https://a.example/platform.tar.zst" }'
try no 'app [commands] { pf: platform "../platform/main.roc" }'
try no 'app [commands] { pf: platform "platform/../other/main.roc" }'
try no 'app [commands] { pf: platform "platform/other.roc" }'
try no 'app [commands] { pf: "platform/main.roc" }'
try no "app [commands] { $ours, q: platform \"other/main.roc\" }"
try no "app [commands] { q: platform \"other/main.roc\", $ours }"
try no "app [commands] { pf: platform \"other/main.roc\" } # app [commands] { $ours }"
try no "app [commands] { pf: platform \"other/main.roc\" }\napp [commands] { $ours }"
try no "app [commands] { a: \"}\", pf: platform \"other/main.roc\" }"
try no "# \rapp [commands] { pf: platform \"other/main.roc\" }"
try no "# \rapp [commands] { pf: platform \"other/main.roc\" }\napp [commands] { $ours }"
try yes "# A comment\r\napp [commands] { $ours }\r"
try no "x = 1\napp [commands] { $ours }"
./check.sh ./*.roc || failed=1
[ $failed = 0 ] && echo "All extension platform tests passed."
exit $failed
