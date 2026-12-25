import Foundation

/// Whether the extension is one of the supported input types.
func isVideoFile(_ url: URL) -> Bool {
    videoExtensions.contains(url.pathExtension.lowercased())
}

/// Expands folders into the video files they directly contain; keeps other paths as they are.
/// Hidden files and videos the app made earlier are left out of folders.
func expandInputs(_ urls: [URL]) -> [URL] {
    var result: [URL] = []
    for u in urls {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: u.path)) ?? []
            for name in names.sorted() {
                let f = u.appendingPathComponent(name)
                if isVideoFile(f) && !name.hasPrefix(".") && !isConvertedVideo(f) { result.append(f) }
            }
        } else {
            result.append(u)
        }
    }
    return result
}

/// Whether two URLs point at the same file path.
func samePath(_ a: URL, _ b: URL) -> Bool {
    // macOS volumes are usually case-insensitive, so compare without case.
    a.standardizedFileURL.path.lowercased() == b.standardizedFileURL.path.lowercased()
}

/// Hidden file that ffmpeg writes to, in the same folder as `output` so that the
/// finished video can be moved into place in one step. The process ID keeps two
/// running copies of the app apart; each copy converts one file at a time.
func partialURL(for output: URL) -> URL {
    let name = ".videosmith-partial-\(ProcessInfo.processInfo.processIdentifier).mp4"
    return output.deletingLastPathComponent().appendingPathComponent(name)
}

/// Extended attribute on the videos the app makes. Its value identifies the source file.
private let sourceMarkName = "com.filipebaptista.videosmith.source"

/// Identifies `source` by a hash (FNV-1a) of its path, so that the path itself isn't stored.
private func sourceMark(for source: URL) -> String {
    let path = source.standardizedFileURL.path.lowercased()
    let hash = path.utf8.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    return String(hash, radix: 16)
}

/// Records on `file` that the app made it from `source`. On a disk that can't store
/// the mark, the file is later treated like any other video and never replaced.
func markAsConverted(_ file: URL, from source: URL) {
    let mark = Array(sourceMark(for: source).utf8)
    _ = setxattr(file.path, sourceMarkName, mark, mark.count, 0, 0)
}

private func readSourceMark(_ file: URL) -> String? {
    var buffer = [UInt8](repeating: 0, count: 64)
    let length = getxattr(file.path, sourceMarkName, &buffer, buffer.count, 0, 0)
    return length > 0 ? String(decoding: buffer[..<length], as: UTF8.self) : nil
}

/// Whether the app made this file.
func isConvertedVideo(_ file: URL) -> Bool { readSourceMark(file) != nil }

/// Whether the app made this file from `source`, so that a new conversion may replace it.
func isConvertedVideo(_ file: URL, from source: URL) -> Bool {
    readSourceMark(file) == sourceMark(for: source)
}

/// Output path for `input`. `batch` is every file being converted together, so that
/// clip.mov and clip.webm don't both write clip.mp4, and an .mp4 source never
/// overwrites itself.
///
/// The path is free, or holds an earlier conversion of the same source. Without
/// `overwrite` it can also hold a video of unknown origin, which means "skip".
func outputURL(for input: URL, options: Options, batch: [URL] = []) -> URL {
    func plainOutput(_ u: URL) -> URL {
        let dir = options.outputDir ?? u.deletingLastPathComponent()
        return dir.appendingPathComponent(u.deletingPathExtension().lastPathComponent + ".mp4")
    }
    func isUsable(_ out: URL) -> Bool {
        if samePath(out, input) { return false }
        guard FileManager.default.fileExists(atPath: out.path) else { return true }
        if options.overwrite {
            return isConvertedVideo(out, from: input) && !batch.contains { samePath($0, out) }
        }
        return isConvertedVideo(out, from: input) || !isConvertedVideo(out)
    }
    let stem = input.deletingPathExtension().lastPathComponent
    let dir = options.outputDir ?? input.deletingLastPathComponent()
    let plain = plainOutput(input)
    let clashes = batch.contains { !samePath($0, input) && samePath(plainOutput($0), plain) }
    let first = clashes ? dir.appendingPathComponent("\(stem)-\(input.pathExtension.lowercased()).mp4") : plain
    if isUsable(first) { return first }
    var number = 1
    while true {
        let suffix = number == 1 ? "converted" : "converted-\(number)"
        let out = dir.appendingPathComponent("\(stem)-\(suffix).mp4")
        if isUsable(out) { return out }
        number += 1
    }
}
