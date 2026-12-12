import CoreText
import SwiftUI

/// A small repeatable random source: the same moment of an effect always draws the same.
private struct Dice {
    var state: UInt64
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}

/// Words as outlines, one letter at a time, so that each letter can lean, be set tight
/// against the next one, and be turned, sized and wiggled by itself.
@MainActor
enum Lettering {
    /// The outlines are made for letters this tall, then scaled.
    static let em: CGFloat = 100

    struct Letter {
        /// The letter's outline, with its middle at 0, 0 and y going down.
        let shape: Path
        /// Where that middle goes in the word.
        let at: CGPoint
        /// Half the letter's own size, swell and all.
        let half: CGSize
        /// How far this letter swells. Kanji, small kana and marks like ！ swell less than
        /// the rest, so that they can still be read.
        let swell: CGFloat

        func moved(x: CGFloat, y: CGFloat) -> Letter {
            Letter(shape: shape, at: CGPoint(x: at.x + x, y: at.y + y), half: half, swell: swell)
        }
    }

    struct Word {
        let letters: [Letter]
        /// The room the word takes, swell and all, with its middle at 0, 0.
        let box: CGRect
    }

    private static var words: [String: Word] = [:]
    private static var glyphs: [String: (shape: Path, advance: CGFloat)] = [:]

    /// `text` set letter by letter. `puff` is how far each letter swells and `close` how far
    /// it sits over the next, both as a share of the letters' height. `wide` stretches them
    /// and `slant` leans them, in degrees.
    ///
    /// With `top` above 0 the word goes in two rows: that many letters on the top row and
    /// the rest under it, `step` to the right, `gap` apart and `lower` times the size.
    static func word(_ text: String, font: String, wide: Double, slant: Double, puff: Double, close: Double, upright: Bool = false,
                     top: Int = 0, step: Double = 0, gap: Double = 0, lower: Double = 1) -> Word {
        let all = Array(text)
        let count = upright ? 0 : min(max(top, 0), all.count - 1)
        let key = "\(upright ? "|" : "-")\(font)|\(wide)|\(slant)|\(puff)|\(close)|\(count)|\(step)|\(gap)|\(lower)|\(text)"
        if let kept = words[key] { return kept }
        var letters = row(text, font: font, wide: wide, slant: slant, puff: puff, close: close, upright: upright)
        if count > 0 {
            let over = row(String(all[..<count]), font: font, wide: wide, slant: slant, puff: puff, close: close, upright: false)
            let size = CGFloat(lower)
            let under = row(String(all[count...]), font: font, wide: wide, slant: slant, puff: puff, close: close, upright: false).map {
                Letter(shape: $0.shape.applying(CGAffineTransform(scaleX: size, y: size)),
                       at: CGPoint(x: $0.at.x * size, y: $0.at.y * size),
                       half: CGSize(width: $0.half.width * size, height: $0.half.height * size), swell: $0.swell * size)
            }
            let overRoom = room(of: over), underRoom = room(of: under)
            if !overRoom.isNull, !underRoom.isNull {
                // Each row is centred, then the two are stepped apart: top to the left, lower to the right.
                let aside = CGFloat(step) * em / 2
                let down = overRoom.maxY + CGFloat(gap) * em - underRoom.minY
                letters = over.map { $0.moved(x: -overRoom.midX - aside, y: 0) }
                    + under.map { $0.moved(x: -underRoom.midX + aside, y: down) }
            }
        }
        let box = room(of: letters)
        guard !box.isNull else { return Word(letters: [], box: .zero) }
        let word = Word(letters: letters.map { $0.moved(x: -box.midX, y: -box.midY) }, box: box.offsetBy(dx: -box.midX, dy: -box.midY))
        // The sliders make a new one at every step: not kept for ever.
        if words.count > 400 { words.removeAll() }
        words[key] = word
        return word
    }

    /// The room some letters take, swell and all.
    private static func room(of letters: [Letter]) -> CGRect {
        var box = CGRect.null
        for letter in letters {
            box = box.union(CGRect(x: letter.at.x - letter.half.width, y: letter.at.y - letter.half.height,
                                   width: letter.half.width * 2, height: letter.half.height * 2))
        }
        return box
    }

    /// One row of letters, from 0 along the way it runs.
    private static func row(_ text: String, font: String, wide: Double, slant: Double, puff: Double, close: Double, upright: Bool) -> [Letter] {
        var letters: [Letter] = []
        // The far edge of the last letter, along the way the word runs, and its size that way.
        var edge: CGFloat = 0
        var last: CGFloat = 0
        for character in text {
            let glyph = glyph(character, font: font, wide: wide, slant: slant)
            let ink = glyph.shape.boundingRect
            guard !ink.isNull, !ink.isEmpty else {
                // A space between words: wide enough that the bulges round the letters either
                // side do not close it, and the next letter starts clear of the last.
                edge += max(glyph.advance, em * 0.3) + 2 * CGFloat(puff) * em + CGFloat(max(close, 0)) * em
                continue
            }
            let swell = CGFloat(puff) * em * (isFine(character) ? 0.42 : 1)
            let half = CGSize(width: ink.width / 2 + swell, height: ink.height / 2 + swell)
            let along = 2 * (upright ? half.height : half.width)
            // A thin letter is never swallowed whole by its neighbour.
            let over = letters.isEmpty ? 0 : min(CGFloat(close) * em, 0.45 * min(along, last))
            let from = edge - over
            let at = upright ? CGPoint(x: 0, y: from + half.height) : CGPoint(x: from + half.width, y: ink.midY)
            letters.append(Letter(shape: glyph.shape.applying(CGAffineTransform(translationX: -ink.midX, y: -ink.midY)), at: at, half: half, swell: swell))
            edge = from + along
            last = along
        }
        return letters
    }

    /// Letters with fine gaps in them: kanji, with many strokes close together, the small
    /// kana, and marks like ！ and ？ with a dot under them. Swollen as far as the rest,
    /// their gaps close up and they read as something else.
    private static func isFine(_ character: Character) -> Bool {
        guard let first = character.unicodeScalars.first?.value else { return false }
        if (0x4E00...0x9FFF).contains(first) || (0x3400...0x4DBF).contains(first) || (0xF900...0xFAFF).contains(first) { return true }
        return "ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮ！？!?…・：；:;".contains(character)
    }

