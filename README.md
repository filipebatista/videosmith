<p align="center">
  <img src="docs/icon.png" width="128" alt="Videosmith icon">
</p>

<h1 align="center">Videosmith</h1>

<p align="center">
  <a href="https://filipebatista.github.io/videosmith/">Website</a> ·
  <a href="https://github.com/filipebatista/videosmith/releases/latest">Download</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="LICENSE">Apache 2.0</a>
</p>

Videosmith is a small macOS app that turns videos into compact MP4 files that play almost anywhere. Drop in files or folders, pick a quality and press Convert. The work is done by [ffmpeg](https://ffmpeg.org), which is bundled inside the app.

![Three converted videos in Videosmith](docs/screenshot-done.png)

<details>
<summary>The empty window</summary>

![Videosmith waiting for files](docs/screenshot-empty.png)

</details>

## Features

- Drag and drop files or whole folders, use the file picker, or drop files on the Dock icon.
- Convert a list of files one after another, with progress for each file and for the whole run.
- See a thumbnail, frame size and length for each file, and how much space the conversion saved.
- Stop at any time, then press Convert to continue with the remaining files.
- Source files are never overwritten, and an existing output is replaced only once its new version is complete.
- Settings are remembered between launches.
- A command-line mode for scripts.

## Formats

| | |
|---|---|
| **Input** | `.mov`, `.mp4`, `.m4v`, `.webm`, `.mkv` |
| **Output** | `.mp4` with H.264 or H.265 video (8-bit 4:2:0) and AAC audio at 128 kbit/s |

Only the first video track and the first audio track are converted. Folders are searched one level deep.

## Settings

| Setting | What it does |
|---|---|
| **Quality** | Smaller, Balanced (default) or Best. Sets the CRF value, shown below. |
| **Format** | H.264 (default) plays everywhere. H.265 is about 40% smaller at similar quality and plays on Apple devices and most recent hardware. |
| **Frame rate** | Original (default), 30, 24, 15 or 10 fps. Lower rates make smaller files; 10–15 fps works well for screen recordings. |
| **Keep audio** | On by default. When off, the output has no audio track. |
| **Replace existing files** | On by default. When off, files whose output already exists are skipped. |
| **Save to** | Next to the original (default), or a folder you choose. |

CRF is the encoder's constant-quality setting. Lower values mean better quality and larger files. The two encoders use different scales, so each has its own values:

| Quality | H.264 (x264) | H.265 (x265) |
|---|---|---|
| Smaller | 28 | 33 |
| Balanced | 23 | 28 |
| Best | 19 | 24 |

## Install

Requires macOS 12 or later, on Apple Silicon or Intel.

With [Homebrew](https://brew.sh), which also adds the `videosmith` command:

```bash
brew install --cask filipebatista/tap/videosmith
```

Or by hand: download the `.dmg` file from the [latest release](https://github.com/filipebatista/videosmith/releases/latest), open it and drag Videosmith to Applications.

Then, either way:

1. Open Videosmith. The app isn't notarized by Apple, so macOS blocks it the first time.
2. Go to **System Settings → Privacy & Security**, scroll down to the message about Videosmith and click **Open Anyway**. You only need to do this once.

On older versions of macOS, you can instead Control-click the app and choose **Open**.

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
- **`fetch-ffmpeg-source.sh`** packs the source code of that ffmpeg build into `build/`, about 290 MB. Only releases need it, see [Licensing](#licensing).

The version number comes from the latest git tag, or from `VERSION` when it is set.

There is no Xcode project and there are no package dependencies. The scripts call `swiftc` directly.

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
| `--no-overwrite` | Skip files whose output already exists |
| `-h`, `--help` | Show the usage text |

Exit codes: `0` when every file was converted or skipped, `1` when a conversion failed, `2` for bad arguments or when ffmpeg is missing. Ctrl-C stops the conversion and exits with `130`. Errors go to stderr.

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

ffmpeg runs with `-progress pipe:1`, which writes `key=value` lines to stdout. Videosmith reads `out_time_us`, the position in the output, and divides it by the length of the source. The length comes from AVFoundation, or from ffmpeg's own report for WebM and MKV. If neither knows it, the progress bar is indeterminate.

### Output names

`outputURL` in `FileNaming.swift` picks the name, looking at every file in the list:

| Case | Example | Output |
|---|---|---|
| Normal | `clip.mov` | `clip.mp4` |
| Two files would get the same name | `clip.mov` and `clip.webm` | `clip-mov.mp4` and `clip-webm.mp4` |
| The output would overwrite its own source | `clip.mp4` | `clip-converted.mp4` |

Paths are compared without case, because macOS volumes usually ignore it.

### Saving

ffmpeg writes to a hidden file named `.videosmith-partial-<process ID>.mp4` in the output folder. When it succeeds, that file is moved to the final name, replacing any existing file in one step. If the conversion fails or is stopped, the partial file is deleted and an existing output stays as it was.

### Stopping

Stop sends ffmpeg `SIGKILL`. With `SIGTERM`, ffmpeg handles the signal and exits normally with status 255, which looks the same as a failure. A process ended by `SIGKILL` reports an uncaught signal, so the app can tell a stop from an error. The partial file is then deleted.

When the app quits during a conversion, it kills ffmpeg, waits for it to exit and removes the partial file itself, since the app may be gone before the normal handler runs.

### Finding ffmpeg

`ffmpegPath` uses the first executable it finds:

1. The copy bundled inside the app
2. `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/local/bin`, `/usr/bin`
3. The folders in `PATH`

The fixed folders are there because apps opened from Finder don't get the shell's `PATH`.

### Threading

- The model and the list items change only on the main thread.
- ffmpeg's output and exit handlers run on background threads. The model moves each callback to the main queue before touching any state.
- Thumbnails and file details load on a background queue.
- The last error line is shared between the stderr and exit handlers, so a lock protects it.

### Saved settings

Each setting is written to `UserDefaults` when it changes, under `quality`, `codec`, `fps`, `keepAudio`, `overwrite` and `outputDir`. A saved output folder that no longer exists is ignored at launch. The command line doesn't read these settings.

## Tests

```bash
tests/cli-test.sh
```

The script needs a built app, plus `ffmpeg` and `ffprobe` on the `PATH` (`brew install ffmpeg`). It generates short clips, converts them with the command line, and checks the output names, codecs, pixel format, frame rate, audio, exit codes, that source files are left alone, and that an existing output survives a failed or interrupted conversion. It prints PASS or FAIL for each check and exits with an error if any fail. The window has no automated tests.

## Releases

Pushing a version tag starts the [release workflow](.github/workflows/release.yml) on GitHub Actions:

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
docs/                 Website (index.html) and images for this README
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
- **Slow files:** if you press Convert before a file's details have loaded, its length is read on the main thread, which can briefly freeze the window.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Licensing

Videosmith's own code is under the [Apache License 2.0](LICENSE).

The released app also includes [ffmpeg](https://ffmpeg.org), a separate program that Videosmith runs to do the conversion. The bundled build includes x264 and x265 and is under the [GNU GPL version 3 or later](licenses/GPL-3.0.txt). [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) lists its version, its libraries and their licenses. The source code for that exact build is attached to each release as `ffmpeg-<version>-source.tar`.

If you distribute the app with ffmpeg inside, the GPL applies to your copy of ffmpeg too: include its license and offer the matching source code, as the releases here do. See also [ffmpeg's license page](https://ffmpeg.org/legal.html).

## Author

Filipe Baptista
