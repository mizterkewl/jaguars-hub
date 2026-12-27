import SwiftUI

/// The Hub's own Christmas look: a neon garland of basketballs and paw prints, team-colored snow that gusts
/// when you change sections, snow caps with neon icicles, a Santa hat on the logo and a night-court scene
/// at the bottom of Home. Everything is drawn in code, ignores taps and is hidden from VoiceOver.
enum Holiday {
    /// The Settings switch. On by default; it only matters during the season.
    static let settingKey = "holidayDecorations"

    /// Same dates as jaguarshq.com: November 25 through January 6.
    static func inSeason(_ date: Date = Date(), timeZone: TimeZone = .current) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.month, .day], from: date)
        switch (c.month ?? 0, c.day ?? 0) {
        case (11, 25...), (12, _), (1, ...6): return true
        default: return false
        }
    }

    static let colors: [Color] = [.jagPink, .jagBlue, .jagGold, .jagGreen, .jagCyan]
    /// Snow is white at night and pale blue on the light pages, where white would disappear.
    static let snow = Color(light: 0x7FA8DC, dark: 0xFFFFFF)
    static let snowShade = LinearGradient(colors: [Color(light: 0xE3EEFD, dark: 0xFFFFFF), Color(light: 0xC9DDF8, dark: 0xEAF1FF), Color(light: 0x9DBCE8, dark: 0xA9BEE2)],
                                          startPoint: .top, endPoint: .bottom)

    /// Repeatable random numbers, so drifts and windows keep their shape every time they're drawn.
    struct Dice {
        var state: UInt64
        init(_ seed: Int) { state = UInt64(bitPattern: Int64(seed)) &* 0x9E3779B97F4A7C15 }
        mutating func roll(_ range: ClosedRange<Double> = 0...1) -> Double {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            z ^= z >> 31
            return range.lowerBound + Double(z >> 11) / Double(1 << 53) * (range.upperBound - range.lowerBound)
        }
    }

    // MARK: Drawing pieces

    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }

    static func glow(_ ctx: GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color, _ strength: Double) {
        ctx.fill(circle(c, r), with: .radialGradient(Gradient(colors: [color.opacity(strength), color.opacity(0)]), center: c, startRadius: 0, endRadius: r))
    }

    /// A line that looks like a neon tube: soft wide pass, then the bright core.
    static func neonStroke(_ ctx: GraphicsContext, _ p: Path, _ color: Color, width: CGFloat = 2) {
        ctx.stroke(p, with: .color(color.opacity(0.22)), style: StrokeStyle(lineWidth: width * 4, lineCap: .round, lineJoin: .round))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private static let seams: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -1, y: 0)); p.addLine(to: CGPoint(x: 1, y: 0))
        p.move(to: CGPoint(x: 0, y: -1)); p.addLine(to: CGPoint(x: 0, y: 1))
        p.move(to: CGPoint(x: -0.7, y: -0.71)); p.addQuadCurve(to: CGPoint(x: -0.7, y: 0.71), control: CGPoint(x: -0.05, y: 0))
        p.move(to: CGPoint(x: 0.7, y: -0.71)); p.addQuadCurve(to: CGPoint(x: 0.7, y: 0.71), control: CGPoint(x: 0.05, y: 0))
        return p
    }()

    static func basketball(_ ctx: GraphicsContext, _ c: CGPoint, _ r: CGFloat, spin: Double = 0.35, light: Double = 1) {
        ctx.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFB05A), Color(hex: 0xF2741D), Color(hex: 0xA8430C)]),
                                                     center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.7))
        var s = ctx
        s.translateBy(x: c.x, y: c.y); s.rotate(by: .radians(spin)); s.scaleBy(x: r, y: r)
        s.stroke(seams, with: .color(Color(hex: 0x3A1505)), lineWidth: max(0.11, 0.8 / r))
        if light < 1 { ctx.fill(circle(c, r), with: .color(.black.opacity((1 - light) * 0.55))) }
    }

    static func paw(_ ctx: GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -0.05))
        p.addCurve(to: CGPoint(x: 0.42, y: 0.86), control1: CGPoint(x: 0.42, y: -0.05), control2: CGPoint(x: 0.95, y: 0.72))
        p.addQuadCurve(to: CGPoint(x: -0.42, y: 0.86), control: CGPoint(x: 0, y: 0.68))
        p.addCurve(to: CGPoint(x: 0, y: -0.05), control1: CGPoint(x: -0.95, y: 0.72), control2: CGPoint(x: -0.42, y: -0.05))
        for (x, y) in [(-0.74, -0.1), (-0.29, -0.62), (0.29, -0.62), (0.74, -0.1)] {
            p.addEllipse(in: CGRect(x: x - 0.2, y: y - 0.27, width: 0.4, height: 0.54))
        }
        ctx.fill(p.applying(CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: r, y: r)), with: .color(color))
    }

    /// Where a repeating animation is right now, in seconds from 0 to `period`.
    static func loop(_ t: TimeInterval, _ period: Double) -> Double { t.truncatingRemainder(dividingBy: period) }
}

