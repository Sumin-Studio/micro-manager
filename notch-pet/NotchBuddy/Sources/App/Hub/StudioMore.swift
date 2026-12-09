import AvatarKit
import SwiftUI

// More of the Studio page: how he moves by himself, the light on him, and his rig.
// Everything here is AvatarKit's Tuning, kept in the file next to the model.

private func studioNote(_ words: String, accent: Bool = false) -> some View {
    Text(words)
        .font(.plex(size: 11)).foregroundColor(accent ? NotchTheme.accent : NotchTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
}

private func degrees(_ value: Double) -> String { String(format: "%.0f°", value) }

/// What the app adds on top of the clips: blinking, and following the pointer.
struct StudioMoves: View {
    @ObservedObject var stage: StudioStage
    private var tuning: Tuning { stage.tuning }
    private let plain = Tuning()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("How he moves by himself")
            HubCard {
                HStack(spacing: 6) {
                    Text("Blinks").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 100, alignment: .leading)
                    HubChip(title: "On", selected: tuning.blinks) { stage.tune { $0.blinks = true } }
                    HubChip(title: "Off", selected: !tuning.blinks) { stage.tune { $0.blinks = false } }
                    Spacer(minLength: 0)
                }
                StudioSlider(title: "Blinks every", value: tuning.blinkEvery, range: Tuning.blinkRange,
                             words: { String(format: "about %.1f s", $0) }, plain: plain.blinkEvery) { new in stage.tune { $0.blinkEvery = new } }
                    .disabled(!tuning.blinks)
                HubDivider()
                StudioSlider(title: "Head across", value: tuning.headAcross, range: Tuning.headRange,
                             words: degrees, plain: plain.headAcross) { new in stage.tune { $0.headAcross = new } }
                    .disabled(stage.headName == nil)
                StudioSlider(title: "Head up", value: tuning.headUp, range: Tuning.headRange,
                             words: degrees, plain: plain.headUp) { new in stage.tune { $0.headUp = new } }
                    .disabled(stage.headName == nil)
                if stage.headName == nil {
                    studioNote("No head bone was found, so his head cannot follow. Say which bone it is under His rig.", accent: true)
                }
                StudioSlider(title: "Lean across", value: tuning.leanAcross, range: Tuning.leanRange,
                             words: degrees, plain: plain.leanAcross) { new in stage.tune { $0.leanAcross = new } }
                StudioSlider(title: "Lean up", value: tuning.leanUp, range: Tuning.leanRange,
                             words: degrees, plain: plain.leanUp) { new in stage.tune { $0.leanUp = new } }
                HubDivider()
                StudioSlider(title: "Eyes sweep", value: tuning.sweep, range: Tuning.sweepRange,
                             words: { String(format: "%.0f%% of their range", $0 * 100) }, plain: plain.sweep) { new in stage.tune { $0.sweep = new } }
                StudioSlider(title: "Sweep takes", value: tuning.sweepTime, range: Tuning.sweepTimeRange,
                             words: { String(format: "%.1f s there and back", $0) }, plain: plain.sweepTime) { new in stage.tune { $0.sweepTime = new } }
                StudioSlider(title: "Turns in", value: tuning.turnQuick, range: Tuning.turnQuickRange,
                             words: { String(format: "%.0f%% of the way each frame", $0 * 100) }, plain: plain.turnQuick) { new in stage.tune { $0.turnQuick = new } }
                HubDivider()
                studioNote("His head and his lean follow the pointer as his eyes do, on top of whatever clip is playing. To see them here, pick where his eyes go under On the platform. The sweep is what his eyes do on duty in a focus session, and Turns in is how quickly he turns to walk. Blinking, the sweep and the turning show on him in the notch and on the desk, not here.")
            }
        }
    }
}

/// What he does when something lands in a clip: the hit-stop, the shake and the white
/// flash of a fighting game, and whether he is drawn on twos like hand-drawn animation.
struct StudioHits: View {
    @ObservedObject var stage: StudioStage
    private var tuning: Tuning { stage.tuning }
    private let plain = Tuning()

    private func name(_ frames: Double) -> String {
        switch frames {
        case 0: return "Smooth"
        case 12: return "12 (on twos)"
        case 8: return "8 (on threes)"
        default: return String(format: "%.0f", frames)
        }
    }

