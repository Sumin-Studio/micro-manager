import Foundation
import SceneKit

/// The two-tone light (`Tuning.toon`). A few lines of shader on each of his materials:
/// a point facing the light keeps its colour, one turned away is multiplied by the
/// shadow colour, with a clean line between. The model's own normals say which way each
/// point faces, so a model made for it has them smoothed into simple shapes (the real
/// cat's are, in make_cat_real.py); otherwise every small bump would show.
@MainActor
enum Toon {
    static let source = """
    #pragma arguments
    float3 toonLight;
    float3 toonShadow;
    float toonEdge;
    float toonSoft;
    #pragma body
    float toonLit = smoothstep(toonEdge - toonSoft, toonEdge + toonSoft, dot(normalize(_surface.normal), toonLight));
    _output.color.rgb *= mix(toonShadow, float3(1.0), toonLit);
    """

    /// The way to the light as seen from the camera (x to the right, y up, z toward you):
    /// the same way the stage's main light comes from.
    static func toward(_ tuning: Tuning) -> SCNVector3 {
        let across = tuning.lightAcross * .pi / 180, down = tuning.lightDown * .pi / 180
        return SCNVector3(sin(across), cos(across) * sin(down), cos(across) * cos(down))
    }

    /// The shadow colour, as the shader wants it: linear, not as the hex digits are written.
    static func shadow(_ tuning: Tuning) -> SCNVector3 {
        let digits = Tuning.colour(tuning.toonShadow) ?? Tuning().toonShadow
        let value = Int(digits, radix: 16) ?? 0xFFFFFF
        func linear(_ byte: Int) -> CGFloat {
            let c = Double(byte & 255) / 255
            return CGFloat(c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
        }
        return SCNVector3(linear(value >> 16), linear(value >> 8), linear(value))
    }

    /// Puts the light on every material under `root`, or takes it off when the tuning says no.
    static func apply(_ tuning: Tuning, under root: SCNNode) {
        root.enumerateHierarchy { node, _ in
            for material in node.geometry?.materials ?? [] {
                guard tuning.toon else {
                    if material.shaderModifiers?[.fragment] == source { material.shaderModifiers = nil }
                    continue
                }
                if material.shaderModifiers?[.fragment] != source {
                    material.shaderModifiers = [.fragment: source]
                }
                material.setValue(NSValue(scnVector3: toward(tuning)), forKey: "toonLight")
                material.setValue(NSValue(scnVector3: shadow(tuning)), forKey: "toonShadow")
                material.setValue(NSNumber(value: tuning.toonEdge), forKey: "toonEdge")
                material.setValue(NSNumber(value: tuning.toonSoft), forKey: "toonSoft")
            }
        }
    }
}
