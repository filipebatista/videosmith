# Third-party notices

Videosmith's own code is under the [Apache License 2.0](LICENSE). Release builds of the app include a copy of ffmpeg. The website uses two fonts, Schibsted Grotesk and JetBrains Mono, under the SIL Open Font License; their license texts are in [`docs/assets/fonts`](docs/assets/fonts).

## ffmpeg

| | |
|---|---|
| **Version** | 9.1 |
| **License** | [GNU General Public License, version 3 or later](licenses/GPL-3.0.txt) |
| **Copyright** | © 2000–2026 the FFmpeg developers |
| **Binaries** | Static builds for macOS from [ffmpeg.martin-riedl.de](https://ffmpeg.martin-riedl.de), joined into one universal file and not otherwise changed |
| **In the app** | `Videosmith.app/Contents/MacOS/ffmpeg` |

ffmpeg is a separate program. Videosmith runs it as its own process and does not link to it. The build is configured with `--enable-gpl --enable-version3`, so the GPL covers the whole ffmpeg binary, including the libraries linked into it. ffmpeg comes with no warranty.

Videosmith is not affiliated with or endorsed by the FFmpeg project. FFmpeg is a trademark of Fabrice Bellard, originator of the FFmpeg project.

### Source code

Each [Videosmith release](https://github.com/filipebatista/videosmith/releases) that contains ffmpeg also has a file named `ffmpeg-9.1-source.tar`, next to the app. It holds the source code of ffmpeg and of the libraries below, plus the scripts used to build them. [`ffmpeg-sources.txt`](ffmpeg-sources.txt) lists where each file comes from, and `./fetch-ffmpeg-source.sh` downloads and packs them again.

The Rust packages that rav1e uses are listed with their exact versions in the `Cargo.lock` file of its source, and are available from [crates.io](https://crates.io).

### Libraries linked into ffmpeg

The license texts and copyright notices are in [`licenses/ffmpeg-components.txt`](licenses/ffmpeg-components.txt).

| Library | Version | License |
|---|---|---|
| [x264](https://www.videolan.org/developers/x264.html) | 0.165 (`0480cb05`) | GPL 2.0 or later |
| [x265](https://www.videolan.org/developers/x265.html) | 4.2 | GPL 2.0 or later |
| [aom](https://aomedia.googlesource.com/aom/) | 3.15.3 | BSD 2-Clause, AOM Patent License |
| [dav1d](https://code.videolan.org/videolan/dav1d) | 1.5.4 | BSD 2-Clause |
| [fontconfig](https://www.freedesktop.org/wiki/Software/fontconfig/) | 2.17.1 | MIT-style |
| [FreeType](https://freetype.org) | 2.13.0 | FreeType License |
| [FriBidi](https://github.com/fribidi/fribidi) | 1.0.18 | LGPL 2.1 or later |
| [HarfBuzz](https://github.com/harfbuzz/harfbuzz) | 14.4.0 | Old MIT |
| [LAME](https://lame.sourceforge.io) | 4.0 | LGPL 2 or later |
| [libass](https://github.com/libass/libass) | 0.17.5 | ISC |
| [libbluray](https://www.videolan.org/developers/libbluray.html) | 1.5.0 | LGPL 2.1 or later |
| [libklvanc](https://github.com/stoth68000/libklvanc) | 1.7.0 | LGPL 2.1 |
| [libogg](https://xiph.org/ogg/) | 1.3.6 | BSD 3-Clause |
| [libtheora](https://www.theora.org) | 1.2.0 | BSD 3-Clause |
| [libvmaf](https://github.com/Netflix/vmaf) | 3.2.1 | BSD 2-Clause plus Patent |
| [libvorbis](https://xiph.org/vorbis/) | 1.3.7 | BSD 3-Clause |
| [libvpx](https://www.webmproject.org) | 1.17.0 | BSD 3-Clause |
| [libwebp](https://developers.google.com/speed/webp) | 1.6.0 | BSD 3-Clause |
| [libxml2](https://gitlab.gnome.org/GNOME/libxml2) | 2.15.4 | MIT |
| [OpenH264](https://www.openh264.org) | 2.6.0 | BSD 2-Clause |
| [OpenJPEG](https://www.openjpeg.org) | 2.5.4 | BSD 2-Clause |
| [OpenSSL](https://www.openssl.org) | 3.6.5 | Apache 2.0 |
| [Opus](https://opus-codec.org) | 1.6.1 | BSD 3-Clause |
| [rav1e](https://github.com/xiph/rav1e) | 0.8.1 | BSD 2-Clause, AOM Patent License |
| [Snappy](https://github.com/google/snappy) | 1.2.2 | BSD 3-Clause |
| [SRT](https://github.com/Haivision/srt) | 1.5.7 | MPL 2.0 |
| [SVT-AV1](https://gitlab.com/AOMediaCodec/SVT-AV1) | 4.2.0 | BSD 3-Clause Clear, AOM Patent License |
| [VVenC](https://github.com/fraunhoferhhi/vvenc) | 1.14.0 | BSD 3-Clause Clear |
| [zimg](https://github.com/sekrit-twc/zimg) | 3.0.6 | WTFPL 2 |
| [zlib](https://www.zlib.net) | 1.3.2 | zlib |
| [zvbi](https://sourceforge.net/projects/zapping/) | 0.2.35 | LGPL 2 or later, some parts GPL 2 or later |
