import Foundation
import SceneKit

/// The empty scene the character stands in: a camera and two lights.
/// The app and the command-line checker both use it, so they show the same thing.
@MainActor
public final class Stage {
    public let scene = SCNScene()
    public let camera = SCNNode()
    private let key = SCNNode()
    private let fill = SCNNode()

    public static let fieldOfView: CGFloat = 32

    public init() {
        scene.background.contents = NSColor.clear

        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = Self.fieldOfView
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 100
        camera.position = SCNVector3(0, 0, 3.8)
        scene.rootNode.addChildNode(camera)

        key.light = SCNLight()
        key.light?.type = .directional
        scene.rootNode.addChildNode(key)

        fill.light = SCNLight()
        fill.light?.type = .ambient
        scene.rootNode.addChildNode(fill)
        light(Tuning())
    }

    /// Sets the two lights from the tuning: how strong each is, and where the main one comes from.
    public func light(_ tuning: Tuning) {
        key.light?.intensity = CGFloat(tuning.light)
        fill.light?.intensity = CGFloat(tuning.softLight)
        key.eulerAngles = SCNVector3(-tuning.lightDown * .pi / 180, tuning.lightAcross * .pi / 180, 0)
    }

    /// Places the camera so one unit of character is `share` of the view's width, and the
    /// character's middle sits `lower` points below the middle of the view.
    ///
    /// The island's view is taller than what shows: the top of it is above the screen. So
    /// the character has to sit lower than the middle, or his head is cut off.
    public func frame(viewSize: CGSize, share: CGFloat = 0.62, lower: CGFloat = 0) {
        guard viewSize.width > 1, viewSize.height > 1 else { return }
        let pointsPerUnit = viewSize.width * share
        let unitsTall = viewSize.height / pointsPerUnit
        let half = Self.fieldOfView / 2 * .pi / 180
        let distance = unitsTall / (2 * tan(half))
        camera.position = SCNVector3(0, lower / pointsPerUnit, distance)
    }
}