/// Shows its content only in season and while the Settings switch is on. Decorations never take taps.
struct WhenHoliday<Content: View>: View {
    @AppStorage(Holiday.settingKey) private var on = true
    @ViewBuilder var content: Content
    var body: some View {
        if on && Holiday.inSeason() {
            content.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// Redraws its content on a clock, holding still for Reduce Motion. It rests while the app is in the background
/// or, on the Mac, while another app is in front. Everything shares one rate so the window redraws once per tick;
/// different rates would add up and cost far more battery.
private struct HolidayClock<Content: View>: View {
    @ViewBuilder var content: (Date) -> Content
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @Environment(\.controlActiveState) private var window
    private var resting: Bool { phase == .background || window == .inactive }
    #else
    private var resting: Bool { phase == .background }
    #endif
    var body: some View {
        // In an overlay, a tick redraws only the picture; the page around it isn't laid out again.
        Color.clear.overlay {
            if still {
                content(Date(timeIntervalSinceReferenceDate: 0.5))
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: resting)) { content($0.date) }
            }
        }
    }
}

// MARK: Snow

/// Falling snow over the whole app: heavy on Home, light flurries on the working pages so stats stay readable.
struct SnowLayer: View {
    let section: Section
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var blown = 0.0                   // how far earlier gusts have pushed the snow
    @State private var gust = Date.distantPast

    struct Flake { let x, y, r, speed, sway, phase: Double; let crystal: Bool; let color: Color }

    static let flakes: [Flake] = {
        var d = Holiday.Dice(2012)
        return (0..<120).map { i in
            let near = d.roll()                      // 0 far, 1 close: close flakes are bigger and faster
            let crystal = i % 6 == 0
            return Flake(x: d.roll(), y: d.roll(), r: crystal ? 4 + near * 3.5 : 0.8 + near * 2, speed: 14 + near * 30,
                         sway: 6 + d.roll() * 16, phase: d.roll(0...6.28), crystal: crystal,
                         color: crystal ? [Color.jagCyan, .jagPink, Holiday.snow][(i / 6) % 3] : Holiday.snow)
        }
    }()

    /// A six-armed snowflake, one unit in radius.
    static let crystal: Path = {
        var p = Path()
        for i in 0..<6 {
            let turn = CGAffineTransform(rotationAngle: Double(i) * .pi / 3)
            var arm = Path()
            arm.move(to: .zero); arm.addLine(to: CGPoint(x: 0, y: -1))
            for y in [-0.5, -0.78] {
                arm.move(to: CGPoint(x: -0.24, y: y - 0.2)); arm.addLine(to: CGPoint(x: 0, y: y)); arm.addLine(to: CGPoint(x: 0.24, y: y - 0.2))
            }
            p.addPath(arm, transform: turn)
        }
        return p
    }()

    private static let gustTime = 1.7, gustPush = 460.0

    private func wind(_ now: Date) -> (offset: Double, speed: Double) {
        let p = min(1, max(0, now.timeIntervalSince(gust) / Self.gustTime))
        return (blown + Self.gustPush * p * p * (3 - 2 * p), Self.gustPush * 6 * p * (1 - p) / Self.gustTime)
    }

    var body: some View {
        HolidayClock { now in
            Canvas { ctx, size in draw(ctx, size, now) }
        }
        .onChange(of: section) { _ in
            guard !still else { return }
            let now = Date()
            // Start the next gust from wherever the snow is, so nothing jumps.
            blown = (wind(now).offset).truncatingRemainder(dividingBy: 1_000_000)
            gust = now
        }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ now: Date) {
        let t = now.timeIntervalSinceReferenceDate, wind = wind(now)
        let full = min(Double(Self.flakes.count), max(40, size.width * size.height / 7000))
        let count = Int(section == .home ? full : full * 0.45)
        let w = size.width + 24, h = size.height + 24
        for f in Self.flakes.prefix(count) {
            let depth = f.speed / 44                 // close flakes catch more wind
            var x = (f.x * w + sin(t * 0.6 + f.phase) * f.sway + wind.offset * depth).truncatingRemainder(dividingBy: w)
            if x < 0 { x += w }
            let y = (f.y * h + t * f.speed).truncatingRemainder(dividingBy: h)
            let at = CGPoint(x: x - 12, y: y - 12)
            if f.crystal {
                var c = ctx
                c.translateBy(x: at.x, y: at.y)
                c.rotate(by: .radians(t * 0.35 + f.phase + wind.offset * 0.006))
                c.scaleBy(x: f.r, y: f.r)
                c.stroke(Self.crystal, with: .color(f.color.opacity(0.75)), style: StrokeStyle(lineWidth: 1 / f.r, lineCap: .round))
            } else if wind.speed > 60 {              // a gust stretches the flakes into streaks
                var p = Path()
                p.move(to: at); p.addLine(to: CGPoint(x: at.x - wind.speed * depth * 0.035, y: at.y - 2))
                ctx.stroke(p, with: .color(f.color.opacity(0.7)), style: StrokeStyle(lineWidth: f.r * 1.7, lineCap: .round))
            } else {
                ctx.fill(Holiday.circle(at, f.r), with: .color(f.color.opacity(0.78)))
            }
        }
    }
}

// MARK: Garland

/// Neon wire along the top of each page, hung with bulbs, basketballs and paw prints that light up in a chase.
struct Garland: View {
    static let height: CGFloat = 38

