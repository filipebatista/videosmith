import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// One file in the list. Its published properties change only on the main thread.
final class ConvertItem: ObservableObject, Identifiable {
    enum State: Equatable { case waiting, converting, done, skipped(String), failed(String), cancelled }

    let id = UUID()
    let url: URL
    let inputSize: Int64
    @Published var state: State = .waiting
    @Published var progress: Double?      // nil while converting = unknown length
    @Published var output: URL?
    @Published var outputSize: Int64 = 0
    @Published var thumbnail: NSImage?
    @Published var details = ""           // e.g. "1920×1080 · 0:20"
    var duration: Double?                 // seconds, once the preview has loaded

    init(url: URL) {
        self.url = url
        self.inputSize = fileSize(url)
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let info = videoPreview(url)
            DispatchQueue.main.async {
                self?.thumbnail = info.image
                self?.details = info.details
                self?.duration = info.duration
            }
        }
    }

    var isRetryable: Bool {
        if case .failed = state { return true }
        return state == .cancelled
    }

    var isFinished: Bool {
        switch state {
        case .done, .skipped, .failed, .cancelled: return true
        case .waiting, .converting: return false
        }
    }
}

/// The log is trimmed to `logTrimmedLength` characters once it passes `logMaxLength`.
private let logMaxLength = 100_000
private let logTrimmedLength = 80_000

/// The file list, the settings and the queue, which converts one file at a time.
/// Use it only from the main thread. Callbacks from ffmpeg hop there first.
final class ConverterModel: ObservableObject {
    @Published var items: [ConvertItem] = []
    @Published var running = false
    @Published var log = ""
    @Published var status = ""
    @Published var ffmpegAvailable = ffmpegPath() != nil

    // Settings, remembered between launches.
    private let defaults = UserDefaults.standard
    @Published var quality: Quality { didSet { defaults.set(quality.rawValue, forKey: "quality") } }
    @Published var codec: Codec { didSet { defaults.set(codec.rawValue, forKey: "codec") } }
    @Published var fps: Int { didSet { defaults.set(fps, forKey: "fps") } }
    @Published var keepAudio: Bool { didSet { defaults.set(keepAudio, forKey: "keepAudio") } }
    @Published var overwrite: Bool { didSet { defaults.set(overwrite, forKey: "overwrite") } }
    @Published var outputDir: URL? { didSet { defaults.set(outputDir?.path, forKey: "outputDir") } }

    private var currentProcess: Process?
    private var currentItem: ConvertItem?
    private var runIDs: [UUID] = []   // files that are part of the current run
    private var cancelRequested = false
    private var sleepBlocker: NSObjectProtocol?   // keeps the Mac awake during a run

    /// 0...1 across every file in the current run.
    var overallProgress: Double? {
        let runItems = items.filter { runIDs.contains($0.id) }
        guard !runItems.isEmpty else { return nil }
        let total = runItems.reduce(0.0) { sum, item in
            if item.isFinished { return sum + 1 }
            if item.state == .converting { return sum + (item.progress ?? 0) }
            return sum
        }
        return total / Double(runItems.count)
    }

    init() {
        let d = UserDefaults.standard
        quality = Quality(rawValue: d.string(forKey: "quality") ?? "") ?? .balanced
        codec = Codec(rawValue: d.string(forKey: "codec") ?? "") ?? .h264
        fps = d.integer(forKey: "fps")   // 0 (original) when unset
        keepAudio = d.object(forKey: "keepAudio") as? Bool ?? true
        overwrite = d.object(forKey: "overwrite") as? Bool ?? true
        if let path = d.string(forKey: "outputDir"), FileManager.default.fileExists(atPath: path) {
            outputDir = URL(fileURLWithPath: path)
        } else {
            outputDir = nil
        }
    }

    var hasWork: Bool { items.contains { $0.state == .waiting || $0.isRetryable } }

    func currentOptions() -> Options {
        var o = Options()
        o.codec = codec
        o.crf = quality.crf(for: codec)
        o.fps = fps > 0 ? fps : nil
        o.keepAudio = keepAudio
        o.overwrite = overwrite
        o.outputDir = outputDir
        return o
    }

    // MARK: Files

    func add(_ urls: [URL]) {
        var added = 0
        for u in expandInputs(urls) where isVideoFile(u) {
            if items.contains(where: { samePath($0.url, u) }) { continue }
            items.append(ConvertItem(url: u))
            added += 1
        }
        if added > 0 && !running {
            status = "\(items.count) file\(items.count == 1 ? "" : "s") ready"
        } else if !running && items.isEmpty {
            status = "No new videos found"
        }
    }

    func handleDrop(_ providers: [NSItemProvider]) {
        for p in providers {
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { obj, _ in
                var url: URL?
                if let d = obj as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
                if let u = obj as? URL { url = u }
                if let url = url { DispatchQueue.main.async { self.add([url]) } }
            }
        }
    }

