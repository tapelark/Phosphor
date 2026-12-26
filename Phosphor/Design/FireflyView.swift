import SwiftUI

enum FireflyPose: String, CaseIterable, Sendable {
    /// Awake and unimpressed: protection is on.
    case on
    /// Looking something up.
    case checking
    /// The answer is "Blocked."
    case blocked
    /// The answer is "Not blocked." or "Allowed."
    case fine
    /// Looking away: it does not see which sites are opened.
    case away
    case starting, paused, off
    /// No antennae and no attitude, for serious pages.
    case sober
}

/// The firefly, drawn in code so that it can move between any two poses.
///
/// Everything is measured in R, the radius of its body. The antennae reach outside the
/// body, so the view asks for `boxScale` times R on each side and draws in the middle.
struct FireflyView: View {
    /// The side of the drawing box, in R. The body's centre is the box's centre.
    nonisolated static let boxScale: CGFloat = 3.3

    let pose: FireflyPose
    /// The body's radius. Nil takes it from the space the view is given, which must then
    /// be a square of `boxScale` R.
    var radius: CGFloat?
    /// 0 awake to 1 asleep while it is being slid: the lids follow the finger. Only the
    /// light is still that of the pose.
    var drowsiness: CGFloat?
    /// Blinks now and then. Only on Home, and only while protection is on.
    var blinks = false
    /// Looks left and right for as long as something is being looked up.
    var isLookingAround = false

    private let motion = Motion()
    @State private var blink: CGFloat = 0
    @State private var glance: CGFloat = 0

    var body: some View {
        FireflyDrawing(look: look)
            .frame(
                width: radius.map { $0 * Self.boxScale },
                height: radius.map { $0 * Self.boxScale }
            )
            // Callers place the body; the antennae may stick out of the frame.
            .frame(width: radius.map { $0 * 2 }, height: radius.map { $0 * 2 })
            .task(id: blinks && motion.allowsIdleMotion) {
                if blinks, motion.allowsIdleMotion { await keepBlinking() }
            }
            .task(id: isLookingAround && motion.allowsIdleMotion) {
                if isLookingAround, motion.allowsIdleMotion { await keepLookingAround() }
            }
            .accessibilityHidden(true)
    }

    private var look: FireflyLook {
        var look = FireflyLook(drowsiness == nil ? pose : .on)
        if let drowsiness {
            look.fallAsleep(drowsiness)
            look.ember = FireflyLook(pose).ember
        }
        look.lid += (1 - look.lid) * blink
        look.gazeX += (0.32 - look.gazeX) * glance
        return look
    }

    private func keepBlinking() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(.random(in: 6...11)))
            guard !Task.isCancelled else { break }
            withAnimation(.easeIn(duration: 0.07)) { blink = 1 }
            try? await Task.sleep(for: .milliseconds(70))
            withAnimation(.easeOut(duration: 0.07)) { blink = 0 }
        }
        blink = 0
    }

    private func keepLookingAround() async {
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: 0.9)) { glance = glance == 0 ? 1 : 0 }
            try? await Task.sleep(for: .milliseconds(900))
        }
        withAnimation(.easeInOut(duration: 0.2)) { glance = 0 }
    }
}

/// The numbers behind a pose. Any two can be mixed.
struct FireflyLook: Equatable, Sendable {
    /// How much of the eye the lid covers.
    var lid: CGFloat = 0.20
    /// Degrees. Negative lifts the right side.
    var tilt: CGFloat = -6
    /// Where the pupils look, in eye radii.
    var gazeX: CGFloat = 0.28
    var gazeY: CGFloat = 0.12
    /// How far the antennae hang.
    var droop: CGFloat = 0
    var antennae: CGFloat = 1
    /// The line of a closed eye.
    var crease: CGFloat = 0
    /// The happy arcs that take the place of the eyes.
    var joy: CGFloat = 0
    /// The light has turned to ember.
    var ember: CGFloat = 0
    /// The light is out.
    var out: CGFloat = 0

