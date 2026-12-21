import Foundation

/// Output video codec and the ffmpeg encoder behind it.
enum Codec: String, CaseIterable, Identifiable {
    case h264, h265

    var id: String { rawValue }
    var title: String { self == .h264 ? "H.264" : "H.265" }
    var help: String {
        self == .h264 ? "Plays on every device and browser."
                      : "About 40% smaller at the same quality. Plays on Apple devices and most recent hardware."
    }
    var encoder: String { self == .h264 ? "libx264" : "libx265" }
    // CRF values that give roughly the same visual quality for each encoder.
    var defaultCRF: Int { self == .h264 ? 23 : 28 }
}

/// How far each quality level moves away from the codec's default CRF.
/// Lower CRF means better quality and larger files.
private let smallerCRFOffset = 5
private let bestCRFOffset = -4

/// The three quality levels offered in the window. Each maps to a CRF value.
enum Quality: String, CaseIterable, Identifiable {
    case smaller, balanced, best

    var id: String { rawValue }
    var title: String {
        switch self {
        case .smaller: return "Smaller"
        case .balanced: return "Balanced"
        case .best: return "Best"
        }
    }
    func crf(for codec: Codec) -> Int {
        switch self {
        case .smaller: return codec.defaultCRF + smallerCRFOffset
        case .balanced: return codec.defaultCRF
        case .best: return codec.defaultCRF + bestCRFOffset
        }
    }
}

/// Everything that controls how a file is converted and where it is saved.
struct Options {
    var fps: Int? = nil          // nil = keep the source frame rate
    var codec = Codec.h264
    var preset = "slow"
    var crf: Int? = nil          // nil = codec default
    var keepAudio = true
    var overwrite = true
    var outputDir: URL?          // nil = same folder as the source file
}

/// Input file types, by extension.
let videoExtensions = ["mov", "mp4", "webm", "m4v", "mkv"]
/// x264/x265 presets accepted by --preset, fastest first.
let presets = ["ultrafast", "superfast", "veryfast", "faster", "fast",
               "medium", "slow", "slower", "veryslow"]
let fpsChoices: [(title: String, value: Int)] = [   // 0 = keep the original rate
    ("Original", 0), ("30 fps", 30), ("24 fps", 24), ("15 fps", 15), ("10 fps", 10),
]
