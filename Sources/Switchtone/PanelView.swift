import SwiftUI

/// What the panel's buttons do outside it.
struct PanelActions {
    let settings: @MainActor () -> Void
    let quit: @MainActor () -> Void
}

/// The panel under the menu bar icon: the switch, the volume and where the sound goes. What is set once and
/// left alone lives in Settings.
struct PanelView: View {
    static let width: CGFloat = 320
    /// Clear room around the panel for its shadow.
    static let margin: CGFloat = 28
    private static let gap: CGFloat = 6
    private static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    let controller: AppController
    let state: PanelState
    let actions: PanelActions
    @Environment(\.colorSchemeContrast) private var contrast

    private var model: AppModel { controller.model }

    var body: some View {
        panel
            .background(Self.shape.fill(Look.ground).shadow(color: .black.opacity(0.32), radius: 14, y: 6))
            .overlay(Self.shape.strokeBorder(contrast == .increased ? Look.strongLine : Look.hairline, lineWidth: 1).allowsHitTesting(false))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { state.card = $0 }
            .scaleEffect(state.appeared || Look.reduceMotion ? 1 : 0.96, anchor: .top)
            .opacity(state.appeared ? 1 : 0)
            .padding(.horizontal, Self.margin)
            .padding(.top, Self.gap)
            .frame(maxHeight: .infinity, alignment: .top)
            .tint(Look.accent)
            .ignoresSafeArea()
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            NoticeCard(controller: controller)
            SwitchPicker(controller: controller)
            VolumeRow(controller: controller)
                .padding(.horizontal, 12)
                .frame(height: 38)
                .lookCard(radius: 12)
                .quiet(!model.enabled)
            output
                .lookCard(radius: 12)
                .quiet(!model.enabled)
            footer
        }
        .padding(14)
        .frame(width: Self.width)
        .font(Look.font(13))
        .foregroundStyle(Look.text)
        .animation(Look.settle, value: model.blocker)
        .animation(Look.settle, value: model.enabled)
        .animation(Look.settle, value: model.spatial)
        .animation(Look.settle, value: model.engine.route)
    }

    private var header: some View {
        HStack(spacing: 11) {
            MarkView(size: 30, sounding: model.sounding)
            VStack(alignment: .leading, spacing: 0) {
                Text("Switchtone").font(Look.font(17, .light))
                Text(model.stateLine)
                    .font(Look.font(12))
                    .foregroundStyle(Look.secondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(Look.settle, value: model.stateLine)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Toggle("Keyboard sounds", isOn: .snapshot(model.enabled) { [controller] in controller.setEnabled($0) })
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityHint("Shortcut \(Shortcut.spoken)")
                .help("Turn the sounds on or off (\(Shortcut.display))")
        }
    }

    private var output: some View {
        VStack(spacing: 0) {
            PanelSwitch(symbol: model.routeSymbol, title: "3D sound", detail: model.routeLine,
                        isOn: .snapshot(model.spatial) { [controller] in controller.setSpatial($0) })
            if model.spatial, model.onHeadphones {
                Rectangle().fill(Look.divider).frame(height: 1).padding(.leading, 44)
                PanelSwitch(symbol: "person.and.background.dotted", title: "Follow head movement", detail: "The keyboard stays put when you turn.",
                            isOn: .snapshot(model.headTracking) { [controller] in controller.setHeadTracking($0) })
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            HStack(spacing: 3) {
                ForEach(Shortcut.symbols, id: \.self) { KeyCap(text: $0) }
                Text("On or off").font(Look.font(11)).foregroundStyle(Look.secondary).fixedSize().padding(.leading, 5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Shortcut.spoken) turns the sounds on or off")
            Spacer(minLength: 8)
            PillButton(title: "Settings…", action: actions.settings).help("Open Settings (⌘,)")
            PillButton(title: "Quit", action: actions.quit).help("Quit Switchtone (⌘Q)").accessibilityLabel("Quit Switchtone")
        }
    }
}

/// One row of the panel: a line symbol, a title with a line under it, and a switch.
private struct PanelSwitch: View {
    let symbol: String
    let title: String
    let detail: String
    let isOn: Binding<Bool>

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .frame(width: 22)
                .contentTransition(.opacity)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail)
                    .font(Look.font(11))
                    .foregroundStyle(Look.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 6)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
                .accessibilityHint(detail)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}
