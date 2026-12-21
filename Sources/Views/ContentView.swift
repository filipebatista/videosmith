import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The main window: drop area or file list, log, settings and the footer buttons.
struct ContentView: View {
    @ObservedObject var model: ConverterModel
    @State private var dropTargeted = false
    @State private var showLog = false

    var body: some View {
        VStack(spacing: 0) {
            if !model.ffmpegAvailable { ffmpegBanner }
            Group {
                if model.items.isEmpty { emptyState } else { fileList }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
                model.handleDrop(providers)
                return true
            }
            if showLog { logPanel }
            bottomBar
        }
        .background(Color(NSColor.underPageBackgroundColor))
        .frame(minWidth: 680, minHeight: 520)
    }

    private var ffmpegBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text("ffmpeg isn't installed. Install it with Homebrew: brew install ffmpeg")
            Spacer()
            Button("Check Again") { model.ffmpegAvailable = ffmpegPath() != nil }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(dropTargeted ? 0.25 : 0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 38, weight: .regular))
                    .foregroundColor(.accentColor)
            }
            Text("Drop videos to convert")
                .font(.system(size: 20, weight: .semibold))
            Text("MOV, MP4, M4V, WebM and MKV become small MP4 files.\nYou can drop whole folders too.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
            Button("Choose Files…") { model.chooseFiles() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(dropTargeted ? Color.accentColor.opacity(0.06) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(dropTargeted ? Color.accentColor : Color.secondary.opacity(0.25),
                              style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        )
        .padding(20)
    }

    private var fileList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(model.items) { item in
                    FileRow(item: item, model: model)
                }
            }
            .padding(16)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.accentColor, lineWidth: dropTargeted ? 3 : 0)
                .padding(6)
        )
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Divider()
            SettingsPanel(model: model)
            Divider().padding(.horizontal, 20)
            footer
        }
        .background(VisualEffect(material: .titlebar))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button { model.chooseFiles() } label: {
                Label("Add Files…", systemImage: "plus")
            }
            if !model.items.isEmpty {
                Button("Clear") { model.clear() }
                    .disabled(model.running)
            }
            Button { showLog.toggle() } label: {
                Image(systemName: "doc.plaintext")
            }
            .help(showLog ? "Hide log" : "Show log")

            Spacer(minLength: 16)

            if model.running, let p = model.overallProgress {
                ProgressView(value: p)
                    .frame(width: 140)
            }
            Text(model.status)
                .font(.callout)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)

            if model.running {
                Button { model.stop() } label: {
                    Label("Stop", systemImage: "stop.fill")
                }
                .buttonStyle(PrimaryButtonStyle(color: .red))
                .keyboardShortcut(.cancelAction)
            } else {
                Button { model.convert() } label: {
                    Label("Convert", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!model.hasWork)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var logPanel: some View {
        VStack(spacing: 0) {
            Divider()
            ScrollView {
                Text(model.log.isEmpty ? "Nothing logged yet." : model.log)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(model.log.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(height: 130)
            .overlay(
                Button("Copy") { model.copyLog() }
                    .padding(8),
                alignment: .topTrailing
            )
        }
        .background(Color(NSColor.textBackgroundColor))
    }
}
