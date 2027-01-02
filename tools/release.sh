#!/bin/sh
# Packs what ./build.sh built into dist/goblin-VERSION-SYSTEM.tar.gz, to be used without any compiler. On Linux goblin
# itself is built again, with all it needs in it, so that it runs on any distribution. It's a little slower that way.
set -eu
cd "$(dirname "$0")/.."
version=$(sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' src/main.blood)
grep -q "^    version: \"$version\"$" package.blood || { echo "src/main.blood and package.blood have different versions" >&2; exit 1; }
roc=$(dirname "$(realpath "$(command -v roc)")")
case "$(uname -sm)" in
    "Linux x86_64") system=linux-x86_64 ;;
    "Linux aarch64") system=linux-arm64 ;;
    "Darwin arm64") system=macos-arm64 ;;
    *) echo "there are no releases for $(uname -sm)" >&2; exit 1 ;;
esac
name=goblin-$version-$system
mkdir -p dist
tmp=$(cd "$(mktemp -d dist/new.XXXXXX)" && pwd)
trap 'rm -rf "$tmp"' EXIT
to=$tmp/$name
mkdir -p "$to/plugins" "$to/licences"
if [ "$(uname -s)" = Linux ]; then
    BLOOD_MUSL_SYSROOT="$(pwd)/.tools/musl" ./blood build goblin.main --target "$(uname -m)-unknown-linux-musl" -o "$to/goblin"
    cp .tools/musl/COPYRIGHT "$to/licences/musl.txt"
else
    cp goblin "$to/goblin"
fi
cp plugins/*.goblish plugins/*.roc "$to/plugins/"
mkdir "$to/examples"
cp examples/*.goblish examples/*.roc "$to/examples/"
# Extensions that aren't there as plugins in Goblish too.
for f in extensions/*.roc; do
    name_of=$(basename "$f" .roc)
    [ -e "plugins/$name_of.goblish" ] || { mkdir -p "$to/extensions/build"; cp "extensions/build/$name_of.extension" "$to/extensions/build/"; }
done
mkdir -p "$to/extensions/build"
cp extensions/build/lsp.extension "$to/extensions/build/"
cp -R runtime "$to/"
# Here that's a link to what extensions in Roc are built with.
rm "$to/runtime/roc"
mkdir "$to/runtime/roc"
cp extensions/platform/*.roc "$to/runtime/roc/"
cp LICENSE goblish.api "$to/"
cp vendor/tree_sitter/LICENSE "$to/licences/tree_sitter.txt"
cp vendor/goblish/LICENSE "$to/licences/goblish.txt"
cp vendor/pinfeather/LICENSE "$to/licences/pinfeather.txt"
cp .tools/blood/LICENSE "$to/licences/blood.txt"
cp .tools/blood/UNICODE-LICENSE.txt "$to/licences/unicode.txt"
cp "$roc/LICENSE" "$to/licences/roc.txt"
cp "$roc/legal_details" "$to/licences/roc-others.txt"
cat > "$to/README.txt" <<END
goblin $version, a modal terminal editor. https://github.com/ddombrow/goblin

Keep this folder together, wherever you like, and link the program to somewhere on your PATH:

    ln -s "\$PWD/goblin" ~/.local/bin/goblin

goblin comes with the plugins in plugins. Put others in ~/.config/goblin/plugins, and extensions in ~/.config/goblin/extensions.

On a Mac: if you downloaded this with a browser, macOS won't open it, as it isn't signed. This allows it:

    xattr -dr com.apple.quarantine .

goblin is under the MPL-2.0 (LICENSE), and its source is at the address above. The licences of what's built into it are in
licences, and those of the grammars in runtime/grammars.
END
tar -czf "$tmp/$name.tar.gz" -C "$tmp" "$name"
mv "$tmp/$name.tar.gz" dist/
echo "dist/$name.tar.gz"
