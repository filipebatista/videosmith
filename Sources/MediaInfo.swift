import AppKit
import AVFoundation
import Foundation

/// Longest side of the list thumbnails, in pixels.
let thumbnailMaxSize = 320

/// Size in bytes, or 0 when the file can't be read.
func fileSize(_ url: URL) -> Int64 {
    let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
    return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
}

/// Length in seconds, when AVFoundation can read the file (not WebM or MKV).
func mediaDuration(_ url: URL) -> Double? {
    let d = AVURLAsset(url: url).duration.seconds
    return d.isFinite && d > 0 ? d : nil
}

func formatBytes(_ n: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}

/// "0:20", or "1:02:03" from an hour up.
func formatDuration(_ seconds: Double) -> String {
    let s = Int(seconds.rounded())
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
                     : String(format: "%d:%02d", s / 60, s % 60)
}

/// A thumbnail and a "1920×1080 · 0:20" line. AVFoundation handles MOV/MP4/M4V;
/// ffmpeg covers WebM and MKV.
func videoPreview(_ url: URL) -> (image: NSImage?, details: String, duration: Double?) {
    let asset = AVURLAsset(url: url)
    var parts: [String] = []
    var duration = mediaDuration(url)
    if let track = asset.tracks(withMediaType: .video).first {
        let size = track.naturalSize.applying(track.preferredTransform)
        parts.append("\(Int(abs(size.width)))×\(Int(abs(size.height)))")
    } else {
        let probe = ffmpegProbe(url)
        if let size = probe.size { parts.append(size) }
        duration = duration ?? probe.duration
    }
    if let seconds = duration { parts.append(formatDuration(seconds)) }

    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: thumbnailMaxSize, height: thumbnailMaxSize)
    var image: NSImage?
    let at = CMTime(seconds: min(1, (mediaDuration(url) ?? 0) / 2), preferredTimescale: 600)
    if let cg = try? generator.copyCGImage(at: at, actualTime: nil) {
        image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    } else {
        image = ffmpegThumbnail(url)
    }
    return (image, parts.joined(separator: " · "), duration)
}
