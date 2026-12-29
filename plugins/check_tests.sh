#!/bin/sh
# Tests plugins/check.sh.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0
try() { # yes|no, and the start of a plugin
    printf '%b\nimport pf.Editor\n' "$2" > "$tmp/plugin.roc"
    if ./check.sh "$tmp/plugin.roc" 2>/dev/null; then got=yes; else got=no; fi
    [ "$got" = "$1" ] || { echo "check.sh said $got to: $2" >&2; failed=1; }
}
ours='pf: platform "platform/main.roc"'
try yes "app [commands, run] { $ours }"
try yes 'app [extensions, highlight] { pf: platform "platform/highlighter.roc" }'
try yes 'app [extensions, highlight, parts] { pf: platform "platform/language.roc" }'
try yes "# A comment\n\napp [\n\tcommands,\n\trun,\n] {\n\t# Another\n\t$ours,\n}"
try yes "app [commands, run] { a: \"a/main.roc\", $ours, b: \"https://b.example/}.tar\" }"
try no ''
try no 'app [commands, run] { pf: platform "https://a.example/platform.tar.zst" }'
try no 'app [commands, run] { pf: platform "../platform/main.roc" }'
try no 'app [commands, run] { pf: platform "platform/../other/main.roc" }'
try no 'app [commands, run] { pf: platform "platform/other.roc" }'
try no 'app [commands, run] { pf: "platform/main.roc" }'
try no "app [commands, run] { $ours, q: platform \"other/main.roc\" }"
try no "app [commands, run] { q: platform \"other/main.roc\", $ours }"
try no "app [commands, run] { pf: platform \"other/main.roc\" } # app [commands, run] { $ours }"
try no "app [commands, run] { pf: platform \"other/main.roc\" }\napp [commands, run] { $ours }"
try no "app [commands, run] { a: \"}\", pf: platform \"other/main.roc\" }"
try no "# \rapp [commands, run] { pf: platform \"other/main.roc\" }"
try no "# \rapp [commands, run] { pf: platform \"other/main.roc\" }\napp [commands, run] { $ours }"
try yes "# A comment\r\napp [commands, run] { $ours }\r"
try no "x = 1\napp [commands, run] { $ours }"
./check.sh ./*.roc || failed=1
[ $failed = 0 ] && echo "All plugin platform tests passed."
exit $failed
