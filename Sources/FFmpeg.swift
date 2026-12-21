import AppKit
import Foundation

/// Finds ffmpeg: a copy bundled inside the app first, then the usual install
/// locations, then PATH. Apps opened from Finder don't get the shell's PATH.
func ffmpegPath() -> String? {
    var candidates: [String] = []
    if let bundled = Bundle.main.url(forAuxiliaryExecutable: "ffmpeg") {
        candidates.append(bundled.path)
    }
    candidates += ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg",
                   "/opt/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
    let pathDirs = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
    candidates += pathDirs.map { "\($0)/ffmpeg" }
    return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
}

let ffmpegMissingMessage = "ffmpeg not found. Install it with Homebrew: brew install ffmpeg"

/// How a conversion ended.
enum Outcome { case done, failed, skipped, cancelled }

/// Stops ffmpeg with SIGKILL. On SIGTERM ffmpeg exits normally with status 255,
/// which would look like a failure instead of a cancel.
func forceStop(_ p: Process?) {
    guard let p = p, p.isRunning else { return }
    kill(p.processIdentifier, SIGKILL)
}

/// The complete ffmpeg command line for one conversion.
/// `output` is the partial file, so ffmpeg may always replace what is there.
func ffmpegArguments(input: URL, output: URL, options: Options, reportProgress: Bool = false) -> [String] {
    var args = ["-hide_banner", "-loglevel", "error"]
    if reportProgress { args += ["-progress", "pipe:1", "-nostats"] }
    args += ["-y", "-fflags", "+genpts", "-i", input.path, "-map", "0:v:0"]
    if options.keepAudio { args += ["-map", "0:a:0?"] }
    args += ["-c:v", options.codec.encoder,
             "-preset", options.preset,
             "-crf", String(options.crf ?? options.codec.defaultCRF),
             "-pix_fmt", "yuv420p"]   // 8-bit 4:2:0 so QuickTime and iOS can play it
    if options.codec == .h265 { args += ["-tag:v", "hvc1"] }  // needed for Apple players
    if let fps = options.fps { args += ["-r", String(fps)] }
    args += options.keepAudio ? ["-c:a", "aac", "-b:a", "128k"] : ["-an"]
    args += ["-movflags", "+faststart", output.path]
    return args
}

/// A value shared between threads.
final class Locked<Value> {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

/// Key of the "-progress" line holding the position in the output, in microseconds.
private let progressTimeKey = "out_time_us="

/// Moves the finished partial file to its final name, replacing an existing file
/// in one step. Without `overwrite`, it throws if a file is already there.
private func moveIntoPlace(_ partial: URL, to output: URL, overwrite: Bool) throws {
    let fm = FileManager.default
    if overwrite && fm.fileExists(atPath: output.path) {
        _ = try fm.replaceItemAt(output, withItemAt: partial)
    } else {
        try fm.moveItem(at: partial, to: output)
    }
}

/// Runs one conversion. ffmpeg writes to a partial file, which takes the final name
/// only on success, so an existing output survives a failure or a stop. Callbacks are called on arbitrary threads.
/// `progress` gets 0...1 when `duration` is known.
/// Returns the running process so the caller can cancel it with forceStop().
@discardableResult
func runConversion(input: URL, options: Options, batch: [URL] = [],
                   duration: Double? = nil,
                   progress: ((Double) -> Void)? = nil,
                   log: @escaping (String) -> Void,
                   completion: @escaping (Outcome, String) -> Void) -> Process? {
    let out = outputURL(for: input, options: options, batch: batch)
    if FileManager.default.fileExists(atPath: out.path) && !options.overwrite {
        completion(.skipped, "Skipped, \(out.lastPathComponent) already exists")
        return nil
    }
    guard let ffmpeg = ffmpegPath() else {
        completion(.failed, ffmpegMissingMessage)
        return nil
    }
    let partial = partialURL(for: out)
    let wantsProgress = progress != nil && duration != nil
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: ffmpeg)
    proc.arguments = ffmpegArguments(input: input, output: partial, options: options,
                                     reportProgress: wantsProgress)

