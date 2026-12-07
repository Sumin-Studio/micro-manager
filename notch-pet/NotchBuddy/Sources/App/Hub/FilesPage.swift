import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Store

/// A conversion done from the hub, kept in UserDefaults (the last 20).
struct HubConversion: Codable, Identifiable, Equatable {
    var id = UUID()
    var sourcePath: String
    var outputPath: String
    var target: String
    var date: Date

    var sourceURL: URL { URL(fileURLWithPath: sourcePath) }
    var outputURL: URL { URL(fileURLWithPath: outputPath) }
}

/// A dropped file waiting for a format, or converting.
struct HubDroppedFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let targets: [FileConverter.Target]
    var converting: String? = nil     // the target id in progress
    var error: String? = nil
}

@MainActor
final class HubFileStore: ObservableObject {
    static let shared = HubFileStore()
    static let historyKey = "hubConversions"

    @Published var dropped: [HubDroppedFile] = []
    @Published private(set) var history: [HubConversion] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([HubConversion].self, from: data) {
            history = saved
        }
    }

    func add(_ urls: [URL]) {
        for url in urls where !dropped.contains(where: { $0.url == url }) {
            dropped.insert(HubDroppedFile(url: url, targets: FileConverter.targets(for: url)), at: 0)
        }
    }

    func remove(_ file: HubDroppedFile) {
        dropped.removeAll { $0.id == file.id }
    }

    func convert(_ file: HubDroppedFile, to target: FileConverter.Target) {
        guard let i = dropped.firstIndex(where: { $0.id == file.id }), dropped[i].converting == nil else { return }
        dropped[i].converting = target.id
        dropped[i].error = nil
        Task { @MainActor in
            do {
                let out = try await FileConverter.convert(file.url, to: target)
                record(HubConversion(sourcePath: file.url.path, outputPath: out.path, target: target.title, date: Date()))
                SoundEngine.shared.play("pop")
                dropped.removeAll { $0.id == file.id }
            } catch {
                if let j = dropped.firstIndex(where: { $0.id == file.id }) {
                    dropped[j].converting = nil
                    dropped[j].error = error.localizedDescription
                }
            }
        }
    }

    private func record(_ c: HubConversion) {
        history.insert(c, at: 0)
        if history.count > 20 { history = Array(history.prefix(20)) }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }

    func forget(_ c: HubConversion) {
        history.removeAll { $0.id == c.id }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }
}

// MARK: - Page

/// Drop files, pick a format, get the result next to the original.
struct FilesPage: View {
    @ObservedObject private var store = HubFileStore.shared
    @State private var dropping = false

    var body: some View {
        HubScrollPage(page: .files) {
            dropZone

            if !store.dropped.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HubLabel("Dropped")
                    ForEach(store.dropped) { file in
                        droppedRow(file)
                    }
                }
            }

            if !store.history.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HubLabel("Converted")
                    VStack(spacing: 0) {
                        ForEach(store.history) { c in
                            resultRow(c)
                            if c.id != store.history.last?.id { HubDivider() }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.faintFill))
                    .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.faint, lineWidth: 0.5))
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            load(providers)
            return true
        }
    }

    private var dropZone: some View {
        VStack(spacing: 6) {
            Text("drop files to convert")
                .font(.plex(size: 13, weight: .medium))
                .foregroundColor(dropping ? NotchTheme.ink : NotchTheme.muted)
            Text("images · PDF · video · audio · text")
                .font(.plex(size: 11))
                .foregroundColor(NotchTheme.muted)
            Button("Choose…") { pick() }
                .buttonStyle(HubButtonStyle(small: true))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous)
            .fill(dropping ? NotchTheme.pill : NotchTheme.paper))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous)
            .strokeBorder(dropping ? NotchTheme.ink : NotchTheme.rule, style: StrokeStyle(lineWidth: 1, dash: [6, 5])))
        .animation(.easeOut(duration: 0.15), value: dropping)
    }

    private func droppedRow(_ file: HubDroppedFile) -> some View {
        HubCard {
            HStack(alignment: .top, spacing: 12) {
                HubFileIcon(url: file.url)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(file.url.lastPathComponent)
                            .font(.plex(size: 12.5, weight: .medium))
                            .foregroundColor(NotchTheme.ink)
                            .lineLimit(1)
                        Text(kindWord(file.url))
                            .font(.plex(size: 11))
                            .foregroundColor(NotchTheme.muted)
                        Spacer()
                        Button { store.remove(file) } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundColor(NotchTheme.muted)
                                .frame(width: 18, height: 18).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if file.targets.isEmpty {
                        Text("No conversion for this kind of file.")
                            .font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted)
                    } else {
                        HubWrap(spacing: 6) {
                            ForEach(file.targets) { t in
                                HubChip(title: file.converting == t.id ? "\(t.title)…" : t.title,
                                        selected: file.converting == t.id, accent: true) {
                                    store.convert(file, to: t)
                                }
                                .disabled(file.converting != nil)
                            }
                        }
                    }
                    if let error = file.error {
                        Text(error).font(.plex(size: 11)).foregroundColor(NotchTheme.accent)
                    }
                }
            }
        }
    }

    private func resultRow(_ c: HubConversion) -> some View {
        HStack(spacing: 12) {
            HubFileIcon(url: c.outputURL, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.outputURL.lastPathComponent)
                    .font(.plex(size: 12.5, weight: .medium))
                    .foregroundColor(NotchTheme.ink)
                    .lineLimit(1)
                Text("\(c.target) · from \(c.sourceURL.lastPathComponent) · \(c.date.formatted(date: .abbreviated, time: .shortened))")
                    .font(.plex(size: 10.5))
                    .foregroundColor(NotchTheme.muted)
                    .lineLimit(1)
            }
            Spacer()
            let exists = FileManager.default.fileExists(atPath: c.outputPath)
            if exists {
                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([c.outputURL]) }
                    .buttonStyle(HubButtonStyle(small: true))
                Button("Open") { NSWorkspace.shared.open(c.outputURL) }
                    .buttonStyle(HubButtonStyle(small: true))
                Button("Copy") { NSPasteboard.copyFile(c.outputURL) }
                    .buttonStyle(HubButtonStyle(small: true))
            } else {
                Text("gone").font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                Button("Forget") { store.forget(c) }
                    .buttonStyle(HubButtonStyle(small: true))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
    }

    private func kindWord(_ url: URL) -> String {
        switch FileConverter.kind(of: url) {
        case .image: return "image"
        case .pdf:   return "pdf"
        case .video: return "video"
        case .audio: return "audio"
        case .text:  return "text"
        case .other: return url.pathExtension.lowercased()
        }
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        store.add(panel.urls)
    }

    private func load(_ providers: [NSItemProvider]) {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                let url: URL?
                if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                else { url = item as? URL }
                guard let url else { return }
                Task { @MainActor in HubFileStore.shared.add([url]) }
            }
        }
    }
}

/// The Finder's icon for a file, small.
struct HubFileIcon: View {
    let url: URL
    var size: CGFloat = 32

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}