    /// One letter's outline as the font draws it: x from its left, y down from the line it stands on.
    private static func glyph(_ character: Character, font name: String, wide: Double, slant: Double) -> (shape: Path, advance: CGFloat) {
        let key = "\(name)|\(wide)|\(slant)|\(character)"
        if let kept = glyphs[key] { return kept }
        let font = CTFontCreateWithName(name as CFString, em, nil)
        let words = NSAttributedString(string: String(character), attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(words)
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            // A letter the face does not have comes from another one: each run says which.
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let found = attributes[kCTFontAttributeName as String] else { continue }
            let runFont = found as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &places)
            for index in 0..<count {
                // CoreText has y going up: turned over here.
                var move = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: places[index].x, ty: -places[index].y)
                if let glyph = CTFontCreatePathForGlyph(runFont, glyphs[index], &move) { outline.addPath(glyph) }
            }
        }
        // Wider, and leaning: what is above the line it stands on goes to the right.
        let stretch = CGAffineTransform(a: CGFloat(wide), b: 0, c: -CGFloat(tan(slant * .pi / 180)), d: 1, tx: 0, ty: 0)
        let made = (shape: Path(outline).applying(stretch), advance: CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) * CGFloat(wide))
        if glyphs.count > 2000 { glyphs.removeAll() }
        glyphs[key] = made
        return made
    }
}

/// Draws one moment of an effect. The whole picture comes from the effect, the time and
/// where he is, so the overlay, the Studio's preview and a test picture all show the same.
///
/// The burst comes out of him and thins away to nothing: it has no edge anywhere.
///
/// An effect that is a hit (see `Effect.hits`) is drawn the way hand-drawn animation and
/// fighting games draw one. First the impact frames: one frame each, in two tones and
/// nothing between, white then black then the colour, with fat spikes, lines and the spark
/// in the opposite tone, all pointing at where it landed. Then the burst, with a spiked
/// spark, a ring and fast streaks flying out in steps, and everything kicked up and down
/// for a third of a second. Drawn 24 times a second.
@MainActor
enum EffectArt {
    /// `focus` is the middle of his body, in the canvas's own points, and `body` is how far
    /// round him to leave clear. `saying` stands in for the effect's own big word (the
    /// countdown's number). `calm` is for Reduce Motion: no flash, no shake, nothing flying in,
    /// and nothing of a hit.
    ///
    /// Everything in an effect is a share of one height: its words, how far it spreads, the
    /// spark, the shake. That height comes from him, `scale` times half his own height
    /// (`body`), so the effect is small next to him and stays against him, wherever he is.
    /// It is never taller than the screen.
    static func draw(_ e: Effect, time t: Double, saying: String? = nil, calm: Bool, scale: Double,
                     around focus: CGPoint, body: CGFloat, context: GraphicsContext, size: CGSize) {
        guard t >= 0, t < e.seconds, size.width > 1, size.height > 1 else { return }
        // Drawn as one sheet, so that fading it in and out does not show one stroke through another.
        var sheet = context
        // A hit is there at once: its first frame is the point of it.
        let risen = !calm && e.frames > 0 ? 1 : min(1, t / (calm ? 0.2 : 0.05))
        sheet.opacity = max(0, risen * min(1, (e.seconds - t) / 0.22))
        sheet.drawLayer { ctx in
            paint(e, time: t, saying: saying, calm: calm, scale: scale, focus: focus, body: body, context: ctx, size: size)
        }
    }

