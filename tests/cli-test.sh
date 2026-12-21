#!/usr/bin/env bash
# Tests the command-line mode of the built app on short generated clips.
#   ./build.sh && tests/cli-test.sh
# Needs ffmpeg and ffprobe on the PATH (brew install ffmpeg) to make and inspect
# the clips. Set VIDEOSMITH to test another copy of the app.
set -uo pipefail
cd "$(dirname "$0")/.."

APP="${VIDEOSMITH:-$PWD/build/Videosmith.app/Contents/MacOS/Videosmith}"
for tool in ffmpeg ffprobe; do
    command -v "$tool" >/dev/null || { echo "$tool not found (brew install ffmpeg)" >&2; exit 1; }
done
[ -x "$APP" ] || { echo "$APP not found, run ./build.sh first" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
passed=0
failed=0

# check NAME EXPECTED ACTUAL
check() {
    if [ "$2" = "$3" ]; then
        echo "PASS  $1"
        passed=$((passed + 1))
    else
        echo "FAIL  $1 (expected '$2', got '$3')"
        failed=$((failed + 1))
    fi
}

# run NAME EXPECTED_STATUS ARGS...   (output goes to $TMP/stdout and $TMP/stderr)
run() {
    local name="$1" expected="$2" status
    shift 2
    "$APP" --cli "$@" >"$TMP/stdout" 2>"$TMP/stderr"
    status=$?
    check "$name: exit code $expected" "$expected" "$status"
    if [ "$status" != "$expected" ]; then cat "$TMP/stderr"; fi
}

# probe FILE STREAM FIELD
probe() {
    ffprobe -v error -select_streams "$2" -show_entries "stream=$3" -of csv=p=0 "$1" 2>&1 | head -n 1
}

# files DIR: the names in DIR, hidden ones too, sorted, on one line
files() { (cd "$1" && LC_ALL=C ls -A | tr '\n' ' ' | sed 's/ $//'); }

contains() { if grep -qF -- "$2" "$1"; then echo yes; else echo no; fi; }

echo "Making test clips…"
SRC="$TMP/src"
mkdir -p "$SRC"
make_clip() { ffmpeg -v error -y -f lavfi -i testsrc2=size=320x240:rate=25:duration=1 \
    -f lavfi -i sine=frequency=440:duration=1 -shortest "$@"; }
make_clip -c:v libx264 -pix_fmt yuv420p -c:a aac "$SRC/clip.mov" \
    && make_clip -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -c:a libopus "$SRC/clip.webm" \
    && ffmpeg -v error -y -i "$SRC/clip.mov" -c copy "$SRC/clip.mp4" \
    && make_clip -c:v libx264 -pix_fmt yuv444p -c:a aac "$SRC/yuv444.mov" \
    || { echo "Could not make the test clips" >&2; exit 1; }
FAST=(--preset ultrafast)

echo "Default settings, single file"
OUT="$TMP/single"; mkdir "$OUT"
run "mov" 0 "${FAST[@]}" -o "$OUT" "$SRC/clip.mov"
check "mov: output name" "clip.mp4" "$(files "$OUT")"
check "mov: video codec" "h264" "$(probe "$OUT/clip.mp4" v:0 codec_name)"
check "mov: pixel format" "yuv420p" "$(probe "$OUT/clip.mp4" v:0 pix_fmt)"
check "mov: frame rate kept" "25/1" "$(probe "$OUT/clip.mp4" v:0 r_frame_rate)"
check "mov: audio kept as AAC" "aac" "$(probe "$OUT/clip.mp4" a:0 codec_name)"

echo "WebM input"
OUT="$TMP/webm"; mkdir "$OUT"
run "webm" 0 "${FAST[@]}" -o "$OUT" "$SRC/clip.webm"
check "webm: output name" "clip.mp4" "$(files "$OUT")"
check "webm: video codec" "h264" "$(probe "$OUT/clip.mp4" v:0 codec_name)"
check "webm: Opus audio becomes AAC" "aac" "$(probe "$OUT/clip.mp4" a:0 codec_name)"

echo "4:4:4 input"
OUT="$TMP/yuv444"; mkdir "$OUT"
run "4:4:4" 0 "${FAST[@]}" -o "$OUT" "$SRC/yuv444.mov"
check "4:4:4: becomes yuv420p" "yuv420p" "$(probe "$OUT/yuv444.mp4" v:0 pix_fmt)"

echo "H.265, 10 fps, no audio"
OUT="$TMP/h265"; mkdir "$OUT"
run "h265" 0 "${FAST[@]}" --codec h265 --fps 10 --no-audio -o "$OUT" "$SRC/clip.mov"
check "h265: video codec" "hevc" "$(probe "$OUT/clip.mp4" v:0 codec_name)"
check "h265: hvc1 tag" "hvc1" "$(probe "$OUT/clip.mp4" v:0 codec_tag_string)"
check "h265: pixel format" "yuv420p" "$(probe "$OUT/clip.mp4" v:0 pix_fmt)"
check "h265: frame rate set" "10/1" "$(probe "$OUT/clip.mp4" v:0 r_frame_rate)"
check "h265: no audio stream" "" "$(probe "$OUT/clip.mp4" a:0 codec_name)"

echo "Name clashes in another folder"
OUT="$TMP/clash"; mkdir "$OUT"
run "clash" 0 "${FAST[@]}" -o "$OUT" "$SRC/clip.mov" "$SRC/clip.webm" "$SRC/clip.mp4"
check "clash: output names" "clip-mov.mp4 clip-mp4.mp4 clip-webm.mp4" "$(files "$OUT")"

echo "Folder input, saved next to the originals"
DIR="$TMP/folder"; mkdir "$DIR"
cp "$SRC/clip.mov" "$SRC/clip.webm" "$SRC/clip.mp4" "$DIR/"
echo "not a video" >"$DIR/notes.txt"
before=$(shasum <"$DIR/clip.mp4")
run "folder" 0 "${FAST[@]}" "$DIR"
check "folder: output names" \
    "clip-mov.mp4 clip-mp4.mp4 clip-webm.mp4 clip.mov clip.mp4 clip.webm notes.txt" "$(files "$DIR")"
check "folder: .mp4 source untouched" "$before" "$(shasum <"$DIR/clip.mp4")"

echo "An .mp4 on its own"
DIR="$TMP/alone"; mkdir "$DIR"
cp "$SRC/clip.mp4" "$DIR/"
run "mp4 alone" 0 "${FAST[@]}" "$DIR/clip.mp4"
check "mp4 alone: output names" "clip-converted.mp4 clip.mp4" "$(files "$DIR")"
check "mp4 alone: source untouched" "$before" "$(shasum <"$DIR/clip.mp4")"

echo "Existing output"
OUT="$TMP/existing"; mkdir "$OUT"
echo "existing" >"$OUT/clip.mp4"
run "--no-overwrite" 0 "${FAST[@]}" --no-overwrite -o "$OUT" "$SRC/clip.mov"
check "--no-overwrite: file kept" "existing" "$(cat "$OUT/clip.mp4")"
check "--no-overwrite: says skipped" "yes" "$(contains "$TMP/stdout" Skipped)"
run "overwrite" 0 "${FAST[@]}" -o "$OUT" "$SRC/clip.mov"
check "overwrite: file replaced" "h264" "$(probe "$OUT/clip.mp4" v:0 codec_name)"

# start_slow: starts replacing $OUT/long.mp4 in the background and waits until
# ffmpeg has written something. Sets $app_pid.
start_slow() {
    echo "existing" >"$OUT/long.mp4"
    "$APP" --cli --preset veryslow -o "$OUT" "$SRC/long.mov" >"$TMP/stdout" 2>"$TMP/stderr" &
    app_pid=$!
    local partial="$OUT/.videosmith-partial-$app_pid.mp4" tries=0
    while [ ! -s "$partial" ] && [ "$tries" -lt 200 ]; do sleep 0.05; tries=$((tries + 1)); done
    check "$1: ffmpeg writes to a partial file" "yes" "$([ -s "$partial" ] && echo yes || echo no)"
}

echo "Interrupted while replacing an existing file"
OUT="$TMP/interrupted"; mkdir "$OUT"
ffmpeg -v error -y -f lavfi -i testsrc2=size=1920x1080:rate=30:duration=20 \
    -c:v libx264 -preset ultrafast "$SRC/long.mov"
start_slow "ffmpeg killed"
pkill -KILL -P "$app_pid"
wait "$app_pid"
check "ffmpeg killed: exit code 1" "1" "$?"
check "ffmpeg killed: existing file intact" "existing" "$(cat "$OUT/long.mp4")"
check "ffmpeg killed: partial file removed" "long.mp4" "$(files "$OUT")"
start_slow "app terminated"
kill -TERM "$app_pid"
wait "$app_pid"
check "app terminated: exit code 143" "143" "$?"
check "app terminated: existing file intact" "existing" "$(cat "$OUT/long.mp4")"
check "app terminated: partial file removed" "long.mp4" "$(files "$OUT")"

echo "Failed while replacing an existing file"
OUT="$TMP/failed"; mkdir "$OUT"
echo "existing" >"$OUT/broken.mp4"
echo "not a video" >"$TMP/broken.mov"
run "failure" 1 "${FAST[@]}" -o "$OUT" "$TMP/broken.mov"
check "failure: existing file intact" "existing" "$(cat "$OUT/broken.mp4")"
check "failure: nothing else left" "broken.mp4" "$(files "$OUT")"

echo "Errors"
echo "not a video" >"$TMP/broken.mov"
run "broken file" 1 "${FAST[@]}" -o "$TMP" "$TMP/broken.mov"
check "broken file: reported on stderr" "yes" "$(contains "$TMP/stderr" "1 file(s) failed.")"
run "no input" 2
run "bad --codec" 2 --codec vp9 "$SRC/clip.mov"
run "bad --fps" 2 --fps 0 "$SRC/clip.mov"
run "bad --crf" 2 --crf 99 "$SRC/clip.mov"
run "missing value" 2 "$SRC/clip.mov" --preset
check "usage goes to stderr" "yes" "$(contains "$TMP/stderr" "Usage: Videosmith")"
run "--help" 0 --help
check "--help prints usage on stdout" "yes" "$(contains "$TMP/stdout" "Usage: Videosmith")"

echo "The videosmith command, through a link as Homebrew makes it"
mkdir "$TMP/bin"
ln -s "$(cd "$(dirname "$APP")/../Resources" && pwd)/videosmith" "$TMP/bin/videosmith"
ln -s videosmith "$TMP/bin/relative-link"
OUT="$TMP/command"; mkdir "$OUT"
"$TMP/bin/videosmith" "${FAST[@]}" -o "$OUT" "$SRC/clip.mov" >"$TMP/stdout" 2>"$TMP/stderr"
check "command: exit code 0" "0" "$?"
check "command: output name" "clip.mp4" "$(files "$OUT")"
"$TMP/bin/relative-link" --help >"$TMP/stdout" 2>"$TMP/stderr"
check "command: works through a relative link" "yes" "$(contains "$TMP/stdout" "Usage: Videosmith")"

echo
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