    private var lands: String {
        guard let showing = stage.showing else { return "Nothing is showing." }
        if stage.marks.isEmpty {
            return "Nothing is marked as landing in “\(showing)”. In Blender, a pose marker called hit or tap on the action marks the frame."
        }
        let list = stage.marks.map { String(format: "a %@ at %.2f s", $0.kind, $0.at) }.joined(separator: ", ")
        return "In “\(showing)”: \(list)."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("When something lands")
            HubCard {
                StudioSlider(title: "Freezes for", value: tuning.hitStop, range: Tuning.hitStopRange,
                             words: { String(format: "%.0f ms (%.1f frames)", $0 * 1000, $0 * 24) }, plain: plain.hitStop) { new in stage.tune { $0.hitStop = new } }
                StudioSlider(title: "Shakes", value: tuning.hitShake, range: Tuning.shareRange,
                             words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.hitShake) { new in stage.tune { $0.hitShake = new } }
                StudioSlider(title: "Flashes white", value: tuning.hitFlash, range: Tuning.shareRange,
                             words: { String(format: "%.0f%%", $0 * 100) }, plain: plain.hitFlash) { new in stage.tune { $0.hitFlash = new } }
                StudioSlider(title: "A light one", value: tuning.tapShare, range: Tuning.shareRange,
                             words: { String(format: "gets %.0f%% of that", $0 * 100) }, plain: plain.tapShare) { new in stage.tune { $0.tapShare = new } }
                HStack(spacing: 6) {
                    Text("Shows here").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 100, alignment: .leading)
                    HubChip(title: "On", selected: stage.hitsShow) { stage.hitsShow = true }
                    HubChip(title: "Off", selected: !stage.hitsShow) { stage.hitsShow = false }
                    Spacer(minLength: 0)
                }
                studioNote(lands)
                HubDivider()
                HStack(spacing: 6) {
                    Text("Drawn at").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 100, alignment: .leading)
                    ForEach(Tuning.frameChoices, id: \.self) { frames in
                        HubChip(title: name(frames), selected: tuning.frames == frames) { stage.tune { $0.frames = frames } }
                    }
                    Text("frames a second").font(.plex(size: 11)).foregroundColor(NotchTheme.muted)
                    Spacer(minLength: 0)
                }
                HubDivider()
                studioNote("A hit is a moment marked in a clip where something lands: his arms on the tab, a stomp, a jab. On a big one (a hit mark) he stops dead for a few frames, turns white and shakes, the way a fighting game sells a blow. A light one (a tap mark) gets a share of that. The manager's bang lands on the same frame. Drawn at 12, he moves on twos like hand-drawn animation: every pose is held for two frames, so the snaps read harder. With Reduce Motion switched on in System Settings he does none of the freezing, flashing or shaking.")
            }
        }
    }
}

/// The two lights every copy of him stands in.
struct StudioLight: View {
    @ObservedObject var stage: StudioStage
    private var tuning: Tuning { stage.tuning }
    private let plain = Tuning()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("The light on him")
            HubCard {
                StudioSlider(title: "Main light", value: tuning.light, range: Tuning.lightRange,
                             words: { String(format: "%.0f", $0) }, plain: plain.light) { new in stage.tune { $0.light = new } }
                StudioSlider(title: "Soft light", value: tuning.softLight, range: Tuning.softLightRange,
                             words: { String(format: "%.0f", $0) }, plain: plain.softLight) { new in stage.tune { $0.softLight = new } }
                StudioSlider(title: "From the side", value: tuning.lightAcross, range: Tuning.lightAcrossRange,
                             words: { String(format: "%+.0f°", $0) }, plain: plain.lightAcross) { new in stage.tune { $0.lightAcross = new } }
                StudioSlider(title: "From above", value: tuning.lightDown, range: Tuning.lightDownRange,
                             words: degrees, plain: plain.lightDown) { new in stage.tune { $0.lightDown = new } }
                HubDivider()
                studioNote("The main light casts the shading. The soft light fills the shadows, the same from everywhere. From the side is where the main light stands, to his left or his right of straight ahead.")
            }
        }
    }
}