    init(_ pose: FireflyPose) {
        switch pose {
        case .on: break
        case .checking: (lid, tilt, gazeX, gazeY) = (0.08, 0, -0.32, 0.05)
        case .blocked: (lid, tilt, gazeX, gazeY) = (0.34, 0, 0.30, 0.22)
        case .fine: (tilt, joy) = (-4, 1)
        case .away: (lid, tilt, gazeX, gazeY) = (0.16, -12, 0.46, -0.16)
        case .starting: (lid, tilt, gazeX, gazeY, droop) = (0.50, 2, 0.05, 0.38, 0.18)
        case .paused: (lid, tilt, gazeX, gazeY, droop, crease, ember) = (1, 5, 0.05, 0.38, 0.3, 1, 1)
        case .off: (lid, tilt, gazeX, gazeY, droop, crease, out) = (1, 6, 0.05, 0.38, 0.5, 1, 1)
        case .sober: (tilt, gazeX, antennae) = (0, 0, 0)
        }
    }

    /// The light stays as it is until the finger lets go; only the face falls asleep.
    mutating func fallAsleep(_ amount: CGFloat) {
        let amount = min(max(amount, 0), 1)
        let asleep = FireflyLook(.paused)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * amount }
        lid = mix(lid, asleep.lid)
        tilt = mix(tilt, asleep.tilt)
        gazeX = mix(gazeX, asleep.gazeX)
        gazeY = mix(gazeY, asleep.gazeY)
        droop = mix(droop, asleep.droop)
        crease = max(0, (amount - 0.85) / 0.15)
    }

    fileprivate var numbers: AnimatableNumbers {
        get {
            AnimatableNumbers([lid, tilt, gazeX, gazeY, droop, antennae, crease, joy, ember, out].map(Double.init))
        }
        set {
            let v = newValue.values.map { CGFloat($0) }
            guard v.count == 10 else { return }
            (lid, tilt, gazeX, gazeY, droop) = (v[0], v[1], v[2], v[3], v[4])
            (antennae, crease, joy, ember, out) = (v[5], v[6], v[7], v[8], v[9])
        }
    }
}

private struct FireflyDrawing: View, Animatable {
    var look: FireflyLook

    nonisolated var animatableData: AnimatableNumbers {
        get { look.numbers }
        set { look.numbers = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / FireflyView.boxScale
            // Drawn in units of R around the body's centre.
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: radius, y: radius)
            FireflyPainter(look: look, pixel: 1 / max(radius * context.environment.displayScale, 1))
                .draw(in: &context)
        }
    }
}

private struct FireflyPainter {
    let look: FireflyLook
    /// The size of one pixel in R, for shapes that must overlap to leave no seam.
    let pixel: CGFloat

    // The head line: a curve from side to side that arches in the middle, so the light
    // reads as a glowing belly and never as a grin.
    private static let line: CGFloat = 0.30
    private static let arch: CGFloat = -0.34
    /// Where the head line meets the body's edge, and the height of the control point of
    /// the piece of it that lies inside.
    private static let cut: (x: CGFloat, y: CGFloat, control: CGFloat) = {
        func y(_ t: CGFloat) -> CGFloat { line + 2 * arch * t * (1 - t) }
        func x(_ t: CGFloat) -> CGFloat { -1.3 + 2.6 * t }
        var outside: CGFloat = 0, inside: CGFloat = 0.5
        for _ in 0..<40 {
            let t = (outside + inside) / 2
            if x(t) * x(t) + y(t) * y(t) > 1 { outside = t } else { inside = t }
        }
        let slope = 2 * arch * (1 - 2 * inside) / 2.6
        return (-x(inside), y(inside), y(inside) - slope * x(inside))
    }()

    private var head: Color { .ink.mix(with: .offHead, by: look.out, in: .device) }
    private var lidColor: Color { .raspberry.mix(with: .offLid, by: look.out, in: .device) }
    private var light: Color {
        .glow.mix(with: .ember, by: look.ember, in: .device).mix(with: .offLamp, by: look.out, in: .device)
    }

    func draw(in context: inout GraphicsContext) {
        drawAntennae(in: context)
        context.rotate(by: .degrees(look.tilt))
        drawBody(in: context)
        drawEye(at: CGPoint(x: -0.39, y: -0.27), in: context)
        drawEye(at: CGPoint(x: 0.39, y: -0.27), in: context)
    }

    private func drawAntennae(in context: GraphicsContext) {
        guard look.antennae > 0.01 else { return }
        for side in [(root: -0.28, bend: -0.27, tip: CGPoint(x: -0.52, y: -1.36)),
                     (root: 0.30, bend: 0.33, tip: CGPoint(x: 0.64, y: -1.30))] {
            let tip = CGPoint(
                x: side.tip.x * (1 + look.droop * 0.6),
                y: side.tip.y + look.droop * 0.7 + (1 - look.antennae) * 0.6
            )
            var path = Path()
            path.move(to: CGPoint(x: side.root, y: -0.8))
            path.addQuadCurve(to: tip, control: CGPoint(x: side.bend, y: -1.18))
            context.stroke(path, with: .color(head), style: StrokeStyle(lineWidth: 0.16, lineCap: .round))
            context.fill(circle(tip, 0.145), with: .color(head))
        }
    }

