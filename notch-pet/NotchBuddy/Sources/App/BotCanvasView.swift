import SwiftUI
import AppKit

// Upstream's BotCanvasView and MiniBotCanvasView moved to Avatar/AvatarHost.swift
// (AvatarHost, MiniAvatarHost). Only the frame clock remains here.

// MARK: - Frame clock

/// The character's engine has always moved one `update(dt: 0.05)` per display frame (its look,
/// colour, springs and particles are tuned to that). One engine step per drawn frame: a
/// perfectly regular rhythm, which is what the motion is tuned to.
@MainActor
enum MochiFrameClock {
    /// The island screen's refresh rate, looked up at most every 2 s.
    private static var fpsCache: (value: Double, at: CFTimeInterval) = (60, -10)
    static var displayFPS: Double {
        let now = CACurrentMediaTime()
        if now - fpsCache.at > 2 {
            let fps = IslandWindowController.islandScreen().maximumFramesPerSecond
            fpsCache = (Double(min(120, max(30, fps))), now)
        }
        return fpsCache.value
    }

    static func interval(fps: Double) -> TimeInterval { 0.9 / fps }

    static func advance(_ renderer: AvatarRenderer) {
        renderer.update(dt: 0.05)
    }
}
