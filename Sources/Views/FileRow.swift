import AppKit
import SwiftUI

/// One file in the list: thumbnail, details, progress or result, and a status badge.
struct FileRow: View {
    @ObservedObject var item: ConvertItem
    let model: ConverterModel
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder private var removeButton: some View {
        if hovering && item.state != .converting {
            Button { model.remove(item) } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(BorderlessButtonStyle())
            .help("Remove from list")
            .offset(x: 5, y: -5)
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            thumbnail
            VStack(alignment: .leading, spacing: 5) {
                Text(item.url.lastPathComponent)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(meta)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                resultLine
            }
            Spacer(minLength: 8)
            badge
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(colorScheme == .dark ? Color.white.opacity(hovering ? 0.10 : 0.07)
                                           : Color.white)
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0 : 0.06), radius: 3, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(hovering ? 0.16 : 0.08))
        )
        .overlay(removeButton, alignment: .topTrailing)
        .onHover { hovering = $0 }
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(0.08))
            if let image = item.thumbnail {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "film")
                    .font(.system(size: 18))
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: 96, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var meta: String {
        let size = formatBytes(item.inputSize)
        return item.details.isEmpty ? size : "\(item.details) · \(size)"
    }

    @ViewBuilder private var resultLine: some View {
        switch item.state {
        case .converting:
            HStack(spacing: 8) {
                if let p = item.progress {
                    ProgressView(value: p)
                    Text("\(Int(p * 100))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.secondary)
                        .frame(width: 34, alignment: .trailing)
                } else {
                    ProgressView().progressViewStyle(LinearProgressViewStyle())
                }
            }
            .frame(maxWidth: 320)
        case .done:
            HStack(spacing: 6) {
                Text(savings)
                    .font(.caption)
                    .foregroundColor(item.outputSize <= item.inputSize ? .green : .orange)
                if let out = item.output {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([out])
                    }
                    .buttonStyle(BorderlessButtonStyle())
                    .font(.caption)
                    .foregroundColor(.accentColor)
                }
            }
        case .failed(let msg), .skipped(let msg):
            Text(msg)
                .font(.caption)
                .foregroundColor(item.isRetryable ? .orange : .secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(msg)
        case .waiting, .cancelled:
            EmptyView()
        }
    }

    private var savings: String {
        guard item.inputSize > 0, item.outputSize > 0 else { return "Done" }
        let change = Double(item.outputSize - item.inputSize) / Double(item.inputSize) * 100
        let summary = change <= 0 ? "\(Int((-change).rounded()))% smaller"
                                  : "\(Int(change.rounded()))% larger"
        return "→ \(formatBytes(item.outputSize)) · \(summary)"
    }

    @ViewBuilder private var badge: some View {
        switch item.state {
        case .waiting: Badge(text: "Waiting", color: .secondary)
        case .converting: Badge(text: "Converting", color: .accentColor)
        case .done: Badge(text: "Done", color: .green)
        case .skipped: Badge(text: "Skipped", color: .secondary)
        case .failed: Badge(text: "Failed", color: .orange)
        case .cancelled: Badge(text: "Stopped", color: .secondary)
        }
    }
}
