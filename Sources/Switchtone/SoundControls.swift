import SwiftUI

// The pieces the panel and Settings share: the switches, the volume, and the notice that says what is in the way.

extension Look {
    /// Increase Contrast: an edge at nearly full strength.
    static let strongLine = Color(nsColor: dynamic(dark: iceNS.withAlphaComponent(0.7), light: inkNS.withAlphaComponent(0.7)))
}

extension View {
    /// With the sounds off, the controls that shape them stay in reach and step back.
    func quiet(_ off: Bool) -> some View { opacity(off ? 0.5 : 1) }
}

/// The app's mark: the keyboard with its sound rising. Quiet, the sound sinks back into the keyboard.
struct MarkView: View {
    let size: CGFloat
    let sounding: Bool

    private static func layer(_ name: String) -> MarkLayer? { BrandMark.layers.first { $0.name == name } }

    private func part(_ names: [String]) -> some View {
        Canvas { context, canvas in
            let transform = CGAffineTransform(scaleX: canvas.width / Mark.grid, y: canvas.width / Mark.grid)
            for name in names {
                guard let layer = Self.layer(name) else { continue }
                context.fill(Path(layer.path).applying(transform), with: .color(layer.tone == .accent ? Look.accent : Look.text))
            }
        }
        .frame(width: size, height: size)
    }

    var body: some View {
        ZStack {
            part(["board"])
            part(["key"]).opacity(sounding ? 1 : 0)
            part(["sound"])
                .scaleEffect(x: 1, y: sounding || Look.reduceMotion ? 1 : 0.1, anchor: UnitPoint(x: 0.5, y: 7.6 / Mark.grid))
                .opacity(sounding ? 1 : 0)
        }
        .animation(Look.settle, value: sounding)
        .accessibilityHidden(true)
    }
}

/// One key drawn as a cap, for the shortcut.
struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Look.text)
            .frame(minWidth: 20, minHeight: 20)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Look.fill))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Look.hairline, lineWidth: 1))
    }
}

// MARK: - The switches

/// The three switches as cards. Resting on one plays it.
struct SwitchPicker: View {
    let controller: AppController
    private var model: AppModel { controller.model }

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(Profile.allCases) { profile in
                    SwitchCard(profile: profile, selected: model.profile == profile, playing: model.previewing == profile) {
                        controller.choose(profile)
                    } hover: { inside in
                        if inside { controller.startPreview(profile) } else { controller.stopPreview() }
                    }
                }
            }
        }
        .quiet(!model.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Switches")
    }
}

/// One switch: a keycap with a wave that tells its character, its name, and its sound in a word. The chosen one
/// has the accent.
private struct SwitchCard: View {
    let profile: Profile
    let selected: Bool
    let playing: Bool
    let choose: @MainActor () -> Void
    let hover: @MainActor (Bool) -> Void
    @State private var hovering = false
    @FocusState private var focused: Bool
    /// True from a click until the card loses focus: a click is a choice, never keyboard navigation.
    @State private var clicked = false
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    /// Leaving is quick, arriving waits for it, so two cards never look chosen at once.
    private var handover: Animation { selected ? .easeOut(duration: 0.2).delay(0.1) : .easeOut(duration: 0.12) }