/// What the model's bones and clips are called, for a rig the app cannot read by names.
struct StudioRig: View {
    @ObservedObject var stage: StudioStage
    @State private var showsClips = false
    private var rig: Rig { stage.tuning.rig }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("His rig")
            HubCard {
                Text(found).font(.plex(size: 12)).foregroundColor(NotchTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(stage.notes, id: \.self) { studioNote($0, accent: true) }
                HubDivider()
                bone("Left eye", rig.eyeL, byName: "eyeL") { name in stage.rig { $0.eyeL = name } }
                bone("Right eye", rig.eyeR, byName: "eyeR") { name in stage.rig { $0.eyeR = name } }
                bone("Head", rig.head, byName: "head") { name in stage.rig { $0.head = name } }
                HStack(spacing: 6) {
                    Text("Faces").font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 100, alignment: .leading)
                    HubChip(title: "As he is", selected: rig.faces == 0) { stage.rig { $0.faces = 0 } }
                    HubChip(title: "Quarter turn left", selected: rig.faces == -90) { stage.rig { $0.faces = -90 } }
                    HubChip(title: "Quarter turn right", selected: rig.faces == 90) { stage.rig { $0.faces = 90 } }
                    HubChip(title: "Half turn", selected: abs(rig.faces) == 180) { stage.rig { $0.faces = 180 } }
                    Spacer(minLength: 0)
                }
                HubDivider()
                HStack(spacing: 8) {
                    Text(renamed).font(.plex(size: 12)).foregroundColor(NotchTheme.ink)
                    Spacer(minLength: 0)
                    Button(showsClips ? "Hide the list" : "Show the list") { showsClips.toggle() }
                        .buttonStyle(HubButtonStyle(small: true))
                }
                if showsClips {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(ClipList.all, id: \.name) { entry in clip(entry.name) }
                    }
                }
                HubDivider()
                studioNote("For a model that was not made on the octopus's rig. Left as they are, the app goes by names: bones called eyeL, eyeR and head, and clips called as in the list. A change here reads the model again, here and on him. Faces turns a model that looks the wrong way.")
            }
        }
    }

    private var found: String {
        let eyes = stage.eyeNames.isEmpty ? "no eyes found" : "eyes \(stage.eyeNames.joined(separator: " and "))"
        let head = stage.headName.map { "head \($0)" } ?? "no head found"
        return "\(stage.bones.count) bones: \(eyes), \(head)."
    }

    private var renamed: String {
        let count = rig.uses.count
        return count == 0 ? "Every animation is looked for under its own name"
                          : "\(count) of his animations \(count == 1 ? "is" : "are") one of the model's under another name"
    }

    /// One bone to pick: by its name, or any bone in the model.
    private func bone(_ title: String, _ chosen: String?, byName: String, pick: @escaping (String?) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 100, alignment: .leading)
            Menu {
                Button("By its name (\(byName))") { pick(nil) }
                Divider()
                ForEach(stage.bones, id: \.self) { name in Button(name) { pick(name) } }
            } label: {
                HubMenuLabel(text: chosen ?? "by its name (\(byName))")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            Spacer(minLength: 0)
        }
    }

    /// One of the app's clips, and which of the model's own plays for it.
    private func clip(_ name: String) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.plex(size: 11.5)).foregroundColor(NotchTheme.ink).frame(width: 78, alignment: .leading)
            Menu {
                Button("Its own name") { stage.rig { $0.uses[name] = nil } }
                Divider()
                ForEach(stage.ownClips, id: \.self) { own in Button(own) { stage.rig { $0.uses[name] = own } } }
            } label: {
                HubMenuLabel(text: rig.uses[name] ?? (stage.ownClips.contains(name) ? "its own" : "not in the model"))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }
}