    var body: some View {
        HolidayClock { now in
            Canvas { ctx, size in draw(ctx, size, now.timeIntervalSinceReferenceDate) }
        }
        .environment(\.colorScheme, .dark)   // the bulbs keep their neon colors on the light pages
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let spans = max(2, Int((size.width / 170).rounded())), span = size.width / CGFloat(spans)
        func sag(_ x: CGFloat) -> CGFloat {
            let p = (x / span).truncatingRemainder(dividingBy: 1)
            return 3 + 13 * 4 * p * (1 - p)
        }
        var wire = Path()
        wire.move(to: CGPoint(x: 0, y: 3))
        for x in stride(from: CGFloat(4), through: size.width, by: 4) { wire.addLine(to: CGPoint(x: x, y: sag(x))) }
        let team = GraphicsContext.Shading.linearGradient(Gradient(colors: [.jagPink, .jagPurple, .jagBlue, .jagCyan]),
                                                          startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
        var soft = ctx; soft.opacity = 0.2
        soft.stroke(wire, with: team, lineWidth: 6)
        ctx.stroke(wire, with: team, lineWidth: 1.4)

        let perSpan = 5
        for i in 0..<(spans * perSpan) {
            let x = (CGFloat(i) + 0.5) * span / CGFloat(perSpan), y = sag(x)
            // A wave of light runs along the wire, like the lights around a scoreboard.
            let lit = 0.3 + 0.7 * pow(max(0, cos(Double(i) * 0.7 - t * 2.6)), 1.6)
            let color = Holiday.colors[i % Holiday.colors.count]
            switch i % 5 {
            case 1 where (i / 5) % 2 == 0, 3 where (i / 5) % 2 == 1:
                let c = CGPoint(x: x, y: y + 11)
                Holiday.glow(ctx, c, 17, Color(hex: 0xFF8A2B), 0.55 * lit)
                Holiday.basketball(ctx, c, 7.5, light: 0.55 + 0.45 * lit)
            case 1, 3:
                let c = CGPoint(x: x, y: y + 11)
                Holiday.glow(ctx, c, 17, color, 0.5 * lit)
                Holiday.paw(ctx, c, 8, color.opacity(0.4 + 0.6 * lit))
            default:
                let c = CGPoint(x: x, y: y + 9)
                Holiday.glow(ctx, c, 15, color, 0.6 * lit)
                ctx.fill(Path(roundedRect: CGRect(x: x - 2.2, y: y - 0.5, width: 4.4, height: 4), cornerRadius: 1), with: .color(Color(hex: 0x5A5F6E)))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3.6, y: c.y - 5.5, width: 7.2, height: 11.5)), with: .color(color.opacity(0.35 + 0.65 * lit)))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 2, y: c.y - 3.5, width: 1.8, height: 4)), with: .color(.white.opacity(0.7 * lit)))
            }
        }
    }
}

extension View {
    /// Hangs the garland under the page's title bar and starts the page below it. Text scrolling up fades into
    /// the dark behind the lights instead of tangling with them.
    func holidayGarland() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            WhenHoliday {
                Garland().background(LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg.opacity(0.88), location: 0.3),
                                                            .init(color: Theme.bg.opacity(0.82), location: 0.65), .init(color: Theme.bg.opacity(0), location: 1)],
                                                    startPoint: .top, endPoint: .bottom))
            }
        }
    }
}

// MARK: Snow caps

/// Snow lying along the top of a card and folding over its two corners.
private struct SnowCapShape: Shape {
    let radius: CGFloat
    let seed: Int
    func path(in b: CGRect) -> Path {
        var d = Holiday.Dice(seed), p = Path()
        let w = b.width, r = min(radius, w / 4), left = r * 0.5, right = w - r * 0.5
        p.move(to: CGPoint(x: -2.5, y: r * 0.95))
        p.addCurve(to: CGPoint(x: left, y: -5), control1: CGPoint(x: -5, y: r * 0.25), control2: CGPoint(x: r * 0.05, y: -5))
        let n = max(3, Int(w / 95))
        var x = left
        for i in 1...n {
            let next = i == n ? right : left + (right - left) * (CGFloat(i) + d.roll(-0.22...0.22)) / CGFloat(n)
            let peak = -d.roll(9...14), dip = i == n ? -5 : -d.roll(3.5...6)
            p.addCurve(to: CGPoint(x: next, y: dip), control1: CGPoint(x: x + (next - x) * 0.25, y: peak), control2: CGPoint(x: next - (next - x) * 0.25, y: peak))
            x = next
        }
        p.addCurve(to: CGPoint(x: w + 2.5, y: r * 0.95), control1: CGPoint(x: w - r * 0.05, y: -5), control2: CGPoint(x: w + 5, y: r * 0.25))
        p.addQuadCurve(to: CGPoint(x: w - 3, y: r * 0.85), control: CGPoint(x: w - 0.5, y: r * 1.12))
        p.addQuadCurve(to: CGPoint(x: w - r, y: 4), control: CGPoint(x: w - r * 0.28, y: 5))
        x = w - r
        while x > r + 1 {                            // soft uneven lower edge
            let step = min(x - r, d.roll(22...46)), low = d.roll(5...9)
            p.addQuadCurve(to: CGPoint(x: x - step, y: 3.5), control: CGPoint(x: x - step / 2, y: low))
            x -= step
        }
        p.addQuadCurve(to: CGPoint(x: 3, y: r * 0.85), control: CGPoint(x: r * 0.28, y: 5))
        p.addQuadCurve(to: CGPoint(x: -2.5, y: r * 0.95), control: CGPoint(x: 0.5, y: r * 1.12))
        p.closeSubpath()
        return p
    }
}

