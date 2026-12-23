import SwiftUI

struct SoundsPane: View {
    /// How far a grouped form sets its headers in from the edges of its groups.
    private static let headerInset: CGFloat = 10
    let controller: AppController
    private var model: AppModel { controller.model }

    var body: some View {
        SettingsForm {
            if model.blocker != nil {
                // Headers sit on the ground, without a group around them: these cards are their own.
                Section {} header: { NoticeCard(controller: controller).padding(.horizontal, -Self.headerInset) }
            }
            Section {
                KeyboardScene(profile: model.profile, spatial: model.spatial, silent: !model.mayPlay) { [controller] in controller.strike($0, down: $1) }
                    .frame(height: 184)
                    .frame(maxWidth: .infinity)
                    .opacity(model.enabled ? 1 : 0.4)
                    .listRowInsets(EdgeInsets())
                    .accessibilityElement()
                    .accessibilityLabel("A keyboard to try")
                    .accessibilityAction { [controller] in controller.startPreview(controller.model.profile) }
                Toggle(isOn: .snapshot(model.enabled) { [controller] in controller.setEnabled($0) }) {
                    RowLabel("Keyboard sounds", model.enabled ? "Click a key above to hear it from its place." : "Off in every app.")
                }
            }
            Section {} header: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Switches").groupTitle()
                    SwitchPicker(controller: controller).padding(.horizontal, -Self.headerInset)
                }
                .padding(.bottom, 14)
            }
            Section {
                VolumeRow(controller: controller)
                Toggle(isOn: .snapshot(model.spatial) { [controller] in controller.setSpatial($0) }) {
                    RowLabel("3D sound", model.spatialLine)
                }
                if model.spatial, model.onHeadphones {
                    Toggle(isOn: .snapshot(model.headTracking) { [controller] in controller.setHeadTracking($0) }) {
                        RowLabel("Follow head movement", "The keyboard stays put when you turn. For AirPods and Beats that track your head.")
                    }
                }
                Toggle(isOn: .snapshot(model.trackpadTick && model.tickAvailable) { [controller] in controller.setTrackpadTick($0) }) {
                    RowLabel("Trackpad tick", model.tickAvailable ? "A light tap on the trackpad with each key." : "Needs a Force Touch trackpad.")
                }
                .disabled(!model.tickAvailable)
            } header: {
                Text("Volume and output").groupTitle()
            }
            .quiet(!model.enabled)
        }
        .animation(Look.settle, value: model.blocker)
        .animation(Look.settle, value: model.onHeadphones)
        .animation(Look.settle, value: model.enabled)
    }
}

struct GeneralPane: View {
    let controller: AppController
    private var model: AppModel { controller.model }

    var body: some View {
        SettingsForm {
            Section {
                Toggle(isOn: .snapshot(model.muteSecure) { [controller] in controller.setMuteSecure($0) }) {
                    RowLabel("Mute when typing passwords", "Quiet in password fields and wherever secure keyboard entry is on.")
                }
                Toggle(isOn: .snapshot(model.muteWithMicrophone) { [controller] in controller.setMuteWithMicrophone($0) }) {
                    RowLabel("Mute while the microphone is on", "For calls and recordings, whichever app they are in. Switchtone only sees that a microphone is in use.")
                }
            } header: {
                Text("Stay quiet").groupTitle()
            }
            Section {
                LabeledContent {
                    HStack(spacing: 4) { ForEach(Shortcut.symbols, id: \.self) { KeyCap(text: $0) } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Shortcut.spoken)
                } label: {
                    RowLabel("Turn the sounds on or off", "In any app. Option-clicking the menu bar icon does the same.")
                }
            }
            Section {
                LoginItemRow()
                Toggle(isOn: .snapshot(model.showMenuBarIcon) { [controller] in controller.setShowMenuBarIcon($0) }) {
                    RowLabel("Show menu bar icon", model.showMenuBarIcon ? nil : "Open Switchtone again from Spotlight or Finder to come back here.")
                }
            }
        }
    }
}
