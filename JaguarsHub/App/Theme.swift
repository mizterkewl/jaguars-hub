import SwiftUI
import CoreText

/// The jaguarshq.com look: near-black night court, pink/blue glow, Bungee headlines,
/// Rubik text, Orbitron kickers and Saira Condensed numbers. The app is dark only, whatever
/// the device is set to: see `UIUserInterfaceStyle` in the project for iPhone and iPad, and `AppDelegate` for the Mac.
enum Theme {
    static let bg = Color(hex: 0x07080C)
    static let side = Color(hex: 0x0B0D14)
    static let ink = Color(hex: 0xF4F6FF)
    static let mute = Color(hex: 0xAAB1C8)
    static let line = wash(0.11)
    static let card = wash(0.035)
    static let field = Color(hex: 0x05060A)
    /// The solid panel behind banners and Home sections.
    static let panel = Color(hex: 0x11131C)
    /// Where a picture's colored backdrop fades to.
    static let tile = Color(hex: 0x0B0D14)

    /// A faint white veil over whatever is behind it. For fills and hairlines.
    static func wash(_ opacity: Double) -> Color { Color(hex: 0xFFFFFF, opacity: opacity) }
    /// Behind a small label that sits on a picture and has colored text.
    static func labelBacking(_ opacity: Double) -> Color { Color(hex: 0x000000, opacity: opacity) }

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
    static let jagPink = Color(hex: 0xFF2E93)
    static let jagBlue = Color(hex: 0x1FB6FF)
    static let jagCyan = Color(hex: 0x4FF3FF)
    static let jagGold = Color(hex: 0xFFB320)
    static let jagGreen = Color(hex: 0x3DFF6E)
    static let jagPurple = Color(hex: 0xB06BFF)
    static let jagMute = Theme.mute
    static let jagInk = Theme.ink
    /// Headlines: pure white on the night court.
    static let jagTitle = Color(hex: 0xFFFFFF)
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
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [Color.jagPink.opacity(0.16), .clear], center: UnitPoint(x: 0.12, y: 0.08), startRadius: 0, endRadius: 620)
            RadialGradient(colors: [Color.jagBlue.opacity(0.16), .clear], center: UnitPoint(x: 0.92, y: 0.9), startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Neon sign glow, like the site's headings.
    func neon(_ c: Color = .jagPink, radius: CGFloat = 10) -> some View {
        shadow(color: c.opacity(0.85), radius: radius / 3).shadow(color: c.opacity(0.55), radius: radius)
    }

    /// A shadow or colored glow.
    func glow(color: Color, radius: CGFloat, y: CGFloat = 0) -> some View { shadow(color: color, radius: radius, y: y) }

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

    /// Text field look from the site: dark well, soft border, pink focus.
    func jagField() -> some View {
        self.textFieldStyle(.plain)
            .font(.jagBody(14))
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.wash(0.18)))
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
        configuration.label
            .font(.jagBody(compact ? 12 : 13.5, weight: .semibold))
            .padding(.horizontal, compact ? 11 : 16).padding(.vertical, compact ? 5 : 8)
            .foregroundStyle(prominent ? Color.white : Color.jagInk)
            .background(Capsule().fill(prominent ? color : Theme.wash(configuration.isPressed ? 0.12 : 0.04)))
            .overlay(Capsule().stroke(prominent ? color : Theme.wash(0.18)))
            .glow(color: prominent ? color.opacity(0.55) : .clear, radius: 10)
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
