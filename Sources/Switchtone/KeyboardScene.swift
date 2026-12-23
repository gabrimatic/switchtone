import SwiftUI

/// Switchtone drawn in the three colours: a keyboard types by itself, each key goes down, and its sound rises
/// from the place where the key sits. The sound has the shape of the chosen switch.
///
/// With `play` set, the keyboard can be played: a click presses the key under the pointer, and dragging runs
/// across the keys.
struct KeyboardScene: View {
    var profile: Profile = .tactile
    /// Off, every sound rises from the middle.
    var spatial = true
    /// The keys still move, and nothing rises.
    var silent = false
    var play: (@MainActor (Int64, Bool) -> Void)?

    private struct Tap {
        let code: Int64
        let down: Date
        var up: Date?
    }

    @State private var taps: [Tap] = []
    @State private var held: Int64?
    @State private var pointed: Int64?
    /// The drawing's size, to find the key under the pointer.
    @State private var size = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LoopScene(duration: 6.4, still: 2.38) { [taps, held, pointed, profile, spatial, silent, reduceMotion, playable = play != nil] context, size, clock in
            let now = Date.now
            // With the pointer on the keys the keyboard waits for the player.
            var strokes = playable && (pointed ?? held) != nil ? [] : Self.typed.map { Stroke(code: $0.1, age: clock.time - $0.0, released: clock.time - $0.0 - 0.13) }
            strokes += taps.map { tap in
                // Without motion a key is down with its sound for as long as it is held, and nothing after.
                if reduceMotion { return Stroke(code: tap.code, age: tap.up == nil ? 0.08 : -1, released: -1) }
                return Stroke(code: tap.code, age: now.timeIntervalSince(tap.down), released: tap.up.map { now.timeIntervalSince($0) } ?? -1)
            }
            Board(size: size).draw(&context, clock, strokes: strokes, pointed: held ?? pointed, profile: profile, spatial: spatial, silent: silent)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { press(Board(size: size).key(at: $0.location)) }
            .onEnded { _ in press(nil) }, isEnabled: play != nil)
        .onContinuousHover { phase in
            guard play != nil else { return }
            if case .active(let point) = phase { setPointed(Board(size: size).key(at: point)) } else { setPointed(nil) }
        }
        .onDisappear { press(nil) }
    }

    private func setPointed(_ code: Int64?) { if pointed != code { pointed = code } }

    private func press(_ code: Int64?) {
        guard code != held else { return }
        if let held {
            if let last = taps.lastIndex(where: { $0.code == held && $0.up == nil }) { taps[last].up = .now }
            play?(held, false)
        }
        held = code
        guard let code else { return }
        taps = taps.suffix(8) + [Tap(code: code, down: .now)]
        play?(code, true)
    }

    // MARK: What it types

    /// "switchtone" and Return, at an easy pace: seconds into the loop, and the key.
    private static let typed: [(Double, Int64)] = [
        (0.50, 1), (0.72, 13), (0.94, 34), (1.20, 17), (1.42, 8), (1.60, 4), (1.98, 17), (2.32, 31), (2.56, 45), (2.78, 14), (3.45, 36),
    ]

    /// One press: how long ago it went down, and how long ago it was let go (negative: not yet).
    struct Stroke {
        let code: Int64
        let age: Double
        let released: Double

        /// How far down the key is, from 0 to 1.
        var depth: CGFloat {
            guard age >= 0 else { return 0 }
            let down = min(1, age / 0.045), up = released > 0 ? min(1, released / 0.14) : 0
            return CGFloat(down * (1 - up * up * (3 - 2 * up)))
        }
    }

    // MARK: Drawing

    /// The keyboard's place in the picture.
    struct Board {
        let size: CGSize
        private let unit: CGFloat
        private let keys: CGPoint
        private static let pad: CGFloat = 7
        /// The room above the keyboard that the sound rises into.
        private static let air: CGFloat = 48

        init(size: CGSize) {
            self.size = size
            unit = max(1, min((size.height - Self.air - 2 * Self.pad - 14) / 6, (size.width - 48) / KeyLayout.width))
            keys = CGPoint(x: (size.width - unit * KeyLayout.width) / 2, y: size.height - 14 - Self.pad - unit * 6)
        }

        private var plate: CGRect {
            CGRect(x: keys.x, y: keys.y, width: unit * KeyLayout.width, height: unit * 6).insetBy(dx: -Self.pad, dy: -Self.pad)
        }

        private func rect(_ cap: KeyLayout.Cap) -> CGRect {
            CGRect(x: keys.x + CGFloat(cap.x) * unit, y: keys.y + CGFloat(cap.row + 0.5 - cap.height / 2) * unit,
                   width: CGFloat(cap.width) * unit, height: CGFloat(cap.height) * unit)
        }

        func key(at point: CGPoint) -> Int64? {
            KeyLayout.caps.first { $0.code != KeyLayout.touchID && rect($0).contains(point) }?.code
        }

        func draw(_ context: inout GraphicsContext, _ clock: SceneClock, strokes: [Stroke], pointed: Int64?, profile: Profile, spatial: Bool, silent: Bool) {
            // SwiftUI keeps only the part of a canvas that is drawn on, and moves that part when the bars grow
            // past it, which shows as a jump for one frame. A veil nobody can see keeps it whole.
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(clock.ground.opacity(0.01)))
            context.fill(plate, radius: 11, clock.tone(0.07))
            context.line(plate, radius: 11, clock.tone(0.18))
            for cap in KeyLayout.caps {
                let depth = strokes.reduce(0) { $1.code == cap.code ? max($0, $1.depth) : $0 }
                let whole = rect(cap)
                let shape = whole.insetBy(dx: 1.1 + 0.5 * depth, dy: 1.1 + 0.5 * depth).offsetBy(dx: 0, dy: depth)
                let radius = min(3.2, shape.height / 3)
                context.fill(shape, radius: radius, clock.tone(cap.code == pointed ? 0.4 : 0.24))
                if depth > 0 { context.fill(shape, radius: radius, Look.accent.opacity(Double(depth))) }
            }
            drawSound(&context, clock, silent ? [] : strokes, profile, spatial)
        }

        /// A row of bars over the keyboard. A key lifts the ones above it, and the lift runs outward from there.
        private func drawSound(_ context: inout GraphicsContext, _ clock: SceneClock, _ strokes: [Stroke], _ profile: Profile, _ spatial: Bool) {
            let left = plate.minX + 8, right = plate.maxX - 8, floor = plate.minY - 8
            let count = 45, step = (right - left) / CGFloat(count - 1), wide: CGFloat = 2.6
            let sources = strokes.filter { $0.age >= 0 && $0.age < 1.4 }.map { stroke -> (x: CGFloat, big: CGFloat, age: Double) in
                let spot = KeyLayout.spot(forKeyCode: stroke.code), at = keys.x + CGFloat(spot.column) * unit
                return (spatial ? at : plate.midX + (at - plate.midX) * 0.15, KeyClass(keyCode: stroke.code).isStabilized ? 1.35 : 1, stroke.age)
            }
            for bar in 0..<count {
                let x = left + CGFloat(bar) * step
                var lift: CGFloat = 0
                for source in sources {
                    let distance = abs(x - source.x) / (source.big * (spatial ? 1 : 2.4))
                    let age = source.age - Double(distance) / 460
                    lift += Self.reach(profile, distance) * Self.level(profile, age) * (source.big > 1 ? 1.08 : 1)
                }
                // No two bars are the same height, as on a real meter. The pattern never changes.
                let own = 0.74 + 0.26 * CGFloat(abs(sin(Double(bar) * 12.9898)))
                let height = wide + (Self.air - 12) * min(1, lift) * own
                context.fill(CGRect(x: x - wide / 2, y: floor - height, width: wide, height: height), radius: wide / 2,
                             clock.tone(0.24 + 0.66 * Double(min(1, lift * 1.6))))
            }
        }

        /// How far to the sides a switch sounds: Linear is broad and low, Tactile a round knock, Clicky a spike.
        private static func reach(_ profile: Profile, _ distance: CGFloat) -> CGFloat {
            switch profile {
            case .linear: 0.66 * exp(-pow(distance / 30, 2))
            case .tactile: 0.86 * exp(-pow(distance / 21, 2))
            case .clicky: 0.34 * exp(-pow(distance / 24, 2)) + 0.66 * exp(-distance / 6)
            }
        }

        /// Up at once, then ringing out.
        private static func level(_ profile: Profile, _ age: Double) -> CGFloat {
            guard age > 0 else { return 0 }
            let fall = switch profile { case .linear: 0.2; case .tactile: 0.17; case .clicky: 0.12 }
            return CGFloat(min(1, age / 0.04) * (age < 0.05 ? 1 : exp(-(age - 0.05) / fall)))
        }
    }
}
