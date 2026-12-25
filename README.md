<p align="center">
  <img src="docs/icon.png" width="128" alt="Videosmith icon">
</p>

<h1 align="center">Videosmith</h1>

<p align="center">
  <a href="https://filipebatista.github.io/videosmith/">Website</a> ·
  <a href="https://github.com/filipebatista/videosmith/releases/latest">Download</a> ·
  <a href="docs/technical.md">Technical details</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="LICENSE">Apache 2.0</a>
</p>

Videosmith makes your videos smaller, so they are easier to send, upload and store. Drop them in, press **Convert**, and you get MP4 files that play almost anywhere. It's free, and everything happens on your Mac.

![Three converted videos in Videosmith](docs/screenshot-done.png)

## What it does

- Converts MOV, MP4, M4V, WebM and MKV videos, one at a time or whole folders at once.
- Shows the progress and how much space you saved.
- Never overwrites your original videos, or any other video it didn't make.
- Keeps the recording date and location.
- Lets you stop and carry on later with the files that are left.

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

If macOS still blocks it, or says the app is damaged, run this in Terminal and open Videosmith again. It removes the mark macOS puts on downloaded apps, and only affects Videosmith:

```bash
xattr -dr com.apple.quarantine /Applications/Videosmith.app
```

On older versions of macOS, you can instead Control-click the app and choose **Open**.

## How to use it

1. Drop videos or folders on the window, or click **Choose Files…**.
2. Pick a quality. **Balanced** suits most videos.
3. Press **Convert**. The new files are saved next to the originals, unless you choose another folder.

The other settings are optional:

| Setting | When to change it |
|---|---|
| **Quality** | **Smaller** for the smallest files, **Best** for the sharpest picture. |
| **Format** | **H.264** plays everywhere. **H.265** makes even smaller files for Apple devices and most recent hardware. |
| **Frame rate** | Lower it to 15 fps to shrink screen recordings. |
| **Keep audio** | Turn it off if you don't need the sound. |
| **Replace existing files** | Replaces only earlier conversions of the same video. Turn it off to skip videos you have already converted. |

## More

- [Technical details](docs/technical.md): the command line, building from source, how the app works, and known limitations.
- [Contributing](CONTRIBUTING.md): bug reports, ideas and pull requests are welcome.

## License

Videosmith is under the [Apache License 2.0](LICENSE). It includes [ffmpeg](https://ffmpeg.org), which does the converting and is under the [GNU GPL version 3 or later](licenses/GPL-3.0.txt). See the [third-party notices](THIRD-PARTY-NOTICES.md).

## Author

Filipe Baptista
