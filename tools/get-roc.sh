#!/bin/sh
# Downloads the Roc compiler the extensions are written for into .tools/roc. It has to be on your PATH after that.
set -eu
cd "$(dirname "$0")/.."
version=0.1.0
[ ! -e .tools/roc/roc ] || { echo ".tools/roc is already there"; exit 0; }

case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) name=linux_x86_64 sum=40f3e43f762dbf18597201739a6f645badcd05edbf9ea353805c5453a9336cfd ;;
    Linux-aarch64) name=linux_arm64 sum=635c38a0128fdc77cfe4f225ecd2e213e24f04fe65e3ccbafea5ca20e041d01f ;;
    Darwin-arm64) name=macos_apple_silicon sum=6143ed7eb2b5bebaefa6c4b48f97dede0e97644d4fde076b6258076cbecfc504 ;;
    *) echo "goblin's extensions can't be built on $(uname -sm)" >&2; exit 1 ;;
esac

mkdir -p .tools
tmp=$(mktemp -d .tools/new.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
curl -fL --progress-bar -o "$tmp/roc.tar.gz" "https://github.com/roc-lang/roc/releases/download/$version/roc-$name-$version.tar.gz"
if command -v sha256sum >/dev/null; then got=$(sha256sum "$tmp/roc.tar.gz"); else got=$(shasum -a 256 "$tmp/roc.tar.gz"); fi
[ "${got%% *}" = "$sum" ] || { echo "the download doesn't match its checksum, so it wasn't used" >&2; exit 1; }
mkdir "$tmp/out"
tar -xzf "$tmp/roc.tar.gz" -C "$tmp/out" --strip-components 1
rm -rf .tools/roc
mv "$tmp/out" .tools/roc
echo "Roc $version is in .tools/roc"