    // stderr: error messages for the log. The last line explains a failure.
    let errPipe = Pipe()
    let lastError = Locked("")
    proc.standardError = errPipe
    errPipe.fileHandleForReading.readabilityHandler = { fh in
        let data = fh.availableData
        if data.isEmpty {   // EOF: stop, or the handler keeps firing
            fh.readabilityHandler = nil
            return
        }
        guard let s = String(data: data, encoding: .utf8), !s.isEmpty else { return }
        if let line = s.split(whereSeparator: \.isNewline).last { lastError.value = String(line) }
        log(s)
    }

    // stdout: "-progress" key=value lines, e.g. out_time_us=1234567.
    let outPipe = Pipe()
    proc.standardOutput = wantsProgress ? outPipe : FileHandle.nullDevice
    if wantsProgress, let progress = progress, let duration = duration {
        var buffer = ""
        outPipe.fileHandleForReading.readabilityHandler = { fh in
            let data = fh.availableData
            if data.isEmpty {
                fh.readabilityHandler = nil
                return
            }
            buffer += String(decoding: data, as: UTF8.self)
            while let nl = buffer.firstIndex(of: "\n") {
                let line = buffer[..<nl]
                if line.hasPrefix(progressTimeKey), let us = Double(line.dropFirst(progressTimeKey.count)) {
                    progress(min(max(us / 1_000_000 / duration, 0), 1))
                }
                buffer.removeSubrange(...nl)
            }
        }
    }

    proc.terminationHandler = { p in
        errPipe.fileHandleForReading.readabilityHandler = nil
        outPipe.fileHandleForReading.readabilityHandler = nil
        if p.terminationReason == .exit && p.terminationStatus == 0 {
            do {
                try moveIntoPlace(partial, to: out, overwrite: options.overwrite)
                completion(.done, "Saved \(out.path)")
            } catch {
                try? FileManager.default.removeItem(at: partial)
                completion(.failed, "Could not save \(out.lastPathComponent): \(error.localizedDescription)")
            }
            return
        }
        try? FileManager.default.removeItem(at: partial)
        if p.terminationReason == .uncaughtSignal {
            completion(.cancelled, "Stopped")
        } else {
            let last = lastError.value
            completion(.failed, last.isEmpty ? "ffmpeg exited with status \(p.terminationStatus)" : last)
        }
    }
    do {
        try proc.run()
    } catch {
        completion(.failed, "Could not start ffmpeg: \(error.localizedDescription)")
        return nil
    }
    return proc
}

/// Duration and frame size from ffmpeg's own report, for files AVFoundation
/// can't read (WebM, MKV).
func ffmpegProbe(_ url: URL) -> (duration: Double?, size: String?) {
    guard let ffmpeg = ffmpegPath() else { return (nil, nil) }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: ffmpeg)
    proc.arguments = ["-hide_banner", "-i", url.path]   // prints info, then exits with an error
    let pipe = Pipe()
    proc.standardError = pipe
    proc.standardOutput = FileHandle.nullDevice
    guard (try? proc.run()) != nil else { return (nil, nil) }
    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    proc.waitUntilExit()

    var duration: Double?
    if let r = text.range(of: #"Duration: (\d+):(\d+):(\d+(?:\.\d+)?)"#, options: .regularExpression) {
        let parts = text[r].dropFirst("Duration: ".count).split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { duration = parts[0] * 3600 + parts[1] * 60 + parts[2] }
    }
    var size: String?
    if let videoLine = text.split(separator: "\n").first(where: { $0.contains("Video:") }),
       let r = videoLine.range(of: #"\b\d{2,5}x\d{2,5}\b"#, options: .regularExpression) {
        size = videoLine[r].replacingOccurrences(of: "x", with: "×")
    }
    return (duration, size)
}

/// A frame from the video, for files AVFoundation can't read.
func ffmpegThumbnail(_ url: URL) -> NSImage? {
    guard let ffmpeg = ffmpegPath() else { return nil }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: ffmpeg)
    proc.arguments = ["-v", "error", "-i", url.path, "-vf", "thumbnail=30,scale=\(thumbnailMaxSize):-2",
                      "-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "-"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    guard (try? proc.run()) != nil else { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    return data.isEmpty ? nil : NSImage(data: data)
}
