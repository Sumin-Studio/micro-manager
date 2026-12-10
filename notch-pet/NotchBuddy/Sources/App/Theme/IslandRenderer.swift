import AppKit
import ManagerKit
import SwiftUI

/// Headless renders of the island for review from afar: `notchpet://render?dir=<folder>` writes
/// one PNG per state into the folder (overview, convert, textResult, compact), each on a mock
/// desktop so the frosted panel reads. Vibrancy itself cannot render offscreen; the wash does.
@MainActor
enum IslandRenderer {
    static func handle(url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let dir = items.first { $0.name == "dir" }?.value ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let only = items.first { $0.name == "only" }?.value
        Task { @MainActor in await renderAll(to: URL(fileURLWithPath: dir), only: only) }
    }

    private static func renderAll(to dir: URL, only: String?) async {
        let state = AppState.shared
        let savedMode = state.mode, savedView = state.view, savedFile = state.droppedFile, savedJob = state.textJob
        let sample = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("sample.pdf")
        if only != "prompt" { state.droppedFile = DroppedFile(url: sample, name: "sample.pdf", sourceURL: sample) }
        state.textJob = TextActionJob(action: .fixSpelling, input: "Teh quick brown fox jumpd over the laizy dog.",
                                      output: "The quick brown fox jumped over the lazy dog.", status: .done, sourceBundleId: "com.apple.TextEdit")
        let allShots: [(String, IslandMode, IslandView)] = [("prompt", .expanded, .prompt), ("overview", .expanded, .overview), ("convert", .expanded, .convert),
                                                         ("text-result", .expanded, .textResult), ("choose", .expanded, .choose),
                                                         ("compact", .compact, .overview),
                                                         ("incoming", .expanded, .incoming), ("call", .expanded, .call),
                                                         ("call-ended", .expanded, .call)]
        let shots = only == nil ? allShots : allShots.filter { $0.0 == only }
        for (name, mode, view) in shots {
            if view.isCall { stageCall(ended: name == "call-ended", ringing: view == .incoming) }
            state.mode = mode
            state.view = view
            try? await Task.sleep(for: .milliseconds(350))
            var (w, h) = islandSize(mode: mode, view: view, nw: state.notchWidth, nh: state.notchHeight)
            if view == .prompt { h = min(300, 240 + CGFloat(state.chatHistory.count) * 40) }
            let content = ZStack(alignment: .top) {
                // A mock desktop: a wallpaper-like gradient so the frosted panel has something to blur.
                LinearGradient(colors: [Color(red: 0.16, green: 0.20, blue: 0.30), Color(red: 0.55, green: 0.32, blue: 0.28), Color(red: 0.90, green: 0.70, blue: 0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                IslandRootView().environmentObject(state)
                    .frame(width: 720, height: 560)
            }
            .frame(width: 720, height: 560)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            if let full = renderer.cgImage,
               let cg = full.cropping(to: CGRect(x: 0, y: 0, width: 1440, height: Int((h + 48) * 2))) {
                let rep = NSBitmapImageRep(cgImage: cg)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent("island-\(name).png"))
                }
            }
            _ = w
        }
        state.mode = savedMode; state.view = savedView; state.droppedFile = savedFile; state.textJob = savedJob
        ManagerCall.shared.forget()
        // Views the renderer cannot draw (ScrollView, TextField, AppKit backdrops) show as placeholders:
        // dump the chat as text too so a streamed answer can be checked.
        let chat = state.chatHistory.map { "\($0.role == .user ? "user" : "assistant"): \($0.content)" }.joined(separator: "\n---\n")
        try? chat.write(to: dir.appendingPathComponent("chat.txt"), atomically: true, encoding: .utf8)
        try? "done".write(to: dir.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }

    /// A made-up call for the pictures: the telling-off, your answer and his, with the countdown.
    private static func stageCall(ended: Bool, ringing: Bool) {
        let reddit = Offence(entry: "reddit.com", name: "reddit.com", kind: .site, app: "Safari", bundleID: "com.apple.Safari")
        let lines: [(Call.Who, String)] = [
            (.him, Lines.scold(reddit, task: "Write the launch post", pick: 2)),
            (.you, ManagerAnswer.fiveMore.yourWords),
            (.him, Lines.noMoreMinutes),
        ]
        ManagerCall.shared.pretend(ringing ? .ringing : ended ? .over : .live, topic: Lines.callTopic(reddit, pick: 0),
                                   lines: ringing ? [] : lines,
                                   replies: ringing || ended ? [] : [BubbleButton(answer: .thisIsWork, title: "This is work"),
                                                                     BubbleButton(answer: .blockIt, title: "Block it")],
                                   countdown: ringing || ended ? nil : CallCountdown(what: reddit.name, seconds: 7, from: 10))
    }
}