private struct IcicleShape: Shape {
    let radius: CGFloat
    let seed: Int
    let longest: CGFloat
    func path(in b: CGRect) -> Path {
        var d = Holiday.Dice(seed &+ 77), p = Path()
        var x = radius + 6
        while x < b.width - radius - 6 {
            for _ in 0..<Int(d.roll(2...5)) {        // icicles grow in small clusters
                guard x < b.width - radius - 6 else { break }
                let w = d.roll(4...6.5), tip = 8 + d.roll(0.3...1) * longest
                p.move(to: CGPoint(x: x - w / 2, y: 2))
                p.addQuadCurve(to: CGPoint(x: x, y: tip), control: CGPoint(x: x - w * 0.12, y: tip * 0.45))
                p.addQuadCurve(to: CGPoint(x: x + w / 2, y: 2), control: CGPoint(x: x + w * 0.12, y: tip * 0.45))
                p.closeSubpath()
                x += w + d.roll(1...5)
            }
            x += d.roll(26...80)
        }
        return p
    }
}

/// Icicles glow in the card's color at night and are plain pale-blue ice on the light pages.
private struct Icicles: View {
    @Environment(\.colorScheme) private var scheme
    let shape: IcicleShape, color: Color
    var body: some View {
        let c = scheme == .dark ? color : Holiday.snow
        shape.fill(LinearGradient(colors: [scheme == .dark ? .white : Color(hex: 0xC9DDF8), c, c.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            .glow(color: c.opacity(0.8), radius: 4)
    }
}

extension View {
    /// Snow along the card's top edge, with icicles glowing in the card's own color.
    func snowCap(radius: CGFloat, color: Color = .jagCyan, icicles: CGFloat = 12, seed: Int = 7) -> some View {
        overlay(alignment: .top) {
            WhenHoliday {
                ZStack(alignment: .top) {
                    Icicles(shape: IcicleShape(radius: radius, seed: seed, longest: icicles), color: color)
                    SnowCapShape(radius: radius, seed: seed)
                        .fill(Holiday.snowShade)
                        .glow(color: .black.opacity(0.35), radius: 3, y: 2)
                }
                .frame(height: icicles + 8)
            }
        }
    }

    /// A Santa hat tipped over the top of the round team logo.
    func santaHat(logo size: CGFloat) -> some View {
        overlay(alignment: .top) {
            WhenHoliday {
                SantaHat().frame(width: size * 0.74, height: size * 0.56)
                    .rotationEffect(.degrees(14))
                    .offset(x: size * 0.17, y: -size * 0.27)
            }
        }
    }
}

struct SantaHat: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 100, y: size.height / 76)
            var cone = Path()
            cone.move(to: CGPoint(x: 11, y: 58))
            cone.addCurve(to: CGPoint(x: 88, y: 26), control1: CGPoint(x: 18, y: 14), control2: CGPoint(x: 58, y: -8))
            cone.addCurve(to: CGPoint(x: 78, y: 58), control1: CGPoint(x: 74, y: 24), control2: CGPoint(x: 74, y: 42))
            cone.closeSubpath()
            ctx.fill(cone, with: .linearGradient(Gradient(colors: [Color(hex: 0xFF3B4E), Color(hex: 0xC4122A), Color(hex: 0x8A0B1D)]),
                                                 startPoint: CGPoint(x: 25, y: 10), endPoint: CGPoint(x: 82, y: 58)))
            var fold = Path()
            fold.move(to: CGPoint(x: 60, y: 57)); fold.addQuadCurve(to: CGPoint(x: 80, y: 23), control: CGPoint(x: 58, y: 32))
            ctx.stroke(fold, with: .color(Color(hex: 0x6E0716).opacity(0.7)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            // Fluffy trim and pom-pom
            for i in 0..<9 {
                let c = CGPoint(x: 9 + CGFloat(i) * 9, y: 61 + (i % 2 == 0 ? 0 : 1.5))
                ctx.fill(Holiday.circle(c, 8), with: .linearGradient(Gradient(colors: [.white, Color(hex: 0xC9D6EE)]),
                                                                     startPoint: CGPoint(x: 0, y: 53), endPoint: CGPoint(x: 0, y: 71)))
            }
            ctx.fill(Holiday.circle(CGPoint(x: 89, y: 29), 9.5), with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xC9D6EE)]),
                                                                                         center: CGPoint(x: 86, y: 25), startRadius: 1, endRadius: 14))
        }
        .glow(color: .black.opacity(0.4), radius: 3, y: 2)
    }
}

// MARK: Ornaments

/// Three ornaments swinging from the snow on the Home banner: a basketball, a paw and the team's founding year.
struct HomeOrnaments: View {
    @Environment(\.colorScheme) private var scheme
    var compact = false

