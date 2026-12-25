import Foundation

// Command-line mode, for scripting and testing: Videosmith --cli file...

let cliUsage = """
Usage: Videosmith --cli [options] <file-or-folder>...
  -o, --output DIR    write files to DIR (default: next to each source)
  --fps N|original    frame rate (default: original)
  --codec h264|h265   video codec (default: h264)
  --quality Q         smaller, balanced or best (default: balanced)
  --crf N             exact quality, lower is better (overrides --quality)
  --preset P          x264/x265 preset (default: slow)
  --no-audio          drop the audio track
  --no-overwrite      skip files that already have a converted copy

"""

/// Prints a line to stdout, or to stderr when it reports an error.
private func printLine(_ message: String, isError: Bool = false) {
    write(message + "\n", to: isError ? .standardError : .standardOutput)
}

private func write(_ text: String, to handle: FileHandle) {
    handle.write(Data(text.utf8))
}

/// Shared with the signal handlers: the running ffmpeg, and the signal that asked us to stop.
private let currentProcess = Locked<Process?>(nil)
private let stopSignal = Locked<Int32?>(nil)
private var signalSources: [DispatchSourceSignal] = []
private var sleepBlocker: NSObjectProtocol?   // keeps the Mac awake until the process exits

/// On Ctrl-C or a request to terminate, stops ffmpeg. The loop in runCLI() then
/// exits, after the partial file has been removed as for any stopped conversion.
private func stopOnSignals() {
    for sig in [SIGINT, SIGTERM] {
        signal(sig, SIG_IGN)   // the source below handles it instead
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .global())
        source.setEventHandler {
            stopSignal.value = sig
            forceStop(currentProcess.value)
        }
        source.resume()
        signalSources.append(source)
    }
}

/// Parses the arguments, converts the files one after another, and exits with
/// 0 (all done or skipped), 1 (a conversion failed) or 2 (bad arguments or no ffmpeg).
func runCLI() -> Never {
    var args = Array(CommandLine.arguments.dropFirst())
    if let i = args.firstIndex(of: "--cli") { args.remove(at: i) }
    var options = Options()
    var quality = Quality.balanced
    var paths: [String] = []
    func fail(_ msg: String) -> Never {
        write("\(msg)\n\n\(cliUsage)", to: .standardError)
        exit(2)
    }
    var i = 0
    func value(_ flag: String) -> String {
        i += 1
        guard i < args.count else { fail("Missing value for \(flag)") }
        return args[i]
    }
    while i < args.count {
        let a = args[i]
        switch a {
        case "-o", "--output":
            options.outputDir = URL(fileURLWithPath: value(a))
        case "--fps":
            let v = value(a)
            if v.lowercased() == "original" {
                options.fps = nil
            } else if let n = Int(v), n > 0 {
                options.fps = n
            } else {
                fail("Invalid --fps: \(v)")
            }
        case "--codec":
            let v = value(a).lowercased()
            guard let c = Codec(rawValue: v) else { fail("Invalid --codec: \(v)") }
            options.codec = c
        case "--quality":
            let v = value(a).lowercased()
            guard let q = Quality(rawValue: v) else { fail("Invalid --quality: \(v)") }
            quality = q
        case "--preset":
            let v = value(a)
            guard presets.contains(v) else { fail("Invalid --preset: \(v)") }
            options.preset = v
        case "--crf":
            let v = value(a)
            guard let n = Int(v), (0...51).contains(n) else { fail("Invalid --crf: \(v)") }
            options.crf = n
        case "--no-audio":
            options.keepAudio = false
        case "--no-overwrite":
            options.overwrite = false
        case "-h", "--help":
            write(cliUsage, to: .standardOutput)
            exit(0)
        default:
            paths.append(a)
        }
        i += 1
    }
    if options.crf == nil { options.crf = quality.crf(for: options.codec) }
    let files = expandInputs(paths.map { URL(fileURLWithPath: $0) })
    guard !files.isEmpty else { fail("No input files.") }
    if ffmpegPath() == nil { fail(ffmpegMissingMessage) }
    stopOnSignals()
    sleepBlocker = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Converting videos")
    var failures = 0
    for (n, file) in files.enumerated() {
        printLine("[\(n + 1)/\(files.count)] \(file.lastPathComponent)")
        let sem = DispatchSemaphore(value: 0)
        let process = runConversion(input: file, output: outputURL(for: file, options: options, batch: files),
                                    options: options, source: ffmpegProbe(file)) { line in
            write(line, to: .standardError)
        } completion: { outcome, msg in
            let failed = outcome == .failed || outcome == .cancelled
            printLine("  \(msg)", isError: failed)
            if failed { failures += 1 }
            sem.signal()
        }
        currentProcess.value = process
        // The signal may have arrived before the process was known to the handler.
        if stopSignal.value != nil { forceStop(process) }
        sem.wait()
        currentProcess.value = nil
        if let sig = stopSignal.value { exit(128 + sig) }
    }
    printLine(failures == 0 ? "All done." : "\(failures) file(s) failed.", isError: failures > 0)
    exit(failures == 0 ? 0 : 1)
}
