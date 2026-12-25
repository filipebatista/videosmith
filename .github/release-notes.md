**Videosmith makes your videos smaller, so they are easier to send, upload and store.** Drop in videos or whole folders, press Convert, and get MP4 files that play almost anywhere. It's free, and everything happens on your Mac.

## What it does

- Converts MOV, MP4, M4V, WebM and MKV videos to compact MP4 files
- Offers three quality levels, H.264 or H.265, and lower frame rates for screen recordings
- Shows the progress and how much space you saved
- Never overwrites your original videos, or any other video it didn't make
- Includes a `videosmith` command for the terminal when installed with Homebrew

## Install

You need macOS 12 or later, on Apple Silicon or Intel.

With [Homebrew](https://brew.sh):

```bash
brew install --cask filipebatista/tap/videosmith
```

Or download **Videosmith-{{version}}.dmg** below, open it and drag Videosmith to Applications.

### The first time you open it

Videosmith isn't notarized by Apple, so macOS blocks it once:

1. Open Videosmith and close the warning.
2. Go to **System Settings → Privacy & Security**, scroll down to the message about Videosmith and click **Open Anyway**.

If macOS still blocks it, or says the app is damaged, run this in Terminal and open Videosmith again. It removes the mark macOS puts on downloaded apps, and only affects Videosmith:

```bash
xattr -dr com.apple.quarantine /Applications/Videosmith.app
```

## Files

| File | What it is |
|---|---|
| `Videosmith-{{version}}.dmg` | The app. This is the only one you need. |
| `{{ffmpeg_source}}` | Source code of the bundled ffmpeg and its libraries, offered as its license requires |
| `SHA256SUMS` | Checksums of the files above |

## Learn more

[Website](https://filipebatista.github.io/videosmith/) · [Technical details](https://github.com/filipebatista/videosmith/blob/v{{version}}/docs/technical.md) · [Report a problem](https://github.com/filipebatista/videosmith/issues/new/choose)

Videosmith is under the Apache License 2.0. The app includes [ffmpeg](https://ffmpeg.org), under the GNU GPL version 3 or later. See the [third-party notices](https://github.com/filipebatista/videosmith/blob/v{{version}}/THIRD-PARTY-NOTICES.md).
