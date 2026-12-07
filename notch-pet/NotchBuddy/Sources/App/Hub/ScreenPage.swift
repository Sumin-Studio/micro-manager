import AppKit
import ImageIO
import SwiftUI

/// A capture in the captures folder, with a small thumbnail made once.
struct HubCapture: Identifiable, Equatable {
    let url: URL
    let date: Date
    let thumbnail: NSImage?
    var id: String { url.path }

    static func == (a: HubCapture, b: HubCapture) -> Bool { a.url == b.url && a.date == b.date }
}

/// "Ask about what's on screen", the last captures, and the Screen Recording permission.
struct ScreenPage: View {
    @ObservedObject private var capture = ScreenCapture.shared
    @ObservedObject private var state = AppState.shared
    @State private var captures: [HubCapture] = []
    @State private var granted = CGPreflightScreenCaptureAccess()

    /// Where ScreenCapture writes: the temporary folder's CoucouCaptures.
    static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("CoucouCaptures", isDirectory: true)
    }

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)]

    var body: some View {
        HubScrollPage(page: .screen) {
            HubCard {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Ask about what's on screen")
                            .font(.plex(size: 12.5, weight: .medium)).foregroundColor(NotchTheme.ink)
                        Text("Grabs the front window, attaches it to the chat, opens the notch. Also ⌃⌥S from anywhere.")
                            .font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Ask") { ScreenCapture.shared.askAboutScreen() }
                        .buttonStyle(HubButtonStyle(primary: true))
                        .disabled(!granted)
                }
            }

            permissionLine

            VStack(alignment: .leading, spacing: 8) {
                HubLabel("Last captures")
                if captures.isEmpty {
                    Text("Nothing yet. Captures stay on this Mac, in the temporary folder.")
                        .font(.plex(size: 12)).foregroundColor(NotchTheme.muted)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(captures) { c in captureCell(c) }
                    }
                }
            }
        }
        .onAppear { reload(); granted = CGPreflightScreenCaptureAccess() }
        .onChange(of: capture.url) { _, _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            granted = CGPreflightScreenCaptureAccess()
            reload()
        }
    }

    private var permissionLine: some View {
        HStack(spacing: 10) {
            HubStatusLine(label: "screen recording:", value: granted ? "granted" : "not granted",
                          color: granted ? NotchTheme.ok : NotchTheme.warn)
            Spacer()
            if !granted {
                Button("Allow…") {
                    _ = CGRequestScreenCaptureAccess()
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(HubButtonStyle(small: true))
            }
        }
    }

    private func captureCell(_ c: HubCapture) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(NotchTheme.faintFill)
                if let thumb = c.thumbnail {
                    Image(nsImage: thumb)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .frame(height: 100)
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(NotchTheme.rule, lineWidth: 0.5))
            Text(c.date.formatted(date: .abbreviated, time: .shortened))
                .font(.plex(size: 10.5)).foregroundColor(NotchTheme.muted)
            HStack(spacing: 6) {
                Button("Ask again") { askAgain(c) }
                    .buttonStyle(HubButtonStyle(small: true))
                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([c.url]) }
                    .buttonStyle(HubButtonStyle(small: true))
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).fill(NotchTheme.paper))
        .overlay(RoundedRectangle(cornerRadius: NotchTheme.cornerCard, style: .continuous).strokeBorder(NotchTheme.faint, lineWidth: 0.5))
    }

    private func askAgain(_ c: HubCapture) {
        state.promptContext = .file(name: c.url.lastPathComponent, fileURL: c.url)
        NotificationCenter.default.post(name: .hookExpand, object: IslandView.prompt)
    }

    /// The newest 12 PNGs of the captures folder, thumbnails made off the main thread.
    private func reload() {
        let folder = Self.folder
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else {
                await MainActor.run { captures = [] }
                return
            }
            let pngs = files.filter { $0.pathExtension.lowercased() == "png" }
                .map { url -> (URL, Date) in
                    let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                    return (url, d)
                }
                .sorted { $0.1 > $1.1 }
                .prefix(12)
            let list = pngs.map { HubCapture(url: $0.0, date: $0.1, thumbnail: Self.thumbnail($0.0)) }
            await MainActor.run { if list != captures { captures = list } }
        }
    }

    nonisolated private static func thumbnail(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 440,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