    /// Before a hit lands: the screen round him dims and thin lines are drawn in toward
    /// him, while he winds up. `w` is how long he has been winding up, in seconds.
    static func wind(_ e: Effect, time w: Double, scale: Double, around focus: CGPoint, body: CGFloat,
                     context: GraphicsContext, size: CGSize) {
        guard w >= 0, e.dark > 0, size.width > 1, size.height > 1 else { return }
        let H = unit(body: body, scale: scale, in: size)
        let grown = smooth(w / 0.35)
        let reach = max(e.reach * H, body * 4) * (0.65 + 0.35 * grown)
        let all = Path(CGRect(origin: .zero, size: size))
        var back = context
        back.clipToLayer { mask in
            mask.fill(all, with: .radialGradient(
                Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.45),
                                 .init(color: .white.opacity(0), location: 1)]),
                center: focus, startRadius: 0, endRadius: reach))
        }
        back.fill(all, with: .color(e.ink.color.opacity(e.dark * 0.6 * grown)))
        var dice = Dice(state: UInt64(Int(w * 12)) &* 7919 &+ 3)
        let room = body * (3.2 - 1.2 * grown)
        back.fill(lines(toward: focus, clear: CGSize(width: room, height: room), reach: reach, pulled: 1, count: 56, dice: &dice),
                  with: .color(e.paper.color.opacity(0.55 * grown)))
    }

    /// The height everything in an effect is a share of: so many times half his height
    /// (`body`), never more than the screen, and never less than `least`: in the notch
    /// he is a few points tall, and words that small could not be read.
    static func unit(body: CGFloat, scale: Double, in size: CGSize) -> CGFloat {
        min(size.height, max(max(body, 1) * CGFloat(scale), least))
    }
    /// The unit for him at his smallest, in the notch.
    static let least: CGFloat = 170

    /// How near the words sit. The user (12 Dec 2026): "It should be a lot closer to the
    /// actual model itself. It's very detached and very far away. They're almost like
    /// little micro reactions." So a word over him starts at the tips of his ears and a
    /// word under him at his feet (`tuckOver` and `tuckUnder`, shares of half his
    /// height: he stands a little low in his view, so his feet are further from its
    /// middle than his ears), and letters down his sides stand at his flanks (`flank`:
    /// he is narrower than he is tall). Set against pictures of the real cat
    /// (`EffectPictures`).
    static let tuckOver = 0.95
    static let tuckUnder = 1.12
    static let flank = 0.62

    private static func smooth(_ x: Double) -> Double {
        let held = min(max(x, 0), 1)
        return held * held * (3 - 2 * held)
    }

    private static func paint(_ e: Effect, time t: Double, saying: String?, calm: Bool, scale: Double,
                              focus: CGPoint, body: CGFloat, context: GraphicsContext, size: CGSize) {
        // `screen` is the screen's own height. `H` is the effect's: what its sizes are shares of.
        let W = size.width, screen = size.height
        let H = unit(body: body, scale: scale, in: size)
        let hit = !calm && e.hits
        // The impact frames come first, and the burst starts when they are over.
        let stark = calm ? 0 : e.frames
        let frame = Int(t * 24)
        let u = max(0, t - Double(stark) / 24)

        // A hit kicks everything that is drawn up and down, hardest at the start.
        var ctx = context
        if hit {
            var kicked = Dice(state: UInt64(frame) &* 2654435761 &+ 29)
            let far = e.shake * 0.045 * H * max(0, 1 - t / 0.32)
            ctx.translateBy(x: (kicked.next() - 0.5) * far * 0.7, y: (frame % 2 == 0 ? 1 : -1) * far)
        }

        // Drawn "on twos": the lines and the shake change twelve times a second.
        var dice = Dice(state: UInt64(calm ? 0 : Int(u * 12)) &* 7919 &+ 17)
        let jolt = calm ? 0 : e.shake * 0.03 * H * max(0.2, 1 - u / 0.7)
        let shake = CGSize(width: (dice.next() - 0.5) * 2 * jolt, height: (dice.next() - 0.5) * 2 * jolt)

        let em = e.size * H
        let big = saying ?? e.words
        let letters = Array(big)
        // Two rows only where the word runs across: by him, or in the middle of the screen.
        let rows = e.place != .sides && !e.upright
        let box = Lettering.word(big, font: e.font, wide: e.wide, slant: e.slant, puff: e.puff, close: e.close, upright: e.upright,
                                 top: rows ? Int(e.topRow) : 0, step: e.rowStep, gap: e.rowGap, lower: e.rowSize).box
        // The room the word takes, with the line and the bulges round it.
        let round = (e.outlineWidth + e.band1Width + e.band2Width + e.band3Width) * em
        let half = CGSize(width: box.width / 2 * em / Lettering.em + round, height: box.height / 2 * em / Lettering.em + round)
        // The line under the big word: its letters' height, the room it takes and half its width.
        let smallEm = em * e.smallSize
        let under = e.small.isEmpty ? 0 : smallEm + em * 0.22
        let smallHalf = e.small.isEmpty ? 0 : Lettering.word(e.small, font: e.font, wide: e.wide, slant: e.slant, puff: e.puff, close: e.close).box.width / 2
            * smallEm / Lettering.em + round * e.smallSize
        // Words go under him when there is room, over him when he is low on the screen.
        let below = focus.y < screen * 0.6

        // The middle of the burst, the middle of the big word, and the room the burst leaves.
        let centre = e.place == .middle ? CGPoint(x: W / 2, y: screen / 2) : focus
        var middle = CGPoint(x: W / 2, y: screen / 2 - under / 2)
        var clear = CGSize(width: half.width * 1.15, height: half.height + under + em * 0.2)
        let column = body * flank + em * 0.6
        // Down either side the letters sit as close as they do in a word.
        let drop = em * max(0.5, 1.1 + 2 * e.puff - e.close)
        var top = focus.y + em * 0.3
        switch e.place {
        case .middle:
            break
        case .byHim:
            let gap = body * (below ? tuckUnder : tuckOver) + em * 0.1
            middle = CGPoint(x: focus.x, y: below ? focus.y + gap + half.height : focus.y - gap - under - half.height)
            // Kept on the screen.
            let edge = em * 0.25
            // Kept on the screen, the line under it too: in English it can be the wider of the two.
            let widest = max(half.width, smallHalf)
            if W > 2 * (widest + edge) { middle.x = min(max(middle.x, widest + edge), W - widest - edge) }
            if screen > 2 * (half.height + edge) + under {
                middle.y = min(max(middle.y, half.height + edge), screen - half.height - under - edge)
            }
            clear = CGSize(width: max(body * 1.6, abs(middle.x - centre.x) + half.width * 1.15),
                           height: max(body * 1.6, abs(middle.y - centre.y) + half.height + under + em * 0.2))
        case .sides:
            let tall = Double(letters.count) * drop
            top = below ? focus.y + em * 0.3 : focus.y - tall
            top = min(max(top, em * 0.7), max(em * 0.7, screen - tall))
            clear = CGSize(width: column + em * 0.8, height: max(body * 1.6, top + tall - focus.y, focus.y - top))
        }
        // The middle of all of it, him and his words together, and how far from there it has
        // to go to hold both. The burst is held to that, so that it stays round him and
        // his words and does not spread over the screen.
        var heart = centre
        var span = max(clear.width, clear.height) * 1.2
        if e.place == .byHim {
            let high = min(centre.y - body, middle.y - half.height), low = max(centre.y + body, middle.y + half.height + under)
            let widest = max(half.width, smallHalf)
            let left = min(centre.x - body, middle.x - widest), right = max(centre.x + body, middle.x + widest)
            heart = CGPoint(x: (left + right) / 2, y: (high + low) / 2)
            span = max(right - left, low - high) / 2 * 1.3
        }
        let reach = max(e.reach * H, span)
        // Wider than the screen, so that the kick never shows an edge of it.
        let all = Path(CGRect(origin: .zero, size: size).insetBy(dx: -0.1 * screen, dy: -0.1 * screen))
        // Where it lands: at his feet, where his arms come down.
        let landing = e.place == .middle ? centre : CGPoint(x: focus.x, y: focus.y + body * 0.85)
        let spark = max(e.spark * H, body * 0.9)

        if frame < stark {
            impact(e, frame: frame, centre: centre, heart: heart, landing: landing, focus: focus, body: body,
                   reach: reach, spark: spark, context: ctx, size: size)
            return
        }

        // Everything behind the words thins out to nothing with distance from him and them.
        var back = ctx
        back.clipToLayer { mask in
            mask.fill(all, with: .radialGradient(
                Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.5),
                                 .init(color: .white.opacity(0), location: 1)]),
                center: heart, startRadius: 0, endRadius: reach))
        }
        if e.wash > 0 {
            back.fill(all, with: .radialGradient(
                Gradient(stops: [.init(color: e.paper.color.opacity(0), location: 0.15),
                                 .init(color: e.paper.color.opacity(e.wash), location: 0.7)]),
                center: centre, startRadius: 0, endRadius: reach))
        }
        if e.tone { back.fill(tone(around: centre, within: heart, reach: reach), with: .color(e.tint(e.dotColour).opacity(0.9))) }
        // Behind his words, colour: a ground in one of the bulges' colours and fat rays in
        // the other, fanning out from him. This is what says what kind of moment it is. It
        // is whole behind the words and fades away to nothing at its edges, so that on a
        // desktop it never sits there as a blob with an edge. It never covers him.
        var cloudRoom = CGSize.zero
        if e.rays > 0 {
            let grown = calm ? 1 : 1 - pow(1 - min(1, u / 0.1), 2)
            let onWords = e.place != .sides
            let heart = onWords ? CGPoint(x: middle.x, y: middle.y + under / 2) : focus
            let wide = ((onWords ? half.width : clear.width) * (1.5 + 0.8 * e.rays) + em * 0.4) * (0.7 + 0.3 * grown)
            let tall = ((onWords ? half.height + under / 2 : clear.height) * (1.9 + 1.0 * e.rays) + em * 0.4) * (0.7 + 0.3 * grown)
            cloudRoom = CGSize(width: abs(heart.x - centre.x) + wide * 0.6, height: abs(heart.y - centre.y) + tall * 0.6)
            var sky = ctx
            // It thins away toward him too, so that he is never covered and nothing ends in a line.
            sky.clipToLayer { mask in
                mask.fill(all, with: .color(.white))
                mask.blendMode = .destinationOut
                if focus.y < body * 2.5 {
                    // He is at the top of the screen: it comes out from under him.
                    mask.fill(all, with: .linearGradient(
                        Gradient(colors: [.white, .white.opacity(0)]),
                        startPoint: CGPoint(x: 0, y: focus.y + body * 0.9), endPoint: CGPoint(x: 0, y: focus.y + body * 0.9 + em * 0.45)))
                } else {
                    mask.fill(all, with: .radialGradient(
                        Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.5), .init(color: .white.opacity(0), location: 1)]),
                        center: focus, startRadius: 0, endRadius: body * 2.2))
                }
            }
            // Whole in the middle, gone by the edge: an oval, as wide and as tall as the words need.
            sky.clipToLayer { mask in
                var oval = mask
                oval.translateBy(x: heart.x, y: heart.y)
                oval.scaleBy(x: 1, y: tall / wide)
                // It holds its colour behind the words, then eases away to nothing, so that
                // no edge shows. It must not be strongest in the middle and thin from there
                // on: that is a glow, and it reads as light coming off the letters.
                let whole = 0.6 - 0.5 * e.raysSoft
                let stops: [Gradient.Stop] = (0...16).map { step in
                    let along = Double(step) / 16
                    let gone = min(max((along - whole) / (1 - whole), 0), 1)
                    let eased = gone * gone * (3 - 2 * gone)
                    return .init(color: .white.opacity(1 - eased), location: along)
                }
                oval.fill(Path(ellipseIn: CGRect(x: -wide, y: -wide, width: wide * 2, height: wide * 2)), with: .radialGradient(
                    Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: wide))
            }
            sky.fill(all, with: .color(e.tint(e.band2).opacity(0.75 + 0.25 * e.rays)))
            let turned = calm ? 0 : (u * e.steps).rounded(.down) / e.steps * 0.4
            sky.fill(beams(from: focus, reach: hypot(heart.x - focus.x, heart.y - focus.y) + hypot(wide, tall) * 1.4, turned: turned),
                     with: .color(e.tint(e.band1).opacity(0.75 + 0.25 * e.rays)))
        }
        if e.lines {
            var moved = back
            moved.translateBy(x: shake.width / 2, y: shake.height / 2)
            // They shoot in from outside, then hold.
            let pulled = calm ? 1 : 1 + 1.4 * pow(1 - min(1, u / 0.16), 2)
            // They stop short of the cloud, if there is one.
            let room = CGSize(width: max(clear.width, cloudRoom.width), height: max(clear.height, cloudRoom.height))
            moved.fill(lines(toward: centre, clear: room, reach: reach, pulled: pulled, dice: &dice),
                       with: .color(e.ink.color.opacity(0.88)))
        }
        if e.flash, !calm, u < 0.1 {
            back.fill(all, with: .color(e.paper.color.opacity((1 - u / 0.1) * 0.6)))
        }

        if hit {
            // What flies out moves in steps, like hand-drawn animation, not smoothly.
            let smooth = u
            let u = (smooth * e.steps).rounded(.down) / e.steps
            // The streaks where his arms came down linger for two frames.
            if e.smear, smooth < 2.0 / 24 {
                back.fill(smears(focus: focus, body: body, landing: landing),
                          with: .color(e.paper.color.opacity(0.85 - smooth * 9)))
            }
            // Two rings spread along the ground from where it landed, the second a beat behind.
            if e.ring > 0 {
                for (late, thin) in [(0.0, 1.0), (0.07, 0.5)] {
                    let p = (u - late) / 0.5
                    guard p >= 0, p < 1 else { continue }
                    let out = 1 - pow(1 - p, 3)
                    let wide = body * 0.7 + reach * 0.95 * out
                    let round = Path(ellipseIn: CGRect(x: landing.x - wide, y: landing.y - wide * 0.4, width: wide * 2, height: wide * 0.8))
                    let thick = max(1.5, e.ring * 0.026 * H * (1 - p) * thin)
                    back.stroke(round, with: .color(e.ink.color.opacity(1 - p)), lineWidth: thick + 5 * (1 - p))
                    back.stroke(round, with: .color(e.paper.color.opacity(1 - p)), lineWidth: thick)
                }
            }
            // Fast streaks fly out, each its own way: long while they are quick, shorter as
            // they slow, then gone. The same ones every time.
            if e.shards, u < 0.4 {
                let p = u / 0.4
                let out = 1 - pow(1 - p, 3)
                var bits = Dice(state: 4242)
                for index in 0..<30 {
                    let angle = (Double(index) + bits.next()) / 30 * 2 * .pi
                    let quick = 0.45 + bits.next() * 1.0
                    let far = spark * 0.6 + reach * 0.85 * quick * out
                    let long = reach * (0.05 + 0.2 * quick) * pow(1 - p, 1.5)
                    let thick = H * (0.003 + 0.007 * bits.next()) * (1 - p * 0.6)
                    let way = CGSize(width: cos(angle), height: sin(angle) * 0.8)
                    let head = CGPoint(x: landing.x + way.width * far, y: landing.y + way.height * far)
                    let tail = CGPoint(x: head.x - way.width * long, y: head.y - way.height * long)
                    let waist = CGPoint(x: head.x - way.width * long * 0.25, y: head.y - way.height * long * 0.25)
                    var bit = Path()
                    bit.move(to: head)
                    bit.addLine(to: CGPoint(x: waist.x - way.height * thick, y: waist.y + way.width * thick))
                    bit.addLine(to: tail)
                    bit.addLine(to: CGPoint(x: waist.x + way.height * thick, y: waist.y - way.width * thick))
                    bit.closeSubpath()
                    let tone = index % 3
                    back.fill(bit, with: .color(tone == 0 ? e.tint(e.band1) : tone == 1 ? e.tint(e.band2) : e.paper.color))
                }
            }
            // The spark: big at once, a little bigger, and gone in a quarter of a second.
            if e.spark > 0, u < 0.26 {
                let p = u / 0.26
                let size = spark * (0.95 + 0.9 * (1 - pow(1 - p, 2)))
                var shape = Dice(state: UInt64(Int(u * 24)) &* 104729 &+ 7)
                var lit = ctx
                lit.opacity = 1 - p * p
                let outer = star(at: landing, radius: size, points: 14, dice: &shape)
                lit.stroke(outer, with: .color(e.ink.color), style: StrokeStyle(lineWidth: max(3, H * 0.008), lineJoin: .miter))
                lit.fill(outer, with: .color(e.tint(e.band2)))
                lit.fill(star(at: landing, radius: size * 0.55, points: 10, dice: &shape), with: .color(e.paper.color))
                lit.fill(flare(at: landing, long: size * 3.0 * (1 - p), thick: size * 0.09, tilt: -6), with: .color(e.paper.color))
            }
        }

        func pop(from start: Double) -> Double {
            guard !calm else { return 1 }
            let v = min(1, max(0, (u - start) / 0.18)) - 1
            // Three times the size, down past its own size, and back: a slam.
            return 3 - 2 * (1 + 2.70158 * v * v * v + 1.70158 * v * v)
        }

        if e.place == .sides {
            // One letter after another down either side of him, each with its own shiver.
            var placed: [(text: String, at: CGPoint, tilt: Double, pop: Double, turn: Int)] = []
            for (side, x) in [focus.x - column, focus.x + column].enumerated() {
                for (row, letter) in letters.enumerated() {
                    let start = Double(row) * 0.09 + Double(side) * 0.045
                    guard u >= start else { continue }
                    let shiver = CGSize(width: (dice.next() - 0.5) * 2 * jolt, height: (dice.next() - 0.5) * 2 * jolt)
                    let y = top + (Double(row) + 0.5 + Double(side) * 0.35) * drop
                    placed.append((String(letter), CGPoint(x: x + shiver.width, y: y + shiver.height),
                                   row % 2 == 0 ? e.tilt : -e.tilt, pop(from: start), row + side * 3))
                }
            }
            // Every rim first, then every letter: one letter's rim never covers the next letter.
            for part in [Part.under, .over] {
                for one in placed {
                    stamp(one.text, at: one.at, em: em, tilt: one.tilt, pop: one.pop, top: e.colour.color, bottom: e.fade.color,
                          style: e, time: t, calm: calm, turn: one.turn, part: part, in: ctx)
                }
            }
            return
        }

        let place = CGPoint(x: middle.x + shake.width, y: middle.y + shake.height)
        stamp(big, at: place, em: em, tilt: e.tilt, pop: pop(from: 0),
              top: e.colour.color, bottom: e.fade.color, style: e, time: t, calm: calm, upright: e.upright, rows: rows, in: ctx)
        if !e.mark.isEmpty, u >= 0.1 {
            stamp(e.mark, at: CGPoint(x: place.x + half.width + em * 0.1, y: place.y - half.height + em * 0.1),
                  em: em * 0.8, tilt: e.tilt + 16, pop: pop(from: 0.1),
                  top: e.tint(e.markColour), bottom: e.tint(e.markColour), style: e, time: t, calm: calm, turn: 3, in: ctx)
        }
        if !e.small.isEmpty, u >= 0.22 {
            stamp(e.small, at: CGPoint(x: place.x, y: place.y + half.height + smallEm * 0.5 + em * 0.04),
                  em: smallEm, tilt: -e.tilt / 2, pop: pop(from: 0.22),
                  top: e.tint(e.underColour), bottom: e.tint(e.underColour), style: e, time: t, calm: calm, turn: 5, loose: 0.35, in: ctx)
        }
    }

    /// One impact frame: a flat ground in one tone and everything on it in the opposite
    /// one: white with dark marks, black with light ones, or the colour with dark ones,
    /// in the order the effect gives.
    private static func impact(_ e: Effect, frame: Int, centre: CGPoint, heart: CGPoint, landing: CGPoint, focus: CGPoint,
                               body: CGFloat, reach: Double, spark: Double, context ctx: GraphicsContext, size: CGSize) {
        // Two tones and nothing between: a flat ground, and everything on it in the other one.
        let order = Array(e.order)
        let ground: Color, mark: Color, strength: Double
        switch order.isEmpty ? "w" : order[frame % order.count] {
        case "b": ground = e.ink.color; mark = e.paper.color; strength = e.dark
        case "c": ground = e.tint(e.band2); mark = e.ink.color; strength = min(0.95, e.dark + 0.05)
        default:  ground = e.paper.color; mark = e.ink.color; strength = min(0.95, e.dark + 0.05)
        }
        // A little wider than the burst that follows, and still with no edge. It is round
        // him and his words, not the whole screen.
        let far = reach * 1.2
        let all = Path(CGRect(origin: .zero, size: size).insetBy(dx: -0.1 * size.height, dy: -0.1 * size.height))
        var back = ctx
        back.clipToLayer { mask in
            mask.fill(all, with: .radialGradient(
                Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.55),
                                 .init(color: .white.opacity(0), location: 1)]),
                center: heart, startRadius: 0, endRadius: far))
        }
        back.fill(all, with: .color(ground.opacity(strength)))

        var dice = Dice(state: UInt64(frame) &* 104729 &+ 11)
        // With a spark, everything points at where it landed. Without one, at him: the shock.
        let sparks = e.spark > 0
        let point = sparks ? landing : centre
        let size = spark * (frame == 0 ? 0.9 : 1.2)
        let room = sparks ? size * 1.2 : body * 1.9
        // Fat sharp spikes from all round, pointing at where it landed: out at the edge
        // they run into one mass. Then the thin lines between them.
        back.fill(spikes(toward: point, clear: room, reach: far, dice: &dice), with: .color(mark))
        back.fill(lines(toward: point, clear: CGSize(width: room, height: room), reach: far, pulled: 1, count: 64, dice: &dice),
                  with: .color(mark.opacity(0.95)))
        if e.smear { back.fill(smears(focus: focus, body: body, landing: landing), with: .color(mark)) }
        guard sparks else { return }
        ctx.fill(star(at: landing, radius: size, points: 14, dice: &dice), with: .color(mark))
        ctx.fill(star(at: landing, radius: size * 0.5, points: 10, dice: &dice), with: .color(ground))
        ctx.fill(flare(at: landing, long: size * 3.6, thick: size * 0.1, tilt: -6), with: .color(mark))
        ctx.fill(flare(at: landing, long: size * 2.1, thick: size * 0.07, tilt: 84), with: .color(mark))
    }

    /// Fat wedges from far out, each with its point toward the middle and none like the
    /// next: some reach right in, some stop short. Far out they overlap into one mass.
    private static func spikes(toward centre: CGPoint, clear: Double, reach: Double, count: Int = 22, dice: inout Dice) -> Path {
        var path = Path()
        for index in 0..<count {
            let angle = (Double(index) + dice.next()) / Double(count) * 2 * .pi
            let near = clear * (1.0 + dice.next() * dice.next() * 3.2)
            let half = reach * (0.03 + dice.next() * 0.11)
            let tip = CGPoint(x: centre.x + cos(angle) * near, y: centre.y + sin(angle) * near)
            let far = CGPoint(x: centre.x + cos(angle) * reach * 1.1, y: centre.y + sin(angle) * reach * 1.1)
            let across = CGSize(width: -sin(angle) * half, height: cos(angle) * half)
            path.move(to: tip)
            path.addLine(to: CGPoint(x: far.x + across.width, y: far.y + across.height))
            path.addLine(to: CGPoint(x: far.x - across.width, y: far.y - across.height))
            path.closeSubpath()
        }
        return path
    }

    /// A spiked star: long points and short ones in turn, none quite like the next.
    private static func star(at centre: CGPoint, radius: Double, points: Int, dice: inout Dice) -> Path {
        var shape = Path()
        for index in 0..<(points * 2) {
            let long = index % 2 == 0
            let angle = (Double(index) + (dice.next() - 0.5) * 0.5) / Double(points * 2) * 2 * .pi
            let out = long ? radius * (0.72 + dice.next() * 0.56) : radius * 0.36 * (0.8 + dice.next() * 0.4)
            let point = CGPoint(x: centre.x + cos(angle) * out, y: centre.y + sin(angle) * out)
            if index == 0 { shape.move(to: point) } else { shape.addLine(to: point) }
        }
        shape.closeSubpath()
        return shape
    }

    /// A long thin diamond through the spark, like the glint of a lens.
    private static func flare(at centre: CGPoint, long: Double, thick: Double, tilt: Double) -> Path {
        var shape = Path()
        shape.move(to: CGPoint(x: -long, y: 0))
        shape.addLine(to: CGPoint(x: 0, y: -thick))
        shape.addLine(to: CGPoint(x: long, y: 0))
        shape.addLine(to: CGPoint(x: 0, y: thick))
        shape.closeSubpath()
        return shape.applying(CGAffineTransform(rotationAngle: tilt * .pi / 180))
            .applying(CGAffineTransform(translationX: centre.x, y: centre.y))
    }

    /// The smear of an arm coming down, either side of him: a crescent from up and out
    /// to where it landed, thick in the middle and sharp at both ends.
    private static func smears(focus: CGPoint, body: CGFloat, landing: CGPoint) -> Path {
        var shape = Path()
        for side in [-1.0, 1.0] {
            let from = CGPoint(x: focus.x + side * body * 2.4, y: focus.y - body * 1.5)
            let to = CGPoint(x: landing.x + side * body * 1.3, y: landing.y + body * 0.2)
            shape.move(to: from)
            shape.addQuadCurve(to: to, control: CGPoint(x: focus.x + side * body * 4.4, y: focus.y + body * 0.1))
            shape.addQuadCurve(to: from, control: CGPoint(x: focus.x + side * body * 3.3, y: focus.y + body * 0.15))
            shape.closeSubpath()
        }
        return shape
    }

    /// Which of a word to draw: what is behind it, its letters, or all of it.
    private enum Part { case all, under, over }

    /// One word in block print: heavy sharp letters in one solid colour, and behind them
    /// bulges in solid colours, each reaching further out than the last. Each letter is
    /// turned, lifted and sized a little for good (the jumble), and keeps wiggling while
    /// the word shows, with each bulge a beat behind the one before.
    private static func stamp(_ text: String, at point: CGPoint, em: Double, tilt: Double, pop: Double,
                              top: Color, bottom: Color, style e: Effect, time: Double, calm: Bool,
                              turn seed: Int = 0, upright: Bool = false, rows: Bool = false, loose: Double = 1,
                              part: Part = .all, in context: GraphicsContext) {
        // `loose` is how much of the jumble and the wiggle this word gets: less for a line
        // that is there to be read.
        let jumble = e.jumble * loose, wiggle = e.wiggle * loose
        let word = Lettering.word(text, font: e.font, wide: e.wide, slant: e.slant, puff: e.puff, close: e.close, upright: upright,
                                  top: rows ? Int(e.topRow) : 0, step: e.rowStep, gap: e.rowGap, lower: e.rowSize)
        guard !word.letters.isEmpty else { return }
        var ctx = context
        ctx.translateBy(x: point.x, y: point.y)
        ctx.rotate(by: .degrees(tilt))
        let scale = em / Lettering.em * pop
        ctx.scaleBy(x: scale, y: scale)

        let unit = Double(Lettering.em)
        let line = e.outlineWidth * unit
        let drop = e.shadeDrop * unit
        func soft(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
        func hard(_ width: Double) -> StrokeStyle {
            e.sharp ? StrokeStyle(lineWidth: width, lineCap: .butt, lineJoin: .miter, miterLimit: 3) : soft(width)
        }

        // The bulges, from the nearest out: each one's colour and how far out it reaches.
        var bulges: [(colour: Color, reach: Double)] = []
        var reach = line
        for (paint, width) in [(e.band1, e.band1Width), (e.band2, e.band2Width), (e.band3, e.band3Width)] where width > 0 {
            reach += width * unit
            bulges.append((e.tint(paint), reach))
        }

        // Where a letter is at this moment. `late` and `gain` are for what trails behind it.
        func placed(_ index: Int, in base: GraphicsContext, late: Double = 0, gain: Double = 1) -> GraphicsContext {
            let letter = word.letters[index]
            var dice = Dice(state: UInt64(index + seed * 31) &* 0x9E37_79B9 &+ 5)
            let side: Double = (index + seed) % 2 == 0 ? 1 : -1
            var turn = jumble * (side * 3 + (dice.next() - 0.5) * 6)
            var move = CGSize(width: 0, height: jumble * (-side * 0.035 + (dice.next() - 0.5) * 0.05) * unit)
            let size = 1 + jumble * (dice.next() - 0.5) * 0.22
            var squash = 0.0
            if !calm, wiggle > 0 {
                // It runs along the word like a wave, each letter a little out of step.
                let stepped = ((time - late) * e.steps).rounded(.down) / e.steps
                let beat = 2 * Double.pi * e.wiggleRate * stepped
                let phase = Double(index + seed) * 1.15 + dice.next() * 0.9
                turn += gain * wiggle * 6 * sin(beat + phase)
                move.height += gain * wiggle * 0.05 * unit * sin(beat + phase + 1.3)
                move.width += gain * wiggle * 0.02 * unit * cos(beat + phase * 0.7)
                squash = gain * wiggle * 0.06 * sin(beat + phase + 2.1)
            }
            var one = base
            one.translateBy(x: letter.at.x + move.width, y: letter.at.y + move.height)
            one.rotate(by: .degrees(turn))
            one.scaleBy(x: size * (1 + squash), y: size * (1 - squash))
            return one
        }

        if part != .over {
            if drop > 0 {
                var low = ctx
                low.translateBy(x: drop * 0.7, y: drop)
                for index in word.letters.indices {
                    let one = placed(index, in: low)
                    one.fill(word.letters[index].shape, with: .color(e.shade.color))
                    one.stroke(word.letters[index].shape, with: .color(e.shade.color), style: soft(2 * (Double(word.letters[index].swell) + reach)))
                }
            }
            // The furthest first. Their corners are round: that is the bulge.
            for (level, bulge) in bulges.enumerated().reversed() {
                var back = ctx
                let far = e.bandShift * unit * Double(level + 1)
                back.translateBy(x: far * 0.6, y: far)
                for index in word.letters.indices {
                    let one = placed(index, in: back, late: 0.045 * Double(level + 1), gain: 1 + 0.3 * Double(level + 1))
                    one.fill(word.letters[index].shape, with: .color(bulge.colour))
                    one.stroke(word.letters[index].shape, with: .color(bulge.colour), style: soft(2 * (Double(word.letters[index].swell) + bulge.reach)))
                }
            }
        }
        guard part != .under else { return }

        // Then the letters, last to first, so that each sits over the one after it.
        for index in word.letters.indices.reversed() {
            let letter = word.letters[index]
            let one = placed(index, in: ctx)
            let fat = Double(letter.swell) * 2
            if line > 0 {
                one.fill(letter.shape, with: .color(e.outline.color))
                one.stroke(letter.shape, with: .color(e.outline.color), style: hard(fat + 2 * line))
            }
            // One solid colour, unless the effect gives a second one to fade to.
            let body: GraphicsContext.Shading = top == bottom ? .color(top) : .linearGradient(
                Gradient(colors: [top, bottom]),
                startPoint: CGPoint(x: 0, y: word.box.minY - letter.at.y + word.box.height * 0.2),
                endPoint: CGPoint(x: 0, y: word.box.maxY - letter.at.y))
            one.fill(letter.shape, with: body)
            if fat > 0 { one.stroke(letter.shape, with: body, style: hard(fat)) }

            guard e.shine > 0 else { continue }
            // The shine: what is left of the letter when the same letter, moved down and to
            // the right, is taken out of it. Set in from the letter's edge.
            let slim = max(0, fat - 0.05 * unit)
            let wide = e.shineWidth * unit * (e.puff > 0 ? 0.5 + 0.5 * Double(letter.swell) / (e.puff * unit) : 1)
            let moved = letter.shape.applying(CGAffineTransform(translationX: wide * 0.78, y: wide))
            var lit = one
            lit.clipToLayer { mask in
                mask.fill(letter.shape, with: .color(.white))
                if slim > 0 { mask.stroke(letter.shape, with: .color(.white), style: soft(slim)) }
                mask.blendMode = .destinationOut
                mask.fill(moved, with: .color(.white))
                if slim > 0 { mask.stroke(moved, with: .color(.white), style: soft(slim)) }
            }
            let room = CGRect(x: -letter.half.width, y: -letter.half.height, width: letter.half.width * 2, height: letter.half.height * 2)
            lit.fill(Path(room), with: .color(e.paper.color.opacity(e.shine)))
        }
    }

    /// Fat rays from a point, with gaps as wide as they are, all the way round.
    private static func beams(from centre: CGPoint, reach: Double, count: Int = 9, turned: Double) -> Path {
        var shape = Path()
        var dice = Dice(state: 314)
        for index in 0..<count {
            let middle = (Double(index) + 0.5) / Double(count) * 2 * .pi + turned
            let half = .pi / Double(count) * (0.36 + dice.next() * 0.3)
            shape.move(to: centre)
            shape.addLine(to: CGPoint(x: centre.x + cos(middle - half) * reach, y: centre.y + sin(middle - half) * reach))
            shape.addLine(to: CGPoint(x: centre.x + cos(middle + half) * reach, y: centre.y + sin(middle + half) * reach))
            shape.closeSubpath()
        }
        return shape
    }

    /// Thin wedges from far out, pointing at him and stopping short of him and his words.
    private static func lines(toward centre: CGPoint, clear: CGSize, reach: Double, pulled: Double,
                              count: Int = 96, dice: inout Dice) -> Path {
        var path = Path()
        for index in 0..<count {
            let angle = (Double(index) + dice.next()) / Double(count) * 2 * .pi
            let inner = (1.05 + dice.next() * 0.4) * pulled
            let half = reach * (0.004 + dice.next() * 0.013)
            let tip = CGPoint(x: centre.x + cos(angle) * clear.width * inner, y: centre.y + sin(angle) * clear.height * inner)
            let far = CGPoint(x: centre.x + cos(angle) * reach * 1.05, y: centre.y + sin(angle) * reach * 1.05)
            let across = CGSize(width: -sin(angle) * half, height: cos(angle) * half)
            path.move(to: tip)
            path.addLine(to: CGPoint(x: far.x + across.width, y: far.y + across.height))
            path.addLine(to: CGPoint(x: far.x - across.width, y: far.y - across.height))
            path.closeSubpath()
        }
        return path
    }

    /// Halftone: a ring of dots round him that grow with distance. They fill the whole
    /// round area the fade is drawn in (`heart`, out to `reach`), so they never stop at a
    /// straight edge: the user saw the top cut off flat when they only filled a square
    /// round him.
    private static func tone(around centre: CGPoint, within heart: CGPoint, reach: Double) -> Path {
        let gap = max(6, reach / 26)
        var dots = Path()
        var row = 0
        var y = heart.y - reach
        while y < heart.y + reach {
            var x = heart.x - reach + (row % 2 == 0 ? 0 : gap / 2)
            while x < heart.x + reach {
                let along = (hypot(x - centre.x, y - centre.y) / reach - 0.38) / 0.45
                if along > 0, hypot(x - heart.x, y - heart.y) < reach {
                    let r = gap * 0.5 * min(1, along)
                    dots.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                }
                x += gap
            }
            y += gap / 2
            row += 1
        }
        return dots
    }
}