    private func drawBody(in context: GraphicsContext) {
        let (x, y, control) = Self.cut
        let edge = Angle(radians: atan2(y, x))

        // The light goes a little way under the head, so no ground shows between them.
        var belly = Path()
        belly.move(to: CGPoint(x: -x, y: y - 0.04))
        belly.addQuadCurve(to: CGPoint(x: x, y: y - 0.04), control: CGPoint(x: 0, y: control - 0.04))
        belly.addArc(center: .zero, radius: 1, startAngle: edge, endAngle: .degrees(180) - edge, clockwise: false)
        belly.closeSubpath()
        context.fill(belly, with: .color(light))

        var top = Path()
        top.addArc(center: .zero, radius: 1, startAngle: .degrees(180) - edge, endAngle: .degrees(360) + edge, clockwise: false)
        top.addQuadCurve(to: CGPoint(x: -x, y: y), control: CGPoint(x: 0, y: control))
        top.closeSubpath()
        context.fill(top, with: .color(head))
    }

    private func drawEye(at centre: CGPoint, in context: GraphicsContext) {
        var context = context
        context.translateBy(x: centre.x, y: centre.y)
        context.scaleBy(x: 0.36, y: 0.36)

        if look.joy < 0.99 {
            var open = context
            open.scaleBy(x: 1, y: 1 - look.joy)
            drawOpenEye(in: open)
        }
        if look.crease > 0.01 {
            var line = Path()
            line.move(to: CGPoint(x: -0.6, y: 0.12))
            line.addQuadCurve(to: CGPoint(x: 0.6, y: 0.12), control: CGPoint(x: 0, y: 0.8))
            stroke(line, share: look.crease, color: head, width: 0.09 / 0.36, in: context)
        }
        if look.joy > 0.01 {
            var arc = Path()
            arc.move(to: CGPoint(x: -0.7, y: 0.3))
            arc.addQuadCurve(to: CGPoint(x: 0.7, y: 0.3), control: CGPoint(x: 0, y: -0.85))
            stroke(arc, share: look.joy, color: .white, width: 0.12 / 0.36, in: context)
        }
    }

    private func drawOpenEye(in context: GraphicsContext) {
        guard look.lid < 0.995 else {
            context.fill(circle(.zero, 1), with: .color(lidColor))
            return
        }
        let edge = -1 + 2 * max(look.lid, 0)
        let white = segment(below: edge)
        context.fill(white, with: .color(.white))
        context.drawLayer { layer in
            layer.clip(to: white)
            layer.fill(circle(CGPoint(x: look.gazeX, y: look.gazeY), 0.54), with: .color(.ink))
        }
        if look.lid > 0.005 {
            context.fill(segment(above: min(edge + pixel / 0.36, 1)), with: .color(lidColor))
        }
    }

    // MARK: - Shapes

    private func circle(_ centre: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius))
    }

    /// The part of the unit circle below a level line. Two halves that meet are cleaner
    /// than one drawn over the other, which leaves a fringe around the eye.
    private func segment(below level: CGFloat) -> Path {
        let angle = Angle(radians: asin(level))
        var path = Path()
        path.addArc(center: .zero, radius: 1, startAngle: angle, endAngle: .degrees(180) - angle, clockwise: false)
        path.closeSubpath()
        return path
    }

    private func segment(above level: CGFloat) -> Path {
        let angle = Angle(radians: asin(level))
        var path = Path()
        path.addArc(center: .zero, radius: 1, startAngle: .degrees(180) - angle, endAngle: .degrees(360) + angle, clockwise: false)
        path.closeSubpath()
        return path
    }

    /// Strokes the middle `share` of a line, so that it grows from its centre.
    private func stroke(_ path: Path, share: CGFloat, color: Color, width: CGFloat, in context: GraphicsContext) {
        let share = min(share, 1)
        context.stroke(
            path.trimmedPath(from: 0.5 - share / 2, to: 0.5 + share / 2),
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round)
        )
    }
}
