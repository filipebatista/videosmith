#!/usr/bin/env bash
# Downloads static ffmpeg builds for Apple Silicon and Intel and joins them into
# one universal binary at vendor/ffmpeg. build.sh puts it inside the app, so
# other Macs don't need ffmpeg installed.
# Builds: https://ffmpeg.martin-riedl.de (GPL, includes x264 and x265).
#
# The build is pinned, because releases must offer the source code of exactly
# this version. To update it, change the version, paths and checksums here (the
# site lists them), then ffmpeg-sources.txt, THIRD-PARTY-NOTICES.md and licenses/.
set -euo pipefail
cd "$(dirname "$0")"

BASE="https://ffmpeg.martin-riedl.de/download/macos"
VERSION="9.1"
ARM64_BUILD="1795207104_$VERSION"
ARM64_SHA256="1f66e9a690a7f1c9e60b012379f8869c11818d1797f45b21dbb2f2564ba61ae1"
AMD64_BUILD="1795212433_$VERSION"
AMD64_SHA256="35b3d82cccc2c1d644d49d15f5e57eb913a08ef68f798042c90eecec62c51f1e"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# fetch ARCH BUILD SHA256
fetch() {
    echo "Downloading ffmpeg $VERSION for $1…"
    curl -fsSL --retry 3 -o "$tmp/$1.zip" "$BASE/$1/$2/ffmpeg.zip"
    echo "$3  $tmp/$1.zip" | shasum -a 256 -c - >/dev/null \
        || { echo "The $1 download doesn't match its checksum" >&2; exit 1; }
    unzip -q -o "$tmp/$1.zip" -d "$tmp/$1"
}
fetch arm64 "$ARM64_BUILD" "$ARM64_SHA256" & arm64_job=$!
fetch amd64 "$AMD64_BUILD" "$AMD64_SHA256" & amd64_job=$!
wait "$arm64_job"
wait "$amd64_job"

mkdir -p vendor
lipo -create -output vendor/ffmpeg "$tmp/arm64/ffmpeg" "$tmp/amd64/ffmpeg"
chmod +x vendor/ffmpeg
lipo -info vendor/ffmpeg
encoders=$(vendor/ffmpeg -hide_banner -encoders)
for encoder in libx264 libx265; do
    grep -q "$encoder" <<<"$encoders" || { echo "This ffmpeg build lacks $encoder" >&2; exit 1; }
done
echo "Saved vendor/ffmpeg"
