import SwiftUI
import CoreText

/// The jaguarshq.com look: near-black night court, pink/blue glow, Bungee headlines,
/// Rubik text, Orbitron kickers and Saira Condensed numbers. In the light appearance the court is a soft
/// blue-gray that is easy on the eyes: nothing large is white, and the accents are deeper so they read as text
/// (4.5:1 or better on the page, the sidebar and cards).
enum Theme {
    static let bg = Color(light: 0xDCE2ED, dark: 0x07080C)
    static let side = Color(light: 0xCFD7E5, dark: 0x0B0D14)
    static let ink = Color(light: 0x14172A, dark: 0xF4F6FF)
    static let mute = Color(light: 0x464E67, dark: 0xAAB1C8)
    static let line = wash(0.11)
    static let card = Color(light: 0xE9EDF5, dark: 0xFFFFFF, darkOpacity: 0.035)
    static let field = Color(light: 0xF1F4F9, dark: 0x05060A)
    /// The solid panel behind banners and Home sections.
    static let panel = Color(light: 0xE9EDF5, dark: 0x11131C)
    /// Where a picture's colored backdrop fades to.
    static let tile = Color(light: 0xCBD3E2, dark: 0x0B0D14)

    /// Behind pop-up windows that otherwise take the system's white. Clear in the dark, where the system's own is used.
    static let sheet = Color(light: 0xDCE2ED, dark: 0x000000, darkOpacity: 0)

    /// A faint veil over whatever is behind it: white in the dark, ink in the light. For fills and hairlines.
    static func wash(_ opacity: Double) -> Color {
        Color(light: 0x14172A, dark: 0xFFFFFF, lightOpacity: opacity, darkOpacity: opacity)
    }
    /// Behind a small label that sits on a picture and has colored text.
    static func labelBacking(_ opacity: Double) -> Color {
        Color(light: 0xF1F4F9, dark: 0x000000, lightOpacity: 0.9, darkOpacity: opacity)
    }

    /// Registers the bundled fonts for this app only. Call once at launch.
    static func registerFonts() {
        guard let dir = Bundle.main.resourceURL else { return }
        let fm = FileManager.default
        let urls = (fm.enumerator(at: dir, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "ttf" }
        for u in urls { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
    /// One color for each appearance; it switches by itself.
    init(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) {
        #if os(macOS)
        let l = NSColor(Color(hex: light, opacity: lightOpacity)), d = NSColor(Color(hex: dark, opacity: darkOpacity))
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l })
        #else
        let l = UIColor(Color(hex: light, opacity: lightOpacity)), d = UIColor(Color(hex: dark, opacity: darkOpacity))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
        #endif
    }
    static let jagPink = Color(light: 0xA80D59, dark: 0xFF2E93)
    static let jagBlue = Color(light: 0x08568B, dark: 0x1FB6FF)
    static let jagCyan = Color(light: 0x085968, dark: 0x4FF3FF)
    static let jagGold = Color(light: 0x6F4600, dark: 0xFFB320)
    static let jagGreen = Color(light: 0x0F5E2F, dark: 0x3DFF6E)
    static let jagPurple = Color(light: 0x6527B0, dark: 0xB06BFF)
    /// The logo's own pink, for button fills in both appearances.
    static let jagBrandPink = Color(hex: 0xFF2E93)
    static let jagMute = Theme.mute
    static let jagInk = Theme.ink
    /// Headlines: pure white on the night court, ink on the light one.
    static let jagTitle = Color(light: 0x14172A, dark: 0xFFFFFF)
}

extension Font {
    /// Bungee: headlines and big numbers.
    static func jagDisplay(_ size: CGFloat) -> Font { .custom("Bungee", size: size) }
    /// Rubik: everything you read.
    static func jagBody(_ size: CGFloat = 14, weight: Font.Weight = .regular) -> Font { .custom("Rubik", size: size).weight(weight) }
    /// Orbitron: small uppercase labels.
    static func jagKicker(_ size: CGFloat = 11) -> Font { .custom("Orbitron", size: size).weight(.bold) }
    /// Saira Condensed: scoreboard and stat numbers.
    static func jagNumber(_ size: CGFloat) -> Font { .custom("Saira Condensed", size: size).weight(.bold) }
}

// MARK: Building blocks

/// The site's background: night court with pink glow top-left, blue glow bottom-right.
struct JagBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let glow = scheme == .dark ? 0.16 : 0.09
        ZStack {
            Theme.bg
            RadialGradient(colors: [Color.jagPink.opacity(glow), .clear], center: UnitPoint(x: 0.12, y: 0.08), startRadius: 0, endRadius: 620)
            RadialGradient(colors: [Color.jagBlue.opacity(glow), .clear], center: UnitPoint(x: 0.92, y: 0.9), startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Neon sign glow, like the site's headings. In the light it is only a soft tint behind the shape.
    func neon(_ c: Color = .jagPink, radius: CGFloat = 10) -> some View { modifier(NeonGlow(color: c, radius: radius)) }

    /// A shadow or colored glow that softens in the light appearance.
    func glow(color: Color, radius: CGFloat, y: CGFloat = 0) -> some View { modifier(SoftGlow(color: color, radius: radius, y: y)) }

    /// Glass card: translucent fill, hairline border, big rounded corners.
    func jagCard(padding: CGFloat = 18, radius: CGFloat = 22, accent: Color? = nil) -> some View {
        self.padding(padding)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.line))
            .overlay(alignment: .top) {
                if let accent {
                    UnevenTopBar(radius: radius).fill(accent).frame(height: 3).glow(color: accent, radius: 6)
                }
            }
    }

