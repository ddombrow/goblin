#!/bin/sh
# Makes a draft release on GitHub for TAG, from the downloads in OUT and the platforms in BUNDLES.
# With --dry it only shows what it would do.
#
#     tools/draft_release.sh TAG OUT BUNDLES [--dry]
set -eu
tag=$1 downloads=$2 bundles=$3
base=https://github.com/$GITHUB_REPOSITORY/releases/download/$tag
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for name in main listener highlighter language; do cp "$bundles/$name"/*.tar.zst "$tmp/"; done
cp "$downloads"/*.tar.gz "$tmp/"
url() { echo "$base/$(cd "$bundles/$1" && ls ./*.tar.zst | sed 's|^\./||')"; }
(cd "$tmp" && sha256sum ./*.tar.* | sed 's|\./||' > SHA256SUMS)
cat > "$tmp/notes.md" <<END
Download the one for your system, unpack it, and link \`goblin\` to somewhere on your \`PATH\`. The README in it says more,
also about what macOS says to a download that isn't signed. Linux needs to be 5.13 or later for plugins and extensions.

To write an extension you only need [Roc 0.1.0](https://github.com/roc-lang/roc/releases/tag/0.1.0). Start it with one of these,
and build it with \`roc build NAME.roc --output=NAME.extension\`:

\`\`\`roc
app [commands] { pf: platform "$(url main)" }
app [commands, listeners] { pf: platform "$(url listener)" }
app [extensions, highlight] { pf: platform "$(url highlighter)" }
app [extensions, highlight, parts] { pf: platform "$(url language)" }
\`\`\`
END
if [ "${4:-}" = --dry ]; then cat "$tmp/notes.md" "$tmp/SHA256SUMS"; exit; fi
gh release create "$tag" --draft --verify-tag --title "goblin ${tag#v}" --notes-file "$tmp/notes.md" "$tmp"/*.tar.* "$tmp/SHA256SUMS"
