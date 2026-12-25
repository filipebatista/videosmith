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

/// HDR to standard BT.709 color. Mid-tones keep their brightness and highlights are compressed.
private let toneMapFilter = "zscale=t=linear:npl=203,format=gbrpf32le,zscale=p=bt709,"
    + "tonemap=mobius:desat=0,zscale=t=bt709:m=bt709:r=tv"

/// Whether ffmpeg has the zscale filter. The bundled one does; an installed one may not.
private let canToneMap: Bool = {
    guard let text = ffmpegOutput(["-hide_banner", "-h", "filter=zscale"]) else { return false }
    return !text.contains("Unknown filter")
}()

/// The complete ffmpeg command line for one conversion.
/// `output` is the partial file, so ffmpeg may always replace what is there.
func ffmpegArguments(input: URL, output: URL, options: Options, source: SourceInfo,
                     reportProgress: Bool = false) -> [String] {
    // -nostdin: otherwise ffmpeg reads the terminal or a script's input, and a "q" ends the video early.
    var args = ["-hide_banner", "-nostdin", "-loglevel", "error"]
    if reportProgress { args += ["-progress", "pipe:1", "-nostats"] }
    args += ["-y", "-fflags", "+genpts", "-i", input.path, "-map", "0:v:0"]
    if options.keepAudio { args += ["-map", "0:a:0?"] }
    // H.265 keeps HDR in 10 bits. H.264 players expect standard color, so HDR is converted.
    let keepHDR = source.isHDR && options.codec == .h265
    var filters = ["crop=trunc(iw/2)*2:trunc(ih/2)*2"]   // 4:2:0 needs an even width and height
    if source.isHDR && !keepHDR && canToneMap { filters.append(toneMapFilter) }
    args += ["-vf", filters.joined(separator: ",")]
    args += ["-c:v", options.codec.encoder,
             "-preset", options.preset,
             "-crf", String(options.crf ?? options.codec.defaultCRF),
             // 4:2:0 so QuickTime and iOS can play it, in 8 bits except for HDR
             "-pix_fmt", keepHDR ? "yuv420p10le" : "yuv420p"]
    if options.codec == .h265 { args += ["-tag:v", "hvc1"] }  // needed for Apple players
    if let fps = options.fps { args += ["-r", String(fps)] }
    args += options.keepAudio ? ["-c:a", "aac", "-b:a", "128k"] : ["-an"]
    // Asking for the metadata by name also keeps the recording date, which ffmpeg drops by default.
    // Apple's own tags, such as the location, need use_metadata_tags. Other files do without it,
    // because it stores common tags such as the title where fewer players look.
    args += ["-map_metadata", "0",
             "-movflags", source.hasAppleTags ? "+faststart+use_metadata_tags" : "+faststart", output.path]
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

/// Marks the finished partial file as made from `input`, gives it the source's creation
/// date and moves it to its final name. With `overwrite`, it replaces an earlier conversion
/// of the same source in one step. It throws if any other file is there.
private func moveIntoPlace(_ partial: URL, to output: URL, input: URL, overwrite: Bool) throws {
    let fm = FileManager.default
    markAsConverted(partial, from: input)
    if let created = try? fm.attributesOfItem(atPath: input.path)[.creationDate] as? Date {
        try? fm.setAttributes([.creationDate: created], ofItemAtPath: partial.path)
    }
    if overwrite && isConvertedVideo(output, from: input) {
        if rename(partial.path, output.path) != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    } else {
        try fm.moveItem(at: partial, to: output)
    }
}

/// Runs one conversion. ffmpeg writes to a partial file, which takes the final name
/// only on success, so an existing output survives a failure or a stop. `out` comes from
/// outputURL() and `source` from ffmpegProbe(). Callbacks are called on arbitrary threads.
/// `progress` gets 0...1 when `duration` is known.
/// Returns the running process so the caller can cancel it with forceStop().
@discardableResult
func runConversion(input: URL, output out: URL, options: Options, source: SourceInfo,
                   duration: Double? = nil,
                   progress: ((Double) -> Void)? = nil,
                   log: @escaping (String) -> Void,
                   completion: @escaping (Outcome, String) -> Void) -> Process? {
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
    proc.arguments = ffmpegArguments(input: input, output: partial, options: options, source: source,
                                     reportProgress: wantsProgress)

    proc.standardInput = FileHandle.nullDevice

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
                try moveIntoPlace(partial, to: out, input: input, overwrite: options.overwrite)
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

/// What a conversion needs to know about its source.
struct SourceInfo {
    var duration: Double?       // seconds
    var size: String?           // e.g. "1920×1080"
    var isHDR = false
    var hasAppleTags = false    // QuickTime metadata, as in iPhone videos
}

/// Runs ffmpeg and returns what it prints to stderr.
private func ffmpegOutput(_ arguments: [String]) -> String? {
    guard let ffmpeg = ffmpegPath() else { return nil }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: ffmpeg)
    proc.arguments = arguments
    let pipe = Pipe()
    proc.standardInput = FileHandle.nullDevice
    proc.standardOutput = FileHandle.nullDevice
    proc.standardError = pipe
    guard (try? proc.run()) != nil else { return nil }
    let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    proc.waitUntilExit()
    return text
}

/// Details of a video from ffmpeg's own report.
func ffmpegProbe(_ url: URL) -> SourceInfo {
    var info = SourceInfo()
    // -i alone prints the report, then exits with an error.
    guard let text = ffmpegOutput(["-hide_banner", "-nostdin", "-i", url.path]) else { return info }
    if let r = text.range(of: #"Duration: (\d+):(\d+):(\d+(?:\.\d+)?)"#, options: .regularExpression) {
        let parts = text[r].dropFirst("Duration: ".count).split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { info.duration = parts[0] * 3600 + parts[1] * 60 + parts[2] }
    }
    if let videoLine = text.split(separator: "\n").first(where: { $0.contains("Video:") }) {
        if let r = videoLine.range(of: #"\b\d{2,5}x\d{2,5}\b"#, options: .regularExpression) {
            info.size = videoLine[r].replacingOccurrences(of: "x", with: "×")
        }
        // The two HDR transfer functions: HLG (iPhone) and PQ (HDR10, Dolby Vision).
        info.isHDR = videoLine.contains("arib-std-b67") || videoLine.contains("smpte2084")
    }
    info.hasAppleTags = text.contains("com.apple.quicktime.")
    return info
}

/// A frame from the video, for files AVFoundation can't read.
func ffmpegThumbnail(_ url: URL) -> NSImage? {
    guard let ffmpeg = ffmpegPath() else { return nil }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: ffmpeg)
    proc.arguments = ["-v", "error", "-i", url.path, "-vf", "thumbnail=30,scale=\(thumbnailMaxSize):-2",
                      "-frames:v", "1", "-f", "image2pipe", "-c:v", "png", "-"]
    let pipe = Pipe()
    proc.standardInput = FileHandle.nullDevice
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    guard (try? proc.run()) != nil else { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    return data.isEmpty ? nil : NSImage(data: data)
}
