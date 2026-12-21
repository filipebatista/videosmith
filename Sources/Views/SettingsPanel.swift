import SwiftUI

/// Quality, format, frame rate, audio and output folder. Disabled while converting.
struct SettingsPanel: View {
    @ObservedObject var model: ConverterModel

    private var qualityNote: String {
        switch model.quality {
        case .smaller: return "Smallest files, some detail lost"
        case .balanced: return "Much smaller, looks the same"
        case .best: return "Closest to the original"
        }
    }

    private var formatNote: String {
        model.codec == .h264 ? "Plays everywhere" : "About 40% smaller"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 28) {
                setting("Quality", note: qualityNote) {
                    Picker("Quality", selection: $model.quality) {
                        ForEach(Quality.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .labelsHidden()
                    .fixedSize()
                }
                setting("Format", note: formatNote) {
                    Picker("Format", selection: $model.codec) {
                        ForEach(Codec.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .labelsHidden()
                    .fixedSize()
                    .help(model.codec.help)
                }
                setting("Frame rate", note: model.fps == 0 ? "Same as the source" : "Lower is smaller") {
                    Picker("Frame rate", selection: $model.fps) {
                        ForEach(fpsChoices, id: \.value) { Text($0.title).tag($0.value) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("Lower frame rates make smaller files. 10–15 fps works well for screen recordings.")
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 20) {
                Toggle("Keep audio", isOn: $model.keepAudio)
                Toggle("Replace existing files", isOn: $model.overwrite)
                Spacer(minLength: 12)
                Text("Save to")
                    .foregroundColor(.secondary)
                    .opacity(model.running ? 0.5 : 1)
                Button {
                    model.chooseOutputFolder()
                } label: {
                    Label(model.outputDir?.lastPathComponent ?? "Next to the original",
                          systemImage: "folder")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 200)
                }
                .help(model.outputDir?.path ?? "Each file is saved next to its original")
                if model.outputDir != nil {
                    Button { model.outputDir = nil } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(BorderlessButtonStyle())
                    .help("Save next to the original again")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .disabled(model.running)
    }

    private func setting<Content: View>(_ title: String, note: String,
                                        @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)
            content()
            Text(note)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .opacity(model.running ? 0.5 : 1)
    }
}
