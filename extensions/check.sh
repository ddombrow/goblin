#!/bin/sh
# Refuses an extension that isn't on one of goblin's own platforms. A platform is what lets Roc do things such as reading
# files, so on goblin's an extension can't, and on any other it may.
#
#     extensions/check.sh FILE...
#
# The header has to be just what is expected, from the start of the file, so there's no hiding another platform in a
# string or a comment. Comments may be on lines of their own.
set -eu
name='[a-z][A-Za-z0-9_]*'
package="$name *: *\"[^\"\\\\]*\""
release='https://github\.com/ddombrow/goblin/releases/download/v[0-9]+(\.[0-9]+)+/[A-Za-z0-9]+\.tar\.zst'
platform="$name *: *platform *\"(platform/(main|listener|highlighter|language)\\.roc|$release)\""
header="^ *app *\\[[^]\"]*\\] *\\{ *($package *, *)*$platform *(, *$package *)*,? *\\}"
cr=$(printf '\r')
bad=0
for f in "$@"; do
    [ -r "$f" ] || { echo "$f can't be read" >&2; bad=1; continue; }
    # By itself, something else might take it for the end of a line, and so of a comment.
    if sed "s/$cr\$//" "$f" | LC_ALL=C grep -q "$cr" || ! sed '/^[[:space:]]*#/d' "$f" | tr '\n\t' '  ' | LC_ALL=C grep -Eq "$header"; then
        echo "$f isn't on one of goblin's platforms, so it wasn't built. It has to start like this:" >&2
        echo '    app [commands] { pf: platform "platform/main.roc" }' >&2
        echo '    app [commands, listeners] { pf: platform "platform/listener.roc" }' >&2
        echo '    app [extensions, highlight] { pf: platform "platform/highlighter.roc" }' >&2
        echo '    app [extensions, highlight, parts] { pf: platform "platform/language.roc" }' >&2
        echo "or with a platform from one of goblin's releases, whose notes have these lines." >&2
        bad=1
    fi
done
exit $bad