    var body: some View {
        HolidayClock { now in
            Canvas { ctx, _ in
                let t = now.timeIntervalSinceReferenceDate, k: CGFloat = compact ? 0.72 : 1
                ctx.scaleBy(x: k, y: k)
                hang(ctx, x: 28, drop: 46, t, 3.9) { c, at in
                    Holiday.glow(c, at, 34, Color(hex: 0xFF8A2B), 0.4)
                    Holiday.basketball(c, at, 19)
                }
                hang(ctx, x: 78, drop: 88, t, 4.7) { c, at in
                    bauble(c, at, .jagPink)
                    Holiday.paw(c, CGPoint(x: at.x, y: at.y - 0.5), 11.5, .white)
                }
                hang(ctx, x: 128, drop: 34, t, 4.3) { c, at in
                    bauble(c, at, .jagBlue)
                    c.draw(Text("12").font(.jagDisplay(15)).foregroundColor(.white), at: at)
                }
            }
        }
        .environment(\.colorScheme, .dark)   // team neon in both appearances
        .frame(width: compact ? 114 : 158, height: compact ? 96 : 132)
    }

    private func hang(_ ctx: GraphicsContext, x: CGFloat, drop: CGFloat, _ t: TimeInterval, _ period: Double,
                      _ ornament: (GraphicsContext, CGPoint) -> Void) {
        var c = ctx
        c.translateBy(x: x, y: 0)
        c.rotate(by: .degrees(sin(t * 2 * .pi / period + Double(x)) * 5))
        var string = Path()
        string.move(to: .zero); string.addLine(to: CGPoint(x: 0, y: drop - 22))
        c.stroke(string, with: .color(Color(hex: scheme == .dark ? 0xC9CED9 : 0x8A93A8).opacity(0.85)), lineWidth: 1.1)
        ornament(c, CGPoint(x: 0, y: drop))
        c.fill(Path(roundedRect: CGRect(x: -4.5, y: drop - 24, width: 9, height: 6), cornerRadius: 1.5), with: .color(.jagGold))
    }

    private func bauble(_ c: GraphicsContext, _ at: CGPoint, _ color: Color) {
        Holiday.glow(c, at, 34, color, 0.45)
        c.fill(Holiday.circle(at, 19), with: .color(color))
        c.fill(Holiday.circle(at, 19), with: .radialGradient(Gradient(colors: [.white.opacity(0.65), .clear, .black.opacity(0.45)]),
                                                             center: CGPoint(x: at.x - 7, y: at.y - 8), startRadius: 0, endRadius: 30))
    }
}

// MARK: Winter court

/// The bottom of Home: a snowy night court in Co-op City, with a basketball Christmas tree and a snowman
/// in a Jaguars jersey who never misses.
struct WinterCourt: View {
    @Environment(\.isCompact) private var compact
    private static let tall: CGFloat = 210, ground: CGFloat = 178

