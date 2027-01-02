import SwiftUI

/// The program's website, promoted in the side menu and at the bottom of Home. Both are pink-to-purple tiles that match
/// the website's own "Get the app" tile, and look the same in the light and dark appearances, so their colors are fixed.
/// They open the browser, not a page inside the app: the site has a Donate page, and Apple wants donations kept out of apps.
private enum Website {
    static let url = URL(string: Store.site)!
    static let name = "jaguarshq.com"
    static let pink = Color(hex: 0xFF2E93), blue = Color(hex: 0x1FB6FF), gold = Color(hex: 0xFFB320), cyan = Color(hex: 0x4FF3FF)
    static let night = Color(hex: 0x0B0D14)
    static let pillText = Color(hex: 0x4C1795)
    static let tile = LinearGradient(colors: [Color(hex: 0xC9146C), Color(hex: 0x8A1C9C), Color(hex: 0x4C1795)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// The wide banner that closes the Home page.
struct WebsiteBanner: View {
    @Environment(\.isCompact) private var compact

    var body: some View {
        WebsiteLink(radius: 26) {
            if compact {
                VStack(alignment: .leading, spacing: 20) {
                    words.padding([.horizontal, .top], 20)
                    // The picture runs off the bottom edge.
                    Color.clear.frame(height: 150)
                        .overlay(alignment: .top) { WebsiteWindow(width: 290).rotationEffect(.degrees(-3)) }
                }
            } else {
                HStack(spacing: 20) {
                    words
                    Spacer(minLength: 0)
                    Color.clear.frame(width: 300)
                        .overlay(alignment: .top) { WebsiteWindow(width: 296).rotationEffect(.degrees(-4)).offset(y: 4) }
                }
                .padding(.leading, 28).padding(.trailing, 24).padding(.vertical, 28)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: "Our website", color: .white)
            Text("SEE MORE AT\nJAGUARSHQ.COM").font(.jagDisplay(compact ? 24 : 28)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.5)   // shrinks sooner than split the address
            Text("Our programs, player stories, college trips and team videos.")
                .font(.jagBody(14.5)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            WebsitePill(text: "Visit the website", size: 14).padding(.top, 4)
        }
        .multilineTextAlignment(.leading)
    }
}

/// The tile at the bottom of the side menu: a slim one, or a taller one where the menu leaves room for it.
struct WebsiteMenuTile: View {
    var tall = false

    var body: some View {
        WebsiteLink(radius: 16) {
            VStack(alignment: .leading, spacing: tall ? 10 : 3) {
                Text(tall ? "Visit our\nwebsite" : "Visit our website").font(.jagBody(tall ? 17 : 13.5, weight: .bold))
                    .lineLimit(tall ? 2 : 1).minimumScaleFactor(0.8)
                if tall {
                    WebsitePill(text: Website.name, size: 12)
                } else {
                    HStack(spacing: 4) {
                        Text(Website.name).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .bold))
                    }
                    .font(.jagBody(12, weight: .medium))
                }
            }
            .foregroundStyle(.white)
            .padding(.leading, 14).padding(.vertical, tall ? 14 : 11)
            .padding(.trailing, tall ? 40 : 64)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topTrailing) {
                WebsiteWindow(width: tall ? 150 : 104).rotationEffect(.degrees(-7))
                    .offset(x: tall ? 56 : 42, y: tall ? 20 : 10)
            }
        }
    }
}

// MARK: Pieces

/// One tappable tile that opens the website in the browser.
private struct WebsiteLink<Content: View>: View {
    let radius: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Link(destination: Website.url) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Website.tile)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(0.22)))
                .contentShape(shape)
        }
        .buttonStyle(RosterCardPress())
        .help("Open \(Website.name) in your browser")
        .accessibilityLabel("Visit our website, \(Website.name)")
        .accessibilityHint("Opens in your browser")
    }
}

private struct WebsitePill: View {
    let text: String
    let size: CGFloat
    var body: some View {
        HStack(spacing: 5) {
            Text(text).lineLimit(1)
            Image(systemName: "arrow.up.right").font(.system(size: size * 0.75, weight: .bold))
        }
        .font(.jagBody(size, weight: .bold)).foregroundStyle(Website.pillText)
        .padding(.horizontal, size * 0.95).padding(.vertical, size * 0.5)
        .background(.white, in: Capsule())
        .fixedSize()
    }
}

/// A drawing of the website in a browser window. Drawn, not a screenshot, so it's sharp at any size and never out of date.
private struct WebsiteWindow: View {
    let width: CGFloat

    var body: some View {
        let u = width / 300
        VStack(spacing: 0) {
            HStack(spacing: 6 * u) {
                ForEach([Color(hex: 0xFF5F57), Color(hex: 0xFEBC2E), Color(hex: 0x28C840)], id: \.self) {
                    Circle().fill($0).frame(width: 9 * u, height: 9 * u)
                }
                HStack(spacing: 4 * u) {
                    Image(systemName: "lock.fill").font(.system(size: 8 * u))
                    Text(Website.name).font(.custom("Rubik", fixedSize: 11 * u).weight(.medium))
                }
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 18 * u)
                .background(.white.opacity(0.12), in: Capsule())
                .padding(.leading, 6 * u)
            }
            .padding(.horizontal, 12 * u).frame(height: 32 * u)
            .background(Color(hex: 0x1B1E2B))
            VStack(spacing: 14 * u) {
                HStack(spacing: 14 * u) {
                    Logo().frame(width: 78 * u, height: 78 * u)
                    VStack(alignment: .leading, spacing: 5 * u) {
                        Text("JAGUARS").font(.custom("Bungee", fixedSize: 27 * u)).foregroundStyle(.white)
                            .shadow(color: Website.pink, radius: 5 * u)
                        Text("ACADEMY ELITE").font(.custom("Orbitron", fixedSize: 12 * u).weight(.bold)).foregroundStyle(Website.cyan)
                    }
                    .lineLimit(1).fixedSize()
                }
                HStack(spacing: 10 * u) {
                    card("basketball.fill", Website.pink, u)
                    card("graduationcap.fill", Website.blue, u)
                    card("play.fill", Website.gold, u)
                }
            }
            .padding(14 * u)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Website.pink.opacity(0.22), .clear, Website.blue.opacity(0.2)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .frame(width: width)
        .background(Website.night)
        .clipShape(RoundedRectangle(cornerRadius: 14 * u, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14 * u, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: max(1, 1.5 * u)))
        .shadow(color: .black.opacity(0.35), radius: 12 * u, y: 6 * u)
        .accessibilityHidden(true)
    }

    private func card(_ icon: String, _ c: Color, _ u: CGFloat) -> some View {
        Image(systemName: icon).font(.system(size: 20 * u, weight: .bold)).foregroundStyle(c)
            .frame(maxWidth: .infinity).frame(height: 46 * u)
            .background(c.opacity(0.16), in: RoundedRectangle(cornerRadius: 9 * u))
            .overlay(RoundedRectangle(cornerRadius: 9 * u).strokeBorder(c.opacity(0.6), lineWidth: max(0.5, u)))
    }
}
