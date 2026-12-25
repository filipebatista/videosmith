# Technical details

How Videosmith works, how to build it and how to use it from the command line. For what the app does and how to install it, see the [README](../README.md).

- [Formats and quality](#formats-and-quality)
- [Command line](#command-line)
- [Build from source](#build-from-source)
- [Architecture](#architecture)
- [Tests](#tests)
- [Releases](#releases)
- [Project layout](#project-layout)
- [Known limitations](#known-limitations)
- [ffmpeg and its license](#ffmpeg-and-its-license)

## Formats and quality

| | |
|---|---|
| **Input** | `.mov`, `.mp4`, `.m4v`, `.webm`, `.mkv` |
| **Output** | `.mp4` with H.264 or H.265 video (4:2:0, 8-bit, or 10-bit for HDR in H.265) and AAC audio at 128 kbit/s |

Only the first video track and the first audio track are converted. Folders are searched one level deep, without hidden files and videos that Videosmith made earlier. If the width or height is odd, one row or column of pixels is cropped, because 4:2:0 video needs even numbers.

HDR videos stay HDR in H.265. In H.264 they are converted to standard color, since few H.264 players handle HDR. That needs ffmpeg's `zscale` filter, which the bundled ffmpeg has.

The recording date, title and Apple's own tags, such as the location, are copied to the new video. The new file also gets the creation date of the original.

The Quality setting picks a CRF value, the encoder's constant-quality setting. Lower values mean better quality and larger files. The two encoders use different scales, so each has its own values:

| Quality | H.264 (x264) | H.265 (x265) |
|---|---|---|
| Smaller | 28 | 33 |
| Balanced | 23 | 28 |
| Best | 19 | 24 |

## Command line

The app's binary converts files without opening a window when it gets `--cli`:

```bash
/Applications/Videosmith.app/Contents/MacOS/Videosmith --cli --quality best holiday.mov
```

```bash
/Applications/Videosmith.app/Contents/MacOS/Videosmith --cli --codec h265 --fps 15 --no-audio -o ~/Desktop/small ~/Movies/Recordings
```

The output folder must already exist. If you installed with Homebrew, `videosmith` is short for the path and `--cli`, as in `videosmith --quality best holiday.mov`.

| Option | Meaning |
|---|---|
| `-o`, `--output DIR` | Write files to `DIR` (default: next to each source) |
| `--fps N\|original` | Frame rate (default: `original`) |
| `--codec h264\|h265` | Video codec (default: `h264`) |
| `--quality Q` | `smaller`, `balanced` or `best` (default: `balanced`) |
| `--crf N` | Exact quality from 0 to 51; overrides `--quality` |
| `--preset P` | x264/x265 preset, `ultrafast` to `veryslow` (default: `slow`) |
| `--no-audio` | Drop the audio track |
| `--no-overwrite` | Skip files that already have a converted copy |
| `-h`, `--help` | Show the usage text |

Exit codes: `0` when every file was converted or skipped, `1` when a conversion failed, `2` for bad arguments or when ffmpeg is missing. Ctrl-C stops the conversion and exits with `130`. Errors go to stderr.

## Build from source

You need Xcode 26, or an earlier version if you don't need the layered macOS 26 icon.

```bash
./fetch-ffmpeg.sh
```

```bash
./build.sh
```

- **`fetch-ffmpeg.sh`** downloads a fixed version of the static ffmpeg builds for Apple Silicon and Intel, checks them against their checksums, and joins them into one universal binary at `vendor/ffmpeg`. Run it once. Without it, the app uses an installed ffmpeg.
- **`build.sh`** compiles a universal binary, assembles `build/Videosmith.app` with the icon and ffmpeg, signs it ad hoc, and installs it to `~/Applications`, replacing the copy there.
- **`build.sh --dmg`** also makes `build/Videosmith.dmg`, for installing on other Macs.
- **`fetch-ffmpeg-source.sh`** packs the source code of that ffmpeg build into `build/`, about 290 MB. Only releases need it, see [Licensing](#ffmpeg-and-its-license).

The version number comes from the latest git tag, or from `VERSION` when it is set.

There is no Xcode project and there are no package dependencies. The scripts call `swiftc` directly.

## Architecture

The window and the command line are two front ends over the same conversion code.

| Layer | Files | Role |
|---|---|---|
| Entry point | `main.swift` | Starts the command line when `--cli` is given, otherwise the app |
| App shell | `AppDelegate.swift` | Window, menu bar, opened files, cleanup on quit |
| Views | `Views/` | SwiftUI views that show the model and send it actions |
| Model | `ConverterModel.swift` | File list, settings, queue, status and log |
| Command line | `CLI.swift` | Argument parsing and a sequential loop |
| Conversion | `FFmpeg.swift` | Finding ffmpeg, building its arguments, running and stopping it |
| Support | `Options.swift`, `FileNaming.swift`, `MediaInfo.swift` | Options and constants, input and output paths, previews and formatting |

### Conversion flow

```mermaid
flowchart TD
    A["Drop, file picker or Dock icon"] --> B["ConverterModel.add<br>expand folders, skip duplicates"]
    B --> C["ConvertItem<br>state: waiting"]
    C -. "background queue" .-> P["Thumbnail, frame size, length"]
    C -->|Convert| D["ConverterModel.startNext<br>next waiting file"]
    D --> E["runConversion<br>output name and arguments"]
    E --> F["ffmpeg process"]
    F -->|"stdout: -progress pipe"| G["Parse out_time_us<br>divide by length"]
    F -->|"stderr pipe"| H["Log and last error line"]
    F -->|"exit"| I["Outcome: done, failed,<br>skipped or cancelled"]
    G --> M["Main thread<br>update item and model"]
    H --> M
    I --> M
    M --> V["SwiftUI redraws"]
    M -->|"file finished"| D
    CLI["Command line"] --> E
```

The queue runs one file at a time, because x264 and x265 already use all the processor cores. When ffmpeg exits, the model records the result and starts the next waiting file. The command line shares `runConversion` but waits for each file with a semaphore and doesn't show progress.

### Progress

ffmpeg runs with `-progress pipe:1`, which writes `key=value` lines to stdout. Videosmith reads `out_time_us`, the position in the output, and divides it by the length of the source. The length comes from AVFoundation, or from ffmpeg's own report. If neither knows it, the progress bar is indeterminate.

### Output names

`outputURL` in `FileNaming.swift` picks the name, looking at every file in the list:

| Case | Example | Output |
|---|---|---|
| Normal | `clip.mov` | `clip.mp4` |
| Two files would get the same name | `clip.mov` and `clip.webm` | `clip-mov.mp4` and `clip-webm.mp4` |
| The output would overwrite its own source | `clip.mp4` | `clip-converted.mp4` |
| Another video already has the name | `clip.mov`, next to an unrelated `clip.mp4` | `clip-converted.mp4`, then `clip-converted-2.mp4` and so on |

Paths are compared without case, because macOS volumes usually ignore it.

Videosmith marks each video it makes with an extended attribute, `com.filipebaptista.videosmith.source`, which holds a hash of the source's path. With **Replace existing files** on, only an earlier conversion of the same source is replaced. With it off, a source is skipped when its output name is taken by its own earlier conversion or by a video without a mark.

### Saving

ffmpeg writes to a hidden file named `.videosmith-partial-<process ID>.mp4` in the output folder. When it succeeds, that file is moved to the final name, replacing an earlier conversion of the same source in one step. If the conversion fails or is stopped, the partial file is deleted and an existing output stays as it was.

### Stopping

Stop sends ffmpeg `SIGKILL`. With `SIGTERM`, ffmpeg handles the signal and exits normally with status 255, which looks the same as a failure. A process ended by `SIGKILL` reports an uncaught signal, so the app can tell a stop from an error. The partial file is then deleted.

When the app quits during a conversion, it kills ffmpeg, waits for it to exit and removes the partial file itself, since the app may be gone before the normal handler runs. Quitting or closing the window during a conversion asks first.

While files are being converted, the app keeps the Mac from going to sleep by itself.

### Finding ffmpeg

`ffmpegPath` uses the first executable it finds:

1. The copy bundled inside the app
2. `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/local/bin`, `/usr/bin`
3. The folders in `PATH`

The fixed folders are there because apps opened from Finder don't get the shell's `PATH`.

### Threading

- The model and the list items change only on the main thread.
- ffmpeg's output and exit handlers run on background threads. The model moves each callback to the main queue before touching any state.
- Thumbnails and file details load on a background queue, and so does the report that each conversion reads first.
- The last error line is shared between the stderr and exit handlers, so a lock protects it.

### Saved settings

Each setting is written to `UserDefaults` when it changes, under `quality`, `codec`, `fps`, `keepAudio`, `overwrite` and `outputDir`. A saved output folder that no longer exists is ignored at launch. The command line doesn't read these settings.

## Tests

```bash
tests/cli-test.sh
```

The script needs a built app, plus `ffmpeg` and `ffprobe` on the `PATH` (`brew install ffmpeg`). It generates short clips, converts them with the command line, and checks the output names, codecs, pixel format, frame size and rate, HDR, audio, metadata, exit codes, that source files and other videos are left alone, and that an earlier conversion survives a failed or interrupted conversion. It prints PASS or FAIL for each check and exits with an error if any fail. The window has no automated tests.

## Releases

Pushing a version tag starts the [release workflow](../.github/workflows/release.yml) on GitHub Actions:

```bash
git tag v1.2.0
```

```bash
git push origin v1.2.0
```

It builds the universal app on macOS 26, runs the tests, and publishes a release with the disk image, the ffmpeg source code and checksums. It then updates the Homebrew cask in [homebrew-tap](https://github.com/filipebatista/homebrew-tap) from the template in `Homebrew/videosmith.rb`. That needs a `HOMEBREW_TAP_TOKEN` secret in this repository with write access to the tap, and is skipped without it or while the repository is private. To try it without publishing, start the workflow by hand from the Actions tab. The files are then attached to the run.

To move to a newer ffmpeg, change the version, build paths and checksums in `fetch-ffmpeg.sh`, then update `ffmpeg-sources.txt`, `THIRD-PARTY-NOTICES.md` and `licenses/` to match.

## Project layout

```
Sources/              Swift source, see Architecture
Sources/Views/        SwiftUI views
Icon/AppIcon.icon     Layered icon for macOS 26
AppIcon.icns          Fallback icon, used when actool can't compile the layered one
tests/cli-test.sh     Command-line tests
docs/                 Website (index.html) and images for the README, and this document
build.sh              Builds, signs and installs the app
fetch-ffmpeg.sh       Downloads ffmpeg into vendor/
fetch-ffmpeg-source.sh, ffmpeg-sources.txt
                      Pack the source code of that ffmpeg build
bin/videosmith        The command that Homebrew adds to the PATH
Homebrew/             Template for the Homebrew cask
licenses/             License texts for ffmpeg and its libraries
.github/workflows/    Release workflow
build/, vendor/       Generated, not in git
```

## Known limitations

- **Crashes:** if the app itself crashes or is force-quit during a conversion, the hidden partial file can stay in the output folder. It is safe to delete.
- **AVFoundation:** lengths, tracks and thumbnails are read with synchronous calls that Apple deprecated in macOS 13 and later. Their async replacements would complicate the code while macOS 12 is supported.
- **Lost marks:** videos made with version 1.2.0 or earlier, and videos on disks that can't store extended attributes, count as any other video. They are never replaced, and are converted again when they are in a folder you add. The same happens after the original has been moved.

## ffmpeg and its license

The released app also includes [ffmpeg](https://ffmpeg.org), a separate program that Videosmith runs to do the conversion. The bundled build includes x264 and x265 and is under the [GNU GPL version 3 or later](../licenses/GPL-3.0.txt). [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md) lists its version, its libraries and their licenses. The source code for that exact build is attached to each release as `ffmpeg-<version>-source.tar`.

If you distribute the app with ffmpeg inside, the GPL applies to your copy of ffmpeg too: include its license and offer the matching source code, as the releases here do. See also [ffmpeg's license page](https://ffmpeg.org/legal.html).