    /// Page chrome: Bungee title in the toolbar, the night-court background, list backgrounds cleared.
    func jagPage(_ title: String, _ subtitle: String = "") -> some View {
        self.fullWidthBesideStatusStrip()
            .navigationTitle(title)
            .scrollContentBackground(.hidden)
            .partyDecor(pennants: title != "Home")
            .background(JagBackground())
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: Platform.isMac ? .navigation : .principal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(title.uppercased()).font(.jagDisplay(16)).foregroundStyle(Color.jagInk).neon(.jagPink, radius: 8)
                        if !subtitle.isEmpty && Platform.isMac { Text(subtitle).font(.jagBody(12)).foregroundStyle(Color.jagMute) }
                    }
                    .padding(.horizontal, Platform.isMac ? 10 : 0)   // the Mac draws a rounded background right around it
                    .fixedSize()
                }
            }
    }

    /// Keeps a page's cards from showing through behind its title as they scroll under it (from iOS and macOS 26).
    @ViewBuilder func clearTitleWhenScrolled() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) { scrollEdgeEffectStyle(.hard, for: .top) } else { self }
    }

    /// Hides rows while they slide in and out sideways, without cutting off their glow.
    func clippedWithRoom(_ room: CGFloat = 10) -> some View { padding(room).clipped().padding(-room) }

    /// Rows of a grouped form: the card color in the light instead of the system's white. The dark keeps the system's.
    @ViewBuilder func jagFormRows() -> some View {
        #if os(iOS)
        listRowBackground(Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark ? .secondarySystemGroupedBackground.resolvedColor(with: t) : UIColor(Color(hex: 0xE9EDF5))
        }))
        #else
        self
        #endif
    }

    /// Text field look from the site: dark well, soft border, pink focus.
    func jagField() -> some View {
        self.textFieldStyle(.plain)
            .font(.jagBody(14))
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.wash(0.18)))
    }
}

private struct NeonGlow: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let color: Color, radius: CGFloat
    func body(content: Content) -> some View {
        let dark = scheme == .dark
        content.shadow(color: color.opacity(dark ? 0.85 : 0), radius: radius / 3)
            .shadow(color: color.opacity(dark ? 0.55 : 0.22), radius: dark ? radius : radius * 0.7)
    }
}

private struct SoftGlow: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let color: Color, radius: CGFloat, y: CGFloat
    func body(content: Content) -> some View {
        content.shadow(color: scheme == .dark ? color : color.opacity(0.4), radius: radius, y: y)
    }
}

/// Thin colored strip along the top edge of a card, clipped to the card's corners.
struct UnevenTopBar: Shape {
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        // Starts where the card's corners end, so the tips don't stick out past the curve.
        guard r.width > radius * 2 else { return Path() }
        return Path(roundedRect: r.insetBy(dx: radius, dy: 0), cornerRadius: r.height / 2)
    }
}

/// Orbitron kicker: "TEAM · ROSTER".
struct Kicker: View {
    let text: String
    var color: Color = .jagCyan
    var body: some View {
        Text(text.uppercased()).font(.jagKicker(10.5)).tracking(2.2).foregroundStyle(color)
    }
}

/// Pill buttons from the site: outlined by default, glowing pink when prominent.
struct JagButtonStyle: ButtonStyle {
    var prominent = false
    var color: Color = .jagPink
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        let fill = color == .jagPink ? Color.jagBrandPink : color
        configuration.label
            .font(.jagBody(compact ? 12 : 13.5, weight: .semibold))
            .padding(.horizontal, compact ? 11 : 16).padding(.vertical, compact ? 5 : 8)
            .foregroundStyle(prominent ? Color.white : Color.jagInk)
            .background(Capsule().fill(prominent ? fill : Theme.wash(configuration.isPressed ? 0.12 : 0.04)))
            .overlay(Capsule().stroke(prominent ? fill : Theme.wash(0.18)))
            .glow(color: prominent ? fill.opacity(0.55) : .clear, radius: 10)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == JagButtonStyle {
    static var jag: JagButtonStyle { JagButtonStyle() }
    static var jagProminent: JagButtonStyle { JagButtonStyle(prominent: true) }
    static func jag(_ color: Color, prominent: Bool = true, compact: Bool = false) -> JagButtonStyle {
        JagButtonStyle(prominent: prominent, color: color, compact: compact)
    }
}

/// Big glowing number with a label, like the site's leaderboard values.
struct GlowStat: View {
    let value: String
    let label: String
    var color: Color = .jagPink
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.jagDisplay(34)).foregroundStyle(color).neon(color, radius: 14)
                .lineLimit(1).minimumScaleFactor(0.5)
            Kicker(text: label, color: .jagMute)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