    var body: some View {
        Button(action: choose) { label }
            .buttonStyle(PressStyle())
            .focused($focused)
            .focusEffectDisabled()
            .background { if solid { Self.shape.fill(Look.surface).strokeBorder(Look.hairline, lineWidth: 1) } }
            // Clear glass over ink is darker than the ink; the tint lifts it off the ground.
            .glassEffect(solid ? .identity : .regular.tint(Look.fill).interactive(), in: Self.shape)
            .overlay {
                Self.shape.strokeBorder(Look.text.opacity(contrast == .increased ? 1 : 0.6), lineWidth: 1.5)
                    .padding(-3.5)
                    .opacity(focused && !clicked ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in clicked = true })
            .onChange(of: focused) { _, now in if !now { clicked = false } }
            .onHover { inside in
                hovering = inside
                hover(inside)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(profile.title), \(profile.character)")
            .accessibilityHint(profile.accessibilityDescription)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            // Ignoring the children drops the button's own action.
            .accessibilityAction { choose() }
    }

    private var label: some View {
        VStack(spacing: 4) {
            SwitchGlyph(profile: profile, accented: selected || playing, playing: playing).padding(.bottom, 4)
            Text(profile.title).font(Look.font(13)).foregroundStyle(Look.text)
            Text(profile.character).font(Look.font(11)).foregroundStyle(Look.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background {
            Self.shape.fill(Look.fill).opacity(hovering && !selected ? 1 : 0).animation(.easeOut(duration: 0.15), value: hovering)
        }
        .overlay {
            Self.shape.fill(Look.accent.opacity(0.16)).strokeBorder(Look.accent, lineWidth: 1.5)
                .opacity(selected ? 1 : 0)
                .animation(handover, value: selected)
                .allowsHitTesting(false)
        }
        .overlay {
            Self.shape.strokeBorder(Look.strongLine, lineWidth: 1)
                .opacity(contrast == .increased && !selected ? 1 : 0)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Look.accent)
                .padding(8)
                .opacity(selected ? 1 : 0)
                .animation(handover, value: selected)
        }
        .contentShape(Self.shape)
    }

    private struct PressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !Look.reduceMotion ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

/// A keycap with the switch's wave on it. While the switch plays, the wave draws itself.
private struct SwitchGlyph: View {
    let profile: Profile
    let accented: Bool
    let playing: Bool
    private static let size: CGFloat = 30

    private struct Line: Shape {
        let path: Path
        /// The glyph's 16-unit grid has two units of air on every side, which the card gives already.
        func path(in rect: CGRect) -> Path {
            path.applying(CGAffineTransform(scaleX: rect.width / 12, y: rect.width / 12).translatedBy(x: -2, y: -2))
        }
    }

    private var wave: Path {
        switch profile {
        case .linear: Path(BrandMark.smoothWave)
        case .tactile: Path(BrandMark.bumpWave)
        case .clicky: Path(BrandMark.clickWave)
        }
    }

    var body: some View {
        let stroke = StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
        ZStack {
            Line(path: Path(BrandMark.keycap)).stroke(Look.text.opacity(0.85), style: stroke)
            Line(path: wave).stroke(Look.text, style: stroke).opacity(accented ? 0 : 1)
            if playing, !Look.reduceMotion {
                Line(path: wave).stroke(Look.accent, style: stroke)
                    .phaseAnimator([0.0, 1.0]) { line, drawn in line.mask(alignment: .leading) { Rectangle().scaleEffect(x: drawn, anchor: .leading) } }
                        animation: { $0 == 0 ? nil : .easeInOut(duration: 0.42) }
            } else {
                Line(path: wave).stroke(Look.accent, style: stroke).opacity(accented ? 1 : 0)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .animation(.easeOut(duration: 0.2), value: accented)
        .accessibilityHidden(true)
    }
}

// MARK: - The volume

struct VolumeRow: View {
    let controller: AppController
    /// The slider's own value, so the thumb never waits for the settings to follow.
    @State private var value: Double
    @State private var dragging = false

    init(controller: AppController) {
        self.controller = controller
        _value = State(initialValue: Double(controller.model.volume))
    }

    private var percent: Int { Int((value * 100).rounded()) }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: percent == 0 ? "speaker.slash" : "speaker.wave.3", variableValue: value)
                .font(.system(size: 14))
                .foregroundStyle(Look.secondary)
                .frame(width: 22)
                .contentTransition(Look.reduceMotion ? .opacity : .symbolEffect(.replace))
                .accessibilityHidden(true)
            Slider(value: $value, in: 0...1) { editing in
                dragging = editing
                if !editing { controller.setVolume(Float(value), final: true) }
            }
            .controlSize(.small)
            // In a form an empty label would take half the row.
            .labelsHidden()
            .accessibilityLabel("Volume")
            .accessibilityValue("\(percent) percent")
            Text("\(percent)%")
                .font(Look.font(13).monospacedDigit())
                .foregroundStyle(Look.secondary)
                .frame(width: 40, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .onChange(of: value) { _, now in controller.setVolume(Float(now), final: false) }
        .onChange(of: controller.model.volume) { _, now in if !dragging, Float(value) != now { value = Double(now) } }
    }
}

// MARK: - What is in the way

/// The one thing that keeps the keyboard quiet, in words, with the way out when there is one.
struct NoticeCard: View {
    let controller: AppController

    private struct Notice {
        let symbol: String
        let title: String
        let message: String
        var needsAccess = false
    }

    private var notice: Notice? {
        switch controller.model.blocker {
        case .notAllowed:
            Notice(symbol: "keyboard", title: "Allow Input Monitoring",
                   message: "Switchtone hears when a key goes down, never what you type.", needsAccess: true)
        case .deaf:
            Notice(symbol: "keyboard", title: "Allow Switchtone once more",
                   message: "macOS keeps the permission for an older copy of the app, so no key arrives here.", needsAccess: true)
        case .noOutput:
            Notice(symbol: "speaker.slash", title: "Nothing to play on", message: "macOS has no sound output right now. Switchtone tries again on the next key, and when one is back.")
        case .noSounds(let problem):
            Notice(symbol: "speaker.slash", title: "Sounds missing", message: problem)
        case .focus:
            Notice(symbol: "moon", title: "A Focus is on", message: "Its Switchtone filter keeps the keys quiet until it ends.")
        case .microphone:
            Notice(symbol: "microphone", title: "An app is using the microphone", message: "The sounds come back when the microphone is free.")
        case .macMuted:
            Notice(symbol: "speaker.slash", title: "Your Mac is muted", message: "Turn its volume up to hear your keys.")
        case .keysHidden:
            Notice(symbol: "lock", title: "Your keys are hidden",
                   message: "Secure keyboard entry is on, so macOS hides your keys from every app. Password fields use it, and Terminal can.")
        case nil: nil
        }
    }

    var body: some View {
        if let notice {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: notice.symbol)
                    .font(.system(size: 15))
                    .frame(width: 22, height: 18)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title).font(Look.font(13, .medium))
                    Text(notice.message)
                        .font(Look.font(12))
                        .foregroundStyle(Look.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if notice.needsAccess {
                        PillButton(title: "Allow…", prominent: true) { controller.requestAccess() }
                            .accessibilityLabel("Allow Input Monitoring")
                            .padding(.top, 8)
                    }
                }
                .accessibilityElement(children: .contain)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Look.text)
            .padding(12)
            .lookCard(radius: 12)
            .transition(.opacity)
        }
    }
}
