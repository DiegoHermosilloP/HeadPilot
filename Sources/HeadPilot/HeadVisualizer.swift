import SwiftUI
import SceneKit
import HeadPilotCore

/// Live head motion, shown two ways: a 3D head that mirrors yours, and position tracks
/// (turn 20° right → the marker sits 20° right of center).
///
/// Angles are shown relative to a center you can set, because the AirPods' idea of
/// "straight ahead" is arbitrary and drifts slowly.
struct HeadVisualizer: View {
    let sample: MotionSample
    @ObservedObject var settings: Settings
    var compact = false
    /// Head above the bars instead of beside them (for narrow spaces).
    var vertical = false

    /// Head angles that count as "straight ahead". Captured from the first reading, or "Set as center".
    @State private var center: MotionSample?
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var head = HeadModel()

    /// Rotation from center, in degrees, signed so that + is right / up / right-ear-down (as you'd say it).
    private var turn: Double { degrees(-wrap(sample.yaw - (center?.yaw ?? sample.yaw))) * (settings.invertYaw ? -1 : 1) }
    private var nod: Double { degrees(sample.pitch - (center?.pitch ?? sample.pitch)) * (settings.invertPitch ? -1 : 1) }
    private var tilt: Double { degrees(sample.roll - (center?.roll ?? sample.roll)) * (settings.invertRoll ? -1 : 1) }

    var body: some View {
        let config = settings.gestureConfig
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 24)) : AnyLayout(HStackLayout(alignment: .center, spacing: compact ? 20 : 32))
        layout {
            VStack(spacing: 10) {
                SceneView(scene: head.scene, pointOfView: head.camera, options: [])
                    .frame(width: compact ? 150 : 210, height: compact ? 150 : 210)
                    .accessibilityHidden(true)
                Button("Set as center") { center = sample }
                    .buttonStyle(.plain)
                    .font(Theme.small)
                    .foregroundStyle(Theme.ink)
                    .help("Use where your head points now as straight ahead")
            }
            VStack(spacing: compact ? 12 : 18) {
                AngleTrack(title: "Turn", negative: "Left", positive: "Right", degrees: turn,
                           fast: abs(sample.yawRate) >= config.flickRate)
                AngleTrack(title: "Nod", negative: "Down", positive: "Up", degrees: nod,
                           fast: abs(sample.pitchRate) >= config.nodRate)
                AngleTrack(title: "Tilt", negative: "Left ear", positive: "Right ear", degrees: tilt,
                           fast: abs(sample.rollRate) >= config.tiltRate)
                if !compact {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.pop).frame(width: 7, height: 7)
                        Text("Pink means you're moving fast enough for a gesture to count.")
                            .font(Theme.small).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                }
            }
        }
        .padding(compact ? 14 : 20)
        .background(Theme.paperDeep)
        .onAppear {
            if center == nil, sample.time != 0 { center = sample }
            head.setDark(colorScheme == .dark)
        }
        .onChange(of: colorScheme) { _, scheme in head.setDark(scheme == .dark) }
        .onChange(of: sample.time) { _, _ in
            if center == nil { center = sample }
            head.pose(turn: turn, nod: nod, tilt: tilt)
        }
    }

    private func wrap(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    private func degrees(_ r: Double) -> Double { r * 180 / .pi }
}

/// One axis: a track from -45° to +45° with a marker at the current angle.
private struct AngleTrack: View {
    let title: String
    let negative: String
    let positive: String
    let degrees: Double
    let fast: Bool
    private let range = 45.0

