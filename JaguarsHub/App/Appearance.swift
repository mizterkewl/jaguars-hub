import SwiftUI

/// Light, Dark or Auto (follow the device). Chosen at the bottom of the side menu, in Settings, and in the View menu on the Mac.
enum Appearance: String, CaseIterable, Identifiable {
    case automatic, light, dark

    static let settingKey = "appearance"
    static let standard = Appearance.automatic

    var id: String { rawValue }
    var title: String { self == .automatic ? "Auto" : rawValue.capitalized }
    var icon: String {
        switch self {
        case .automatic: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }

    #if os(macOS)
    /// Styles every window of the app, open sheets included. Automatic hands the choice back to the system.
    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .automatic: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
    #else
    var style: UIUserInterfaceStyle {
        switch self {
        case .automatic: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
    #endif
}

/// The Appearance choice, for Settings and the Mac's View menu.
struct AppearancePicker: View {
    @AppStorage(Appearance.settingKey) private var appearance = Appearance.standard
    var body: some View {
        Picker("Appearance", selection: $appearance) {
            ForEach(Appearance.allCases) { Text($0.title).tag($0) }
        }
    }
}

/// The same choice as a switch that's always in view, at the bottom of the side menu.
struct AppearanceSwitch: View {
    @AppStorage(Appearance.settingKey) private var appearance = Appearance.standard
    var body: some View {
        let current = appearance   // read here, not inside ForEach, or the highlight doesn't move with the choice
        HStack(spacing: 4) {
            ForEach([Appearance.light, .dark, .automatic]) { a in
                let on = current == a
                Button { appearance = a } label: {
                    HStack(spacing: 5) {
                        Image(systemName: a.icon).font(.system(size: 11, weight: .bold))
                        Text(a.title).font(.jagBody(12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? Color.white : Color.jagInk)
                    .frame(maxWidth: .infinity, minHeight: Platform.isMac ? 28 : 36)
                    .background(on ? Color.jagPink.opacity(0.85) : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(a == .automatic ? "Match this device" : "Always \(a.title.lowercased())")
                .accessibilityLabel(a == .automatic ? "Auto appearance, matches this device" : "\(a.title) appearance")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.wash(0.06), in: Capsule())
        .overlay(Capsule().stroke(Theme.line))
    }
}

extension View {
    /// Keeps the app in the chosen appearance. Used once, on the root view. It styles the window instead of using
    /// `preferredColorScheme`, which doesn't reliably reach open sheets or return to Automatic.
    func followsAppearanceSetting() -> some View { modifier(FollowAppearanceSetting()) }
}

private struct FollowAppearanceSetting: ViewModifier {
    @AppStorage(Appearance.settingKey) private var appearance = Appearance.standard
    func body(content: Content) -> some View {
        #if os(macOS)
        content.onAppear { appearance.apply() }.onChange(of: appearance) { $0.apply() }
        #else
        content.background(WindowStyler(style: appearance.style).accessibilityHidden(true))
        #endif
    }
}

#if os(iOS)
/// An empty view that styles the window it sits in, from before the first frame is drawn.
private struct WindowStyler: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { window?.overrideUserInterfaceStyle = style } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.style = style
        return v
    }
    func updateUIView(_ v: Probe, context: Context) { if v.style != style { v.style = style } }
}
#endif
