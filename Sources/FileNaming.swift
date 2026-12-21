import Foundation

/// Whether the extension is one of the supported input types.
func isVideoFile(_ url: URL) -> Bool {
    videoExtensions.contains(url.pathExtension.lowercased())
}

/// Expands folders into the video files they directly contain; keeps other paths as they are.
func expandInputs(_ urls: [URL]) -> [URL] {
    var result: [URL] = []
    for u in urls {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: u.path)) ?? []
            for name in names.sorted() {
                let f = u.appendingPathComponent(name)
                if isVideoFile(f) { result.append(f) }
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

/// Output path for `input`. `batch` is every file being converted together, so that
/// clip.mov and clip.webm don't both write clip.mp4, and an .mp4 source never
/// overwrites itself.
func outputURL(for input: URL, options: Options, batch: [URL] = []) -> URL {
    func plainOutput(_ u: URL) -> URL {
        let dir = options.outputDir ?? u.deletingLastPathComponent()
        return dir.appendingPathComponent(u.deletingPathExtension().lastPathComponent + ".mp4")
    }
    let stem = input.deletingPathExtension().lastPathComponent
    let dir = options.outputDir ?? input.deletingLastPathComponent()
    var out = plainOutput(input)
    let clashes = batch.contains { !samePath($0, input) && samePath(plainOutput($0), out) }
    if clashes {
        out = dir.appendingPathComponent("\(stem)-\(input.pathExtension.lowercased()).mp4")
    }
    if samePath(out, input) {
        out = dir.appendingPathComponent("\(stem)-converted.mp4")
    }
    return out
}