    var body: some View {
        let clamped = max(-range, min(range, degrees))
        let percent = Int((abs(clamped) / range * 100).rounded())
        let side = abs(degrees) < 1 ? L("centered") : L(degrees > 0 ? positive : negative).lowercased()

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(L(title)).font(.system(size: 14)).foregroundStyle(Theme.text)
                Spacer()
                Text(abs(degrees) < 1 ? L("Centered") : String(format: L("%.0f° %@ · %d%%"), abs(degrees), side, percent))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.muted)
            }
            GeometryReader { geo in
                let w = geo.size.width
                let mid = w / 2
                let x = mid + CGFloat(clamped / range) * (w / 2 - 8)
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.paper).frame(height: 8)
                    // Fill from center to the marker.
                    Capsule().fill(Theme.accent.opacity(0.35))
                        .frame(width: abs(x - mid), height: 8)
                        .offset(x: min(x, mid))
                    Rectangle().fill(Theme.ink.opacity(0.35)).frame(width: 1, height: 14).offset(x: mid)
                    Circle()
                        .fill(fast ? Theme.pop : Theme.ink)
                        .frame(width: 16, height: 16)
                        .shadow(color: (fast ? Theme.pop : Theme.ink).opacity(0.35), radius: fast ? 6 : 2)
                        .offset(x: x - 8)
                }
                .frame(height: 16)
                .animation(.linear(duration: 1.0 / 30), value: clamped)
                .animation(.easeOut(duration: 0.15), value: fast)
            }
            .frame(height: 16)
            HStack {
                Text(verbatim: "\(L(negative)) 45°")
                Spacer()
                Text(verbatim: "\(L(positive)) 45°")
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Theme.muted.opacity(0.8))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L(title))
        .accessibilityValue(abs(degrees) < 1 ? L("centered") : String(format: L("%.0f degrees %@"), abs(degrees), side))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A simple 3D head in the app's palette: white head, pink nose, cyan earbuds.
/// It faces you and moves like a mirror: turn right and it turns to your right.
final class HeadModel: ObservableObject {
    let scene = SCNScene()
    let camera = SCNNode()
    private let head = SCNNode()

    init() {
        scene.background.contents = NSColor(Theme.paperDeep)

        func material(_ color: Color, shiny: Bool = false) -> SCNMaterial {
            let m = SCNMaterial()
            m.diffuse.contents = NSColor(color)
            m.lightingModel = .physicallyBased
            m.roughness.contents = shiny ? 0.25 : 0.55
            return m
        }

        // Head: a slightly tall sphere.
        let skull = SCNNode(geometry: SCNSphere(radius: 1))
        skull.geometry?.materials = [material(.white)]
        skull.scale = SCNVector3(0.92, 1.05, 0.98)
        head.addChildNode(skull)

        // Nose, pointing toward you.
        let noseGeo = SCNCone(topRadius: 0, bottomRadius: 0.17, height: 0.38)
        noseGeo.materials = [material(Theme.pop)]
        let nose = SCNNode(geometry: noseGeo)
        nose.eulerAngles.x = .pi / 2
        nose.position = SCNVector3(0, -0.05, 1.08)
        head.addChildNode(nose)

        // Eyes.
        for x in [-0.33, 0.33] {
            let eye = SCNNode(geometry: SCNSphere(radius: 0.08))
            eye.geometry?.materials = [material(Theme.ink, shiny: true)]
            eye.position = SCNVector3(x, 0.25, 0.9)
            head.addChildNode(eye)
        }

        // Earbuds.
        for x in [-0.95, 0.95] {
            let bud = SCNNode(geometry: SCNSphere(radius: 0.19))
            bud.geometry?.materials = [material(Theme.accent, shiny: true)]
            bud.position = SCNVector3(x, -0.05, 0)
            head.addChildNode(bud)
            let stem = SCNNode(geometry: SCNCapsule(capRadius: 0.06, height: 0.5))
            stem.geometry?.materials = [material(Theme.accent, shiny: true)]
            stem.position = SCNVector3(x * 1.02, -0.32, 0.05)
            head.addChildNode(stem)
        }
        scene.rootNode.addChildNode(head)

        // Camera and soft lighting.
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 34
        camera.position = SCNVector3(0, 0.1, 4.6)
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.6, 0.5, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 650
        fill.light?.color = NSColor(Theme.paperDeep)
        scene.rootNode.addChildNode(fill)
    }

    /// SceneKit doesn't follow the app's appearance on its own.
    func setDark(_ dark: Bool) {
        scene.background.contents = NSColor(Color(hex: dark ? 0x10234A : 0xEEF6FF))
    }

    /// Degrees from center: + turn = right, + nod = up, + tilt = right ear down.
    func pose(turn: Double, nod: Double, tilt: Double) {
        let r = { (d: Double) in CGFloat(d * .pi / 180) }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 1.0 / 30
        // Mirror view: your right is the screen's right.
        head.eulerAngles = SCNVector3(-r(nod), r(turn), -r(tilt))
        SCNTransaction.commit()
    }
}
