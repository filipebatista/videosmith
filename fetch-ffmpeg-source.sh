#!/usr/bin/env bash
# Downloads the source code of the bundled ffmpeg and its libraries, listed in
# ffmpeg-sources.txt, and packs it into build/ffmpeg-<version>-source.tar.
# The GPL requires offering it wherever the app is distributed with ffmpeg inside.
set -euo pipefail
cd "$(dirname "$0")"

version=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' fetch-ffmpeg.sh)
grep -q " ffmpeg-$version\.tar" ffmpeg-sources.txt \
    || { echo "ffmpeg-sources.txt isn't for ffmpeg $version, the version in fetch-ffmpeg.sh" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
name="ffmpeg-$version-source"
mkdir -p "$tmp/$name" build

echo "Downloading the source of ffmpeg $version and its libraries…"
# Six at a time. xargs fails if any download fails.
grep -v '^#' ffmpeg-sources.txt | awk '{print $2, $3}' \
    | xargs -P 6 -n 2 sh -c 'curl -fsSL --retry 5 --retry-all-errors --max-time 600 -o "$0/$1" "$2" || { echo "Could not download $2" >&2; exit 1; }' "$tmp/$name"

grep -v '^#' ffmpeg-sources.txt | awk '{print $1 "  " $2}' >"$tmp/$name/SHA256SUMS"
(cd "$tmp/$name" && shasum -a 256 -c SHA256SUMS) | { grep -v ': OK$' || true; }

cp ffmpeg-sources.txt THIRD-PARTY-NOTICES.md "$tmp/$name/"
tar -cf "build/$name.tar" -C "$tmp" "$name"
echo "Made build/$name.tar"