/// The numbers that shape the clip picked. Changed here, then made again in Blender.
struct StudioClipNumbers: View {
    @ObservedObject var stage: StudioStage
    @ObservedObject private var numbers = AnimationNumbers.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HubLabel("What shapes this animation")
            HubCard {
                if let problem = numbers.problem {
                    studioNote("Each animation is made in Blender from a handful of numbers: how long, how far, how fast. " + problem)
                } else if numbers.clips.isEmpty {
                    studioNote("Each animation is made in Blender from a handful of numbers: how long, how far, how fast. They can be changed here, and Blender makes the animation again in a few seconds. Nothing is run until you ask.")
                    HStack(spacing: 8) {
                        Button("Read the numbers") { Task { await numbers.read() } }
                            .buttonStyle(HubButtonStyle(primary: true, small: true))
                            .disabled(numbers.busy != nil)
                        status
                    }
                } else if let sheet = numbers.numbers(of: stage.clip) {
                    Text("\(sheet.name): \(sheet.about)")
                        .font(.plex(size: 12)).foregroundColor(NotchTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(sheet.numbers) { row in
                        if row.plain != nil {
                            StudioNumberRow(row: row, value: numbers.number(row, of: sheet.name)) { numbers.set($0, for: row, of: sheet.name) }
                        } else if row.plains != nil {
                            StudioListRow(row: row, values: numbers.list(row, of: sheet.name)) { numbers.set(list: $0, for: row, of: sheet.name) }
                        } else {
                            HStack(spacing: 10) {
                                Text(row.key).font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
                                Text("\(row.fixed ?? ""): \(row.note). Set in the script.")
                                    .font(.plex(size: 11.5)).foregroundColor(NotchTheme.muted)
                            }
                        }
                    }
                    HubDivider()
                    HStack(spacing: 8) {
                        Button("Make \(sheet.name) again") { Task { await numbers.make(sheet.name) } }
                            .buttonStyle(HubButtonStyle(primary: true, small: true))
                            .disabled(numbers.busy != nil || !numbers.waits(sheet.name))
                        Button("Back to the script's numbers") { numbers.backToTheScript(sheet.name) }
                            .buttonStyle(HubButtonStyle(small: true))
                            .disabled(numbers.busy != nil)
                        status
                    }
                    if numbers.waits(sheet.name), numbers.busy == nil {
                        studioNote("Changed here, not made yet.", accent: true)
                    }
                    studioNote("Making it again replaces this one animation in the Blender file with one made from these numbers, then exports the model. Anything changed by hand in Blender in this animation is lost. The Blender file as it was is kept next to it, ending in .blend1. The numbers that differ from the script's are kept next to the Blender file, in a file ending in .numbers.json.")
                } else {
                    studioNote("The script has no numbers for \(stage.clip).")
                }
            }
        }
    }

    @ViewBuilder private var status: some View {
        if let busy = numbers.busy {
            Text(busy).font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
        } else if let said = numbers.said {
            Text(said).font(.plex(size: 11.5)).foregroundColor(NotchTheme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A number as the page writes it: no more decimals than it needs.
private func trim(_ value: Double) -> String {
    var words = String(format: "%.3f", value)
    while words.hasSuffix("0") { words.removeLast() }
    if words.hasSuffix(".") { words.removeLast() }
    return words
}

/// One number: its name, a slider over its range, a box to type it in, and what it is for.
private struct StudioNumberRow: View {
    let row: ClipNumbers.Row
    let value: Double
    let set: (Double) -> Void
    @State private var typed = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text(row.key).font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
                Slider(value: Binding(get: { value }, set: set), in: range)
                    .controlSize(.small)
                    .tint(NotchTheme.ink)
                HubField(placeholder: "", text: $typed) {
                    if let number = Double(typed.trimmingCharacters(in: .whitespaces)) { set(number) }
                    typed = trim(value)
                }
                .frame(width: 72)
                Button("Reset") { set(row.plain ?? value) }
                    .buttonStyle(HubButtonStyle(small: true))
                    .opacity(abs(value - (row.plain ?? value)) < 0.0005 ? 0.35 : 1)
            }
            if !row.note.isEmpty {
                Text(row.note).font(.plex(size: 11)).foregroundColor(NotchTheme.muted).padding(.leading, 106)
            }
        }
        .onAppear { typed = trim(value) }
        .onChange(of: value) { _, new in typed = trim(new) }
    }

    private var range: ClosedRange<Double> {
        let low = row.low ?? 0
        return low...max(row.high ?? 1, low + 0.001)
    }
}

/// A few numbers that go together, typed with commas between them.
private struct StudioListRow: View {
    let row: ClipNumbers.Row
    let values: [Double]
    let set: (String) -> Bool
    @State private var typed = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Text(row.key).font(.plex(size: 12)).foregroundColor(NotchTheme.ink).frame(width: 96, alignment: .leading)
                HubField(placeholder: "", text: $typed) {
                    if !set(typed) { typed = words(values) }
                }
                Button("Reset") { _ = set(words(row.plains ?? values)) }
                    .buttonStyle(HubButtonStyle(small: true))
                    .opacity(values == (row.plains ?? values) ? 0.35 : 1)
            }
            Text(note).font(.plex(size: 11)).foregroundColor(NotchTheme.muted).padding(.leading, 106)
        }
        .onAppear { typed = words(values) }
        .onChange(of: values) { _, new in typed = words(new) }
    }

    private func words(_ values: [Double]) -> String { values.map(trim).joined(separator: ", ") }
    private var note: String {
        let count = "\(values.count) numbers, with commas between them. Press Return to take them."
        return row.note.isEmpty ? count : row.note + ". " + count
    }
}