/// An effect at one moment, as a view. The Studio's preview and the test picture use it.
/// A dark dot stands in for him, so it shows where the burst sits round him.
struct EffectStill: View {
    let effect: Effect
    let time: Double
    var saying: String? = nil
    var calm = false
    /// Where he is, as a share of the view. The notch is at the top, in the middle.
    var avatar = EffectStill.notch
    /// Half his height, as a share of the view's height. `onDesk` and `inNotch` are what
    /// he is on an 800 point screen. `close` is close in on him, so that an effect his
    /// size fills the picture.
    var room = EffectStill.onDesk
    /// A picture of him to draw in place of the dot, in a square view of which he
    /// fills the middle 0.6 (as on the desk).
    var pet: NSImage? = nil
    /// How big the effect is next to him (see `EffectArt.unit`).
    var scale = EffectBook.plainScale
    /// The anger marks by his head, and how many: he has them while he is cross.
    var marks = AngerMarks()
    var cross = 0

    static let onDesk = 0.09
    static let inNotch = 0.02
    static let close = 0.16

    static let notch = UnitPoint(x: 0.5, y: 0.035)
    static let desk = UnitPoint(x: 0.3, y: 0.72)

    var body: some View {
        Canvas { context, size in
            let focus = CGPoint(x: avatar.x * size.width, y: avatar.y * size.height)
            let r = room * size.height
            if let pet {
                let side = r / 0.3
                context.draw(Image(nsImage: pet), in: CGRect(x: focus.x - side / 2, y: focus.y - side / 2, width: side, height: side))
            } else {
                context.fill(Path(ellipseIn: CGRect(x: focus.x - r, y: focus.y - r, width: r * 2, height: r * 2)),
                             with: .color(NotchTheme.effectInk.opacity(0.85)))
            }
            if time < 0 {
                // Before the hit: he has been winding up for this long.
                if !calm { EffectArt.wind(effect, time: -time, scale: scale, around: focus, body: r, context: context, size: size) }
            } else {
                EffectArt.draw(effect, time: time, saying: saying, calm: calm, scale: scale, around: focus, body: r, context: context, size: size)
            }
            // The dot stands in for his body.
            AngerMarkArt.draw(marks, times: AngerMarkArt.times(count: cross, at: max(time, 0) + 0.5), calm: calm,
                              body: focus, radius: r, context: context)
        }
    }
}