    func chooseFiles() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = true
        p.allowsMultipleSelection = true
        p.allowedContentTypes = videoExtensions.compactMap { UTType(filenameExtension: $0) }
        p.message = "Choose videos, or folders of videos"
        if p.runModal() == .OK { add(p.urls) }
    }

    func chooseOutputFolder() {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        p.allowsMultipleSelection = false
        p.canCreateDirectories = true
        p.prompt = "Save Here"
        if p.runModal() == .OK, let u = p.url { outputDir = u }
    }

    func remove(_ item: ConvertItem) {
        guard item.state != .converting else { return }
        items.removeAll { $0.id == item.id }
        if items.isEmpty { status = "" }
    }

    func clear() {
        items.removeAll { $0.state != .converting }
        if !running { status = "" }
    }

    func copyLog() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(log, forType: .string)
    }

    // MARK: Converting

    func convert() {
        guard !running else { return }
        ffmpegAvailable = ffmpegPath() != nil
        guard ffmpegAvailable else {
            status = ffmpegMissingMessage
            return
        }
        for item in items where item.isRetryable {
            item.state = .waiting
            item.progress = nil
        }
        guard items.contains(where: { $0.state == .waiting }) else { return }
        running = true
        cancelRequested = false
        sleepBlocker = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Converting videos")
        runIDs = items.filter { $0.state == .waiting }.map { $0.id }
        startNext()
    }

    func stop() {
        guard running else { return }
        cancelRequested = true
        forceStop(currentProcess)
        status = "Stopping…"
    }

    /// Called when the app quits: stop ffmpeg and remove its partial file,
    /// since the app may exit before ffmpeg's termination handler runs.
    func stopForQuit() {
        cancelRequested = true
        guard let p = currentProcess, p.isRunning else { return }
        forceStop(p)
        p.waitUntilExit()
        if let out = currentItem?.output { try? FileManager.default.removeItem(at: partialURL(for: out)) }
    }

    private func startNext() {
        guard !cancelRequested, let item = items.first(where: { $0.state == .waiting }) else {
            finish()
            return
        }
        let opts = currentOptions()
        let batch = items.map { $0.url }
        item.state = .converting
        item.progress = nil
        currentItem = item
        if !runIDs.contains(item.id) { runIDs.append(item.id) }
        let position = (items.firstIndex { $0.id == item.id } ?? 0) + 1
        status = "Converting \(position) of \(items.count)…"
        appendLog("— \(item.url.lastPathComponent)\n")

        // Reading the file's details can take a moment, so it happens in the background.
        DispatchQueue.global(qos: .userInitiated).async {
            let source = ffmpegProbe(item.url)
            DispatchQueue.main.async { [weak self] in
                self?.startConversion(of: item, source: source, options: opts, batch: batch)
            }
        }
    }

    private func startConversion(of item: ConvertItem, source: SourceInfo, options: Options, batch: [URL]) {
        guard !cancelRequested else {   // stopped while the details were being read
            finishItem(item, outcome: .cancelled, message: "Stopped")
            return
        }
        let duration = item.duration ?? source.duration
        let output = outputURL(for: item.url, options: options, batch: batch)
        item.progress = duration == nil ? nil : 0
        item.output = output
        currentProcess = runConversion(input: item.url, output: output, options: options, source: source,
                                       duration: duration, progress: { p in
            DispatchQueue.main.async { [weak self] in
                item.progress = p
                self?.objectWillChange.send()   // refresh the overall progress bar
            }
        }, log: { [weak self] s in
            DispatchQueue.main.async { self?.appendLog(s) }
        }, completion: { [weak self] outcome, msg in
            // Always hop to the main queue, even when runConversion finishes at once.
            DispatchQueue.main.async { self?.finishItem(item, outcome: outcome, message: msg) }
        })
    }

    private func finishItem(_ item: ConvertItem, outcome: Outcome, message: String) {
        currentProcess = nil
        currentItem = nil
        switch outcome {
        case .done:
            item.state = .done
            item.progress = 1
            if let out = item.output { item.outputSize = fileSize(out) }
        case .skipped:
            item.state = .skipped(message)
        case .failed:
            item.state = .failed(message)
            appendLog(message + "\n")
        case .cancelled:
            item.state = .cancelled
        }
        startNext()
    }

    private func finish() {
        let wasCancelled = cancelRequested
        running = false
        if let blocker = sleepBlocker { ProcessInfo.processInfo.endActivity(blocker) }
        sleepBlocker = nil
        cancelRequested = false
        let done = items.filter { $0.state == .done }
        let failed = items.filter { if case .failed = $0.state { return true }; return false }.count
        // Net change, so files that got larger count against the total.
        let saved = done.reduce(Int64(0)) { $0 + $1.inputSize - $1.outputSize }
        var parts: [String] = []
        if !done.isEmpty { parts.append("\(done.count) converted") }
        if failed > 0 { parts.append("\(failed) failed") }
        if saved > 0 { parts.append("\(formatBytes(saved)) saved") }
        if wasCancelled {
            status = "Stopped. Press Convert to continue."
        } else {
            status = parts.isEmpty ? "Finished" : parts.joined(separator: " · ")
        }
    }

    private func appendLog(_ s: String) {
        log += s
        if log.count > logMaxLength { log = String(log.suffix(logTrimmedLength)) }
    }
}
