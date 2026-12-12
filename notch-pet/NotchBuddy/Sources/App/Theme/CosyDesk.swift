import AppKit
import ImageIO
import SwiftUI

/// What the island's glass frosts while he is on a call: the desktop picture at the top middle
/// of the screen, where the island sits. Seeing what is really behind it would mean reading the
/// screen, which macOS asks the user for, and the app never asks for that. So, as in the user's
/// Figma, where the glass frosts the picture behind it, the colours of the desk show through the
/// glass and the windows under the island do not. With no picture to read (a moving desktop, say)
/// it falls back to the system's frost.
@MainActor
final class CosyDesk: ObservableObject {
    static let shared = CosyDesk()
    /// How much of the top middle of the screen is kept, in points: more than the biggest island,
    /// so the frost has what is round the island to blur in at its edges.
    nonisolated static let band = CGSize(width: 760, height: 340)

    /// The top middle of the screen as the desktop picture fills it, `band` in size.
    @Published private(set) var picture: NSImage?
    private var made: (url: URL, size: CGSize)?

    /// Reads the screen's desktop picture, when it is not the one already read.
    func refresh(for screen: NSScreen?) {
        guard let screen, let url = NSWorkspace.shared.desktopImageURL(for: screen) else {
            picture = nil
            made = nil
            return
        }
        let size = screen.frame.size
        if let made, made.url == url, made.size == size { return }
        made = (url, size)
        picture = Self.cut(url: url, screen: size, scale: screen.backingScaleFactor)
    }

    /// For pictures drawn off screen: frost this in place of the desktop.
    func use(_ picture: NSImage) {
        self.picture = picture
        made = nil
    }

    /// The top middle `band` of a screen the picture fills as macOS fills it: as small as still
    /// covers the screen, in its middle.
    nonisolated static func cut(url: URL, screen: CGSize, scale: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: max(screen.width, screen.height) * scale]
        guard let full = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let fill = max(screen.width / CGFloat(full.width), screen.height / CGFloat(full.height))
        let drawn = CGSize(width: CGFloat(full.width) * fill, height: CGFloat(full.height) * fill)
        // From the top left of the band, which is the top middle of the screen.
        let left = (screen.width - drawn.width) / 2 - (screen.width - band.width) / 2
        let top = (screen.height - drawn.height) / 2
        guard let context = CGContext(data: nil, width: Int(band.width * scale), height: Int(band.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        context.interpolationQuality = .high
        // Core Graphics counts up from the bottom.
        context.draw(full, in: CGRect(x: left, y: band.height - top - drawn.height, width: drawn.width, height: drawn.height))
        guard let cut = context.makeImage() else { return nil }
        return NSImage(cgImage: cut, size: band)
    }
}

/// The frost of the island's glass: the desk behind it (`CosyDesk`), blurred by Figma's frost,
/// and staying put on the screen while the island grows over it.
struct CosyFrost: View {
    @ObservedObject private var desk = CosyDesk.shared
    let glass: CosyGlassSpec

    var body: some View {
        if let picture = desk.picture {
            GeometryReader { geo in
                Image(nsImage: picture)
                    .resizable()
                    .frame(width: CosyDesk.band.width, height: CosyDesk.band.height)
                    .offset(x: (geo.size.width - CosyDesk.band.width) / 2)
                    .blur(radius: glass.frost / 2, opaque: true)
            }
        } else {
            FrostedBackdrop()
        }
    }
}