    var body: some View {
        let height: CGFloat = compact ? 168 : Self.tall
        ZStack {
            Canvas { ctx, size in
                let k = size.height / Self.tall
                ctx.scaleBy(x: k, y: k)
                backdrop(ctx, size.width / k)
            }
            HolidayClock { now in
                Canvas { ctx, size in
                    let k = size.height / Self.tall
                    ctx.scaleBy(x: k, y: k)
                    scene(ctx, size.width / k, now.timeIntervalSinceReferenceDate)
                }
            }
        }
        .environment(\.colorScheme, .dark)   // always a night game
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.jagPurple.opacity(0.35)))
    }

    private func backdrop(_ ctx: GraphicsContext, _ w: CGFloat) {
        let ground = Self.ground
        ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: Self.tall)),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0x070914), Color(hex: 0x15112E), Color(hex: 0x3A1440)]),
                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: ground)))
        var d = Holiday.Dice(1968)
        for _ in 0..<Int(w / 16) {
            ctx.fill(Holiday.circle(CGPoint(x: d.roll() * w, y: d.roll(4...90)), d.roll(0.4...1.1)), with: .color(.white.opacity(d.roll(0.25...0.8))))
        }
        // Co-op City's towers
        var x: CGFloat = -14
        while x < w {
            let tw = CGFloat(d.roll(34...62)), th = CGFloat(d.roll(52...116)), top = ground - th
            ctx.fill(Path(CGRect(x: x, y: top, width: tw, height: th + 10)), with: .color(Color(hex: 0x0D1122)))
            ctx.fill(Path(roundedRect: CGRect(x: x - 1, y: top - 3, width: tw + 2, height: 4.5), cornerRadius: 2), with: .color(Color(hex: 0xC6D4EE).opacity(0.75)))
            for row in stride(from: top + 9, to: ground - 8, by: 10) {
                for col in stride(from: x + 6, to: x + tw - 7, by: 9) where d.roll() < 0.42 {
                    let c = [Color(hex: 0xFFD98A), Color(hex: 0xFFD98A), .jagCyan, .jagPink][Int(d.roll(0...3.99))]
                    ctx.fill(Path(CGRect(x: col, y: row, width: 4, height: 5)), with: .color(c.opacity(d.roll(0.25...0.7))))
                }
            }
            x += tw + CGFloat(d.roll(6...34))
        }
        // Snow on the ground
        var hill = Path()
        hill.move(to: CGPoint(x: 0, y: ground + 2))
        let n = max(3, Int(w / 150))
        for i in 0..<n {
            let a = w * CGFloat(i) / CGFloat(n), b = w * CGFloat(i + 1) / CGFloat(n), up = CGFloat(d.roll(4...10))
            hill.addCurve(to: CGPoint(x: b, y: ground + 2), control1: CGPoint(x: a + (b - a) * 0.3, y: ground - up), control2: CGPoint(x: b - (b - a) * 0.3, y: ground - up))
        }
        hill.addLine(to: CGPoint(x: w, y: Self.tall)); hill.addLine(to: CGPoint(x: 0, y: Self.tall)); hill.closeSubpath()
        ctx.fill(hill, with: .linearGradient(Gradient(colors: [.white, Color(hex: 0xDCE7FA), Color(hex: 0x8EA6D0)]),
                                             startPoint: CGPoint(x: 0, y: ground - 6), endPoint: CGPoint(x: 0, y: Self.tall)))
    }

    private func scene(_ ctx: GraphicsContext, _ w: CGFloat, _ t: TimeInterval) {
        let hoop = w * 0.5 - 4, reach = min(250, w * 0.33)
        if w > 760 {
            for (x, s) in [(w * 0.5 - reach - 150, 1.0), (w * 0.5 + reach + 130, 1.12), (w * 0.5 + reach + 210, 0.8)] { pine(ctx, x, s) }
        }
        tree(ctx, w * 0.5 - reach - 8, t)
        let clock = Holiday.loop(t, 6)
        let swish = clock > 2.15 && clock < 2.9 ? sin((clock - 2.15) * 18) * (2.9 - clock) * 5 : 0
        stand(ctx, hoop)
        let snowman = w * 0.5 + reach
        shooter(ctx, snowman, clock)
        ball(ctx, clock, hands: CGPoint(x: snowman - 7, y: Self.ground - 104), rim: CGPoint(x: hoop + 8, y: Self.ground - 92))
        net(ctx, hoop, swish)
    }

    /// A pine with snow on its branches.
    private func pine(_ ctx: GraphicsContext, _ x: CGFloat, _ s: CGFloat) {
        var c = ctx
        c.translateBy(x: x, y: Self.ground + 2); c.scaleBy(x: s, y: s)
        c.fill(Path(CGRect(x: -3, y: -10, width: 6, height: 12)), with: .color(Color(hex: 0x4A2C18)))
        for (y, half, h) in [(-8.0, 26.0, 36.0), (-30.0, 20.0, 32.0), (-50.0, 14.0, 28.0)] {
            var p = Path()
            p.move(to: CGPoint(x: -half, y: y)); p.addLine(to: CGPoint(x: 0, y: y - h)); p.addLine(to: CGPoint(x: half, y: y)); p.closeSubpath()
            c.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: 0x1B6E55), Color(hex: 0x0C3A33)]), startPoint: CGPoint(x: 0, y: y - h), endPoint: CGPoint(x: 0, y: y)))
            var snow = Path()
            snow.move(to: CGPoint(x: -half * 0.42, y: y - h * 0.58)); snow.addLine(to: CGPoint(x: 0, y: y - h - 1)); snow.addLine(to: CGPoint(x: half * 0.42, y: y - h * 0.58))
            snow.addQuadCurve(to: CGPoint(x: 0, y: y - h * 0.62), control: CGPoint(x: half * 0.2, y: y - h * 0.42))
            snow.addQuadCurve(to: CGPoint(x: -half * 0.42, y: y - h * 0.58), control: CGPoint(x: -half * 0.2, y: y - h * 0.42))
            c.fill(snow, with: .color(Color(hex: 0xEAF1FF)))
        }
    }

    /// The team's Christmas tree: a pyramid of basketballs with lights and a star.
    private func tree(_ ctx: GraphicsContext, _ x: CGFloat, _ t: TimeInterval) {
        let r: CGFloat = 11, rows = 5, base = Self.ground - 8
        func spot(_ row: Int, _ i: Int) -> CGPoint {   // row 0 is the top ball
            CGPoint(x: x + (CGFloat(i) - CGFloat(row) / 2) * r * 2, y: base - r - CGFloat(rows - 1 - row) * r * 1.74)
        }
        Holiday.glow(ctx, CGPoint(x: x, y: base - 48), 96, .jagGold, 0.24)
        for row in 0..<rows { for i in 0...row { Holiday.basketball(ctx, spot(row, i), r, spin: Double(row * 3 + i) * 0.9) } }
        for row in 0..<rows {                          // snow on the balls along each side
            for i in Set([0, row]) {
                let c = spot(row, i)
                var cap = Path()
                cap.addArc(center: c, radius: r + 0.6, startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
                cap.addQuadCurve(to: CGPoint(x: c.x - r * 0.96, y: c.y - r * 0.44), control: CGPoint(x: c.x, y: c.y - r * 0.28))
                ctx.fill(cap, with: .color(.white))
            }
        }
        var k = 0
        for row in 1..<rows { for i in 0..<row {       // a light in each gap
            let a = spot(row, i), c = CGPoint(x: a.x + r, y: a.y - 2), color = Holiday.colors[k % 5]
            let on = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 3 + Double(k) * 1.7))
            Holiday.glow(ctx, c, 10, color, 0.8 * on)
            ctx.fill(Holiday.circle(c, 2.6), with: .color(color.opacity(0.4 + 0.6 * on)))
            k += 1
        } }
        let top = CGPoint(x: x, y: spot(0, 0).y - r - 9)
        Holiday.glow(ctx, top, 30, .jagGold, 0.55 + 0.2 * sin(t * 2))
        var star = Path()
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2, d: CGFloat = i % 2 == 0 ? 12 : 5
            let p = CGPoint(x: top.x + cos(a) * d, y: top.y + sin(a) * d)
            if i == 0 { star.move(to: p) } else { star.addLine(to: p) }
        }
        star.closeSubpath()
        ctx.fill(star, with: .color(Color(hex: 0xFFD34D)))
    }

    /// The hoop seen from the side: snowy pole, neon backboard, and the back of the rim.
    private func stand(_ ctx: GraphicsContext, _ x: CGFloat) {
        let rim = Self.ground - 92, pole = x - 42
        var p = Path()
        p.move(to: CGPoint(x: pole, y: Self.ground + 2)); p.addLine(to: CGPoint(x: pole, y: rim - 22)); p.addLine(to: CGPoint(x: x - 18, y: rim - 14))
        ctx.stroke(p, with: .color(Color(hex: 0x39415C)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        var board = Path()
        board.addLines([CGPoint(x: x - 20, y: rim - 42), CGPoint(x: x - 7, y: rim - 50), CGPoint(x: x - 7, y: rim + 4), CGPoint(x: x - 20, y: rim + 12)])
        board.closeSubpath()
        ctx.fill(board, with: .color(Color.jagCyan.opacity(0.12)))
        Holiday.neonStroke(ctx, board, .jagCyan)
        var square = Path()
        square.addLines([CGPoint(x: x - 16.5, y: rim - 20), CGPoint(x: x - 10, y: rim - 24), CGPoint(x: x - 10, y: rim - 6), CGPoint(x: x - 16.5, y: rim - 2)])
        square.closeSubpath()
        Holiday.neonStroke(ctx, square, .jagPink, width: 1.4)
        ctx.fill(Path(ellipseIn: CGRect(x: pole - 6, y: rim - 29, width: 12, height: 8)), with: .color(.white))
        var snow = Path()
        snow.move(to: CGPoint(x: x - 23, y: rim - 40))
        snow.addQuadCurve(to: CGPoint(x: x - 4, y: rim - 51), control: CGPoint(x: x - 16, y: rim - 56))
        snow.addQuadCurve(to: CGPoint(x: x - 23, y: rim - 40), control: CGPoint(x: x - 10, y: rim - 44))
        ctx.fill(snow, with: .color(.white))
    }

    private func net(_ ctx: GraphicsContext, _ x: CGFloat, _ swish: Double) {
        let rim = Self.ground - 92, left = x - 7, right = x + 23, mid = (left + right) / 2
        var p = Path()
        for i in 0...4 {
            let f = CGFloat(i) / 4, top = left + (right - left) * f
            for lean in [-1.0, 1.0] {
                let g = min(1, max(0, f + lean * 0.25))
                p.move(to: CGPoint(x: top, y: rim + 1))
                p.addQuadCurve(to: CGPoint(x: mid + (g - 0.5) * 17 + swish, y: rim + 25 + abs(swish) * 0.6),
                               control: CGPoint(x: top + (mid - top) * 0.3 + swish * 0.4, y: rim + 13))
            }
        }
        ctx.stroke(p, with: .color(.white.opacity(0.75)), lineWidth: 1)
        Holiday.neonStroke(ctx, Path(ellipseIn: CGRect(x: left, y: rim - 3.5, width: right - left, height: 7)), Color(hex: 0xFF7A1A))
    }

    /// The shot, over six seconds: hold, release, swish, bounce and roll back to the snowman.
    private func ball(_ ctx: GraphicsContext, _ s: Double, hands: CGPoint, rim: CGPoint) {
        let r: CGFloat = 9, floor = Self.ground - 8
        var at = hands, spin = 0.35, fade = 1.0
        func mix(_ a: CGFloat, _ b: CGFloat, _ p: Double) -> CGFloat { a + (b - a) * p }
        switch s {
        case ..<1.1:
            at.y += sin(max(0, (s - 0.6) / 0.5) * .pi) * 7          // dips before the release
        case ..<2.15:
            let p = (s - 1.1) / 1.05, peak = min(hands.y, rim.y) - 112
            at.x = mix(hands.x, rim.x, p)
            at.y = (1 - p) * (1 - p) * hands.y + 2 * p * (1 - p) * peak + p * p * rim.y
            spin += p * 9
        case ..<2.6:
            let p = (s - 2.15) / 0.45
            at = CGPoint(x: rim.x, y: mix(rim.y, floor, p * p)); spin = 9.35
        case ..<3.2:
            let p = (s - 2.6) / 0.6
            at = CGPoint(x: mix(rim.x, rim.x + 26, p), y: floor - 26 * 4 * p * (1 - p)); spin = 9.35 + p * 2
        case ..<5:
            let p = (s - 3.2) / 1.8, end = hands.x - 32
            at = CGPoint(x: mix(rim.x + 26, end, p * (2 - p)), y: floor); spin = 11.35 + p * (2 - p) * Double(end - rim.x - 26) / Double(r)
        case ..<5.4:
            at = CGPoint(x: hands.x - 32, y: floor); spin = 11.35 + Double(hands.x - 32 - rim.x - 26) / Double(r); fade = 1 - (s - 5) / 0.4
        default:
            fade = min(1, (s - 5.4) / 0.4)                            // the next ball
        }
        var c = ctx; c.opacity = fade
        Holiday.glow(c, at, 20, Color(hex: 0xFF8A2B), 0.35)
        Holiday.basketball(c, at, r, spin: spin)
    }

    private func shooter(_ ctx: GraphicsContext, _ x: CGFloat, _ s: Double) {
        let floor = Self.ground + 3
        let belly = CGPoint(x: x, y: floor - 21), chest = CGPoint(x: x, y: floor - 53), head = CGPoint(x: x, y: floor - 78)
        func snowball(_ c: CGPoint, _ r: CGFloat) {
            ctx.fill(Holiday.circle(c, r), with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xE3ECFB), Color(hex: 0x9DB3DA)]),
                                                                 center: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.6))
        }
        snowball(belly, 23)
        snowball(chest, 17)
        // Jersey: pink with blue trim, number 12
        var j = ctx
        j.clip(to: Holiday.circle(chest, 17.3))
        var shirt = Path()
        shirt.addLines([CGPoint(x: x - 9, y: chest.y - 18), CGPoint(x: x - 5, y: chest.y - 9), CGPoint(x: x + 5, y: chest.y - 9), CGPoint(x: x + 9, y: chest.y - 18),
                        CGPoint(x: x + 12, y: chest.y - 18), CGPoint(x: x + 13, y: chest.y - 5), CGPoint(x: x + 19, y: chest.y + 2), CGPoint(x: x + 19, y: chest.y + 18),
                        CGPoint(x: x - 19, y: chest.y + 18), CGPoint(x: x - 19, y: chest.y + 2), CGPoint(x: x - 13, y: chest.y - 5), CGPoint(x: x - 12, y: chest.y - 18)])
        shirt.closeSubpath()
        j.fill(shirt, with: .color(.jagPink))
        j.stroke(shirt, with: .color(.jagBlue), lineWidth: 1.6)
        j.draw(Text("12").font(.jagDisplay(12)).foregroundColor(.white), at: CGPoint(x: x, y: chest.y + 3))
        // Arms: up holding the ball, then the follow-through toward the hoop
        let follow = s > 1.1 && s < 2.8 ? min(1, (s - 1.1) / 0.15) : (s >= 2.8 && s < 5.4 ? max(0, 1 - (s - 2.8) / 0.4) : 0)
        let rest = s >= 2.8 && s < 5.4 ? min(1, (s - 2.8) / 0.4) : 0
        var arms = Path()
        for side in [-1.0, 1.0] {
            let shoulder = CGPoint(x: x + side * 14, y: chest.y - 6)
            let up = CGPoint(x: x - 7 + side * 9, y: floor - 103), wave = CGPoint(x: x - 26 + side * 5, y: floor - 98), low = CGPoint(x: x + side * 32, y: chest.y + 4)
            let raised = CGPoint(x: up.x + (wave.x - up.x) * follow, y: up.y + (wave.y - up.y) * follow)
            let hand = CGPoint(x: raised.x + (low.x - raised.x) * rest, y: raised.y + (low.y - raised.y) * rest)
            arms.move(to: shoulder)
            arms.addQuadCurve(to: hand, control: CGPoint(x: x + side * 25, y: (shoulder.y + hand.y) / 2 + 2))
        }
        ctx.stroke(arms, with: .color(Color(hex: 0x7A4A28)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        // Head: headband, eyes on the rim, carrot nose, smile
        snowball(head, 12.5)
        var band = ctx
        band.clip(to: Holiday.circle(head, 12.8))
        band.fill(Path(CGRect(x: x - 14, y: head.y - 8.5, width: 28, height: 4.8)), with: .color(.jagPink))
        for e in [-6.5, 1.0] { ctx.fill(Holiday.circle(CGPoint(x: x + e, y: head.y - 0.5), 1.5), with: .color(Color(hex: 0x10131F))) }
        var nose = Path()
        nose.addLines([CGPoint(x: x - 3, y: head.y + 1), CGPoint(x: x - 16, y: head.y + 3.2), CGPoint(x: x - 3, y: head.y + 4.6)]); nose.closeSubpath()
        ctx.fill(nose, with: .color(Color(hex: 0xFF8A2B)))
        var smile = Path()
        smile.move(to: CGPoint(x: x - 5.5, y: head.y + 6.5)); smile.addQuadCurve(to: CGPoint(x: x + 4, y: head.y + 5.5), control: CGPoint(x: x - 0.5, y: head.y + 10))
        ctx.stroke(smile, with: .color(Color(hex: 0x10131F)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
    }
}
