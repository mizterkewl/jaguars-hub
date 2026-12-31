import SwiftUI

/// The New Year's party, like the one on jaguarshq.com: fireworks over the skyline, a ball drop tied to the countdown
/// and balloons to pop on Home, pennants on the other pages, and confetti behind the page. It has its own space on
/// every page, holds still for Reduce Motion, and takes itself down when January 3, 2027 begins in New York.
/// After that this file and its uses (`WhenParty`, `partyDecor`, `NewYear`) can be deleted.
enum NewYear {
    /// The Settings switch.
    static let settingKey = "newYearParty2027"

    /// Midnight in New York as 2027 begins, and the moment the party comes down.
    static let midnight = Date(timeIntervalSince1970: 1_798_779_600 - shift)
    static let ends = Date(timeIntervalSince1970: 1_798_952_400 - shift)

    /// Debug builds only: `-partyNow <seconds since 1970>` at launch makes the party act as if it were that time.
    private static let shift: TimeInterval = {
        #if DEBUG
        let pretend = UserDefaults.standard.double(forKey: "partyNow")
        return pretend > 0 ? pretend - Date().timeIntervalSince1970 : 0
        #else
        return 0
        #endif
    }()

    static func isOver(_ now: Date = Date()) -> Bool { now >= ends }

    static let pink = Color(hex: 0xFF2E93), blue = Color(hex: 0x1FB6FF), gold = Color(hex: 0xFFB320)
    static let green = Color(hex: 0x3DFF6E), purple = Color(hex: 0xB06BFF), cyan = Color(hex: 0x4FF3FF)
    static let colors: [Color] = [pink, blue, green, gold, purple, cyan]

    /// Repeatable random numbers, so the skyline and each burst keep their shape every time they're drawn.
    struct Dice {
        private var state: UInt64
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

    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
}

/// Shows its content until the party ends, while the Settings switch is on. It also comes down in an app that is
/// open, or asleep in the background, when the time arrives.
struct WhenParty<Content: View>: View {
    @AppStorage(NewYear.settingKey) private var on = true
    @Environment(\.scenePhase) private var phase
    @State private var over = NewYear.isOver()
    @ViewBuilder var content: Content
    var body: some View {
        if on && !over {
            content
                .onChange(of: phase) { _ in over = NewYear.isOver() }
                .task {
                    while !NewYear.isOver() {
                        do { try await Task.sleep(nanoseconds: UInt64(max(0.2, NewYear.ends.timeIntervalSinceNow) * 1_000_000_000)) } catch { return }
                    }
                    over = true
                }
        }
    }
}

/// Redraws its content on a clock. It holds one still picture for Reduce Motion, and rests while the app is in the
/// background or, on the Mac, while another app is in front.
private struct PartyClock<Content: View>: View {
    var rate = 24.0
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
        if still {
            TimelineView(.periodic(from: Date(timeIntervalSince1970: 0), by: 1)) { content($0.date) }
        } else {
            TimelineView(.animation(minimumInterval: 1 / rate, paused: resting)) { content($0.date) }
        }
    }
}

// MARK: Every page

extension View {
    /// Confetti behind the page and, except on Home (which has the big banner), pennants under the title bar.
    /// The page starts below the pennants, so nothing is covered.
    func partyDecor(pennants: Bool) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if pennants {
                WhenParty {
                    PageGarland().allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
        .background { WhenParty { PageConfetti().allowsHitTesting(false).accessibilityHidden(true) } }
    }
}

private struct PageGarland: View {
    var body: some View {
        Canvas { ctx, size in
            Pennants.draw(ctx, width: size.width, flag: 17)
            Streamers.draw(ctx, width: size.width, length: 32, count: 2)
        }
        .frame(maxWidth: .infinity).frame(height: 36)
        .background(LinearGradient(stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg.opacity(0.88), location: 0.3),
                                           .init(color: Theme.bg.opacity(0.82), location: 0.65), .init(color: Theme.bg.opacity(0), location: 1)],
                                   startPoint: .top, endPoint: .bottom))
    }
}

private struct PageConfetti: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        PartyClock { now in
            Canvas { ctx, size in
                let t = still ? 40 : now.timeIntervalSinceReferenceDate
                Confetti.draw(ctx, size, t, count: size.width < 500 ? 26 : 46, opacity: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

/// The last row of the menu: four small balloons that spell the year.
struct MenuBalloons: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array("2027".enumerated()), id: \.offset) { i, digit in
                Balloon(color: [NewYear.pink, NewYear.gold, NewYear.blue, NewYear.green][i], size: 30, label: String(digit))
                    .padding(.top, i % 2 == 0 ? 0 : 12)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Pieces

private enum Pennants {
    static func draw(_ ctx: GraphicsContext, width: CGFloat, flag: CGFloat) {
        let spans = max(1, Int((width / 330).rounded())), span = width / CGFloat(spans)
        func sag(_ x: CGFloat) -> CGFloat {
            let p = (x / span).truncatingRemainder(dividingBy: 1)
            return 2 + 8 * 4 * p * (1 - p)
        }
        let count = max(4, Int(width / (flag * 1.75))), step = width / CGFloat(count)
        for i in 0..<count {
            let x = (CGFloat(i) + 0.5) * step, w = flag * 0.62
            var p = Path()
            p.move(to: CGPoint(x: x - w, y: sag(x - w)))
            p.addLine(to: CGPoint(x: x + w, y: sag(x + w)))
            p.addLine(to: CGPoint(x: x, y: sag(x) + flag))
            p.closeSubpath()
            ctx.fill(p, with: .color(NewYear.colors[i % NewYear.colors.count]))
            var half = Path()                        // a shaded fold down the middle
            half.move(to: CGPoint(x: x, y: sag(x)))
            half.addLine(to: CGPoint(x: x + w, y: sag(x + w)))
            half.addLine(to: CGPoint(x: x, y: sag(x) + flag))
            half.closeSubpath()
            ctx.fill(half, with: .color(.black.opacity(0.18)))
        }
        var string = Path()
        string.move(to: CGPoint(x: 0, y: 2))
        for x in stride(from: CGFloat(4), through: width, by: 4) { string.addLine(to: CGPoint(x: x, y: sag(x))) }
        ctx.stroke(string, with: .color(Color(hex: 0xFFE9B8)), lineWidth: 1.6)
    }
}

private enum Streamers {
    /// Curly paper hanging in both top corners, longest at the edge.
    static func draw(_ ctx: GraphicsContext, width: CGFloat, length: CGFloat, count: Int) {
        for i in 0..<count {
            let long = length * (1 - CGFloat(i) * 0.2), inset = 9 + CGFloat(i) * 15
            for left in [true, false] {
                let x = left ? inset : width - inset
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0))
                for y in stride(from: CGFloat(2), through: long, by: 2) {
                    p.addLine(to: CGPoint(x: x + sin(y / 5.5 + CGFloat(i)) * 4.5, y: y))
                }
                ctx.stroke(p, with: .color(NewYear.colors[(i + (left ? 0 : 3)) % NewYear.colors.count]),
                           style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private enum Confetti {
    struct Piece { let x, y, w, h, speed, sway, phase, spin: Double }
    static let pieces: [Piece] = {
        var d = NewYear.Dice(2027)
        return (0..<120).map { _ in
            Piece(x: d.roll(), y: d.roll(), w: d.roll(4...7), h: d.roll(3...5), speed: d.roll(16...42),
                  sway: d.roll(5...16), phase: d.roll(0...6.28), spin: d.roll(-2.2...2.2))
        }
    }()

    static func draw(_ ctx: GraphicsContext, _ size: CGSize, _ t: TimeInterval, count: Int, opacity: Double) {
        let h = size.height + 20
        var paths = [Path](repeating: Path(), count: NewYear.colors.count)
        for (i, c) in pieces.prefix(count).enumerated() {
            let y = (c.y * h + t * c.speed).truncatingRemainder(dividingBy: h) - 10
            let x = c.x * size.width + sin(t * 0.9 + c.phase) * c.sway
            let tilt = abs(cos(t * 1.7 + c.phase)) * 0.75 + 0.25      // pieces turn over as they fall
            let place = CGAffineTransform(translationX: x, y: y).rotated(by: t * c.spin + c.phase).scaledBy(x: 1, y: tilt)
            paths[i % paths.count].addPath(Path(CGRect(x: -c.w / 2, y: -c.h / 2, width: c.w, height: c.h)), transform: place)
        }
        for (i, p) in paths.enumerated() { ctx.fill(p, with: .color(NewYear.colors[i].opacity(opacity))) }
    }
}

/// One firework, drawn from its age in seconds: a rising spark, then a burst that spreads, droops and fades.
private struct Firework {
    static let rise = 0.7, life = 2.9, sparks = 36
    let x, y, reach: Double                          // where it bursts, as parts of the sky, and how far it spreads
    let seed: Int

    /// The show that runs by itself: each slot fires again and again, somewhere new each time.
    static func show(_ t: TimeInterval, slots: Int) -> [(Firework, age: Double)] {
        let period = 3.4
        return (0..<slots).map { slot in
            let local = t + Double(slot) * period / Double(slots)
            let turn = Int((local / period).rounded(.down))
            return (Firework(seed: (turn % 100_000) * 16 + slot), age: local - Double(turn) * period)
        }
    }

    init(seed: Int) {
        var d = NewYear.Dice(seed)
        x = d.roll(0.06...0.94); y = d.roll(0.12...0.52); reach = d.roll(48...92)
        self.seed = seed
    }

    func draw(_ ctx: GraphicsContext, _ size: CGSize, age: Double) {
        guard age >= 0, age < Self.life else { return }
        let c = CGPoint(x: x * size.width, y: y * size.height)
        var d = NewYear.Dice(seed &+ 7)
        let first = NewYear.colors[Int(d.roll(0...5.99))], second = NewYear.colors[Int(d.roll(0...5.99))]
        if age < Self.rise {
            let p = age / Self.rise, up = 1 - (1 - p) * (1 - p)
            let y = size.height + (c.y - size.height) * up
            var trail = Path()
            trail.move(to: CGPoint(x: c.x, y: y)); trail.addLine(to: CGPoint(x: c.x, y: y + 26 * (1 - p) + 4))
            ctx.stroke(trail, with: .color(Color(hex: 0xFFE2A0).opacity(0.8)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            return
        }
        let a = age - Self.rise, p = a / (Self.life - Self.rise), fade = pow(1 - p, 1.3)
        func at(_ angle: Double, _ r: Double, _ a: Double) -> CGPoint {
            let out = r * (1 - exp(-2.6 * a))
            return CGPoint(x: c.x + cos(angle) * out, y: c.y + sin(angle) * out + 11 * a * a)
        }
        var rays = [Path(), Path()], tips = Path()
        for i in 0..<Self.sparks {
            let angle = Double(i) / Double(Self.sparks) * 2 * .pi + d.roll(-0.06...0.06), r = reach * (i % 2 == 0 ? d.roll(0.85...1) : d.roll(0.4...0.75))
            let head = at(angle, r, a)
            rays[i % 2].move(to: at(angle, r, max(0, a - 0.26))); rays[i % 2].addLine(to: head)
            tips.move(to: head); tips.addLine(to: CGPoint(x: head.x + 0.1, y: head.y))   // a dot: round caps on a tiny line
        }
        ctx.fill(NewYear.circle(c, reach), with: .radialGradient(Gradient(colors: [first.opacity(0.28 * fade), first.opacity(0)]), center: c, startRadius: 0, endRadius: reach))
        for (i, color) in [first, second].enumerated() {
            ctx.stroke(rays[i], with: .color(color.opacity(fade)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
        ctx.stroke(tips, with: .color(.white.opacity(fade)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
    }
}

/// A shiny balloon on a string, with room for one character.
private struct Balloon: View {
    let color: Color
    var size: CGFloat = 40
    var label = ""
    var body: some View {
        Canvas { ctx, box in
            let w = box.width, tall = w * 1.2
            var string = Path()
            string.move(to: CGPoint(x: w / 2, y: tall + 4))
            string.addCurve(to: CGPoint(x: w / 2, y: box.height), control1: CGPoint(x: w * 0.85, y: tall + (box.height - tall) * 0.4),
                            control2: CGPoint(x: w * 0.15, y: tall + (box.height - tall) * 0.65))
            ctx.stroke(string, with: .color(Color(hex: 0xAAB1C8).opacity(0.8)), lineWidth: 1.2)
            var knot = Path()
            knot.move(to: CGPoint(x: w / 2, y: tall - 2)); knot.addLine(to: CGPoint(x: w / 2 + 4, y: tall + 5)); knot.addLine(to: CGPoint(x: w / 2 - 4, y: tall + 5))
            knot.closeSubpath()
            ctx.fill(knot, with: .color(color))
            let body = Path(ellipseIn: CGRect(x: 0, y: 0, width: w, height: tall))
            ctx.fill(body, with: .color(color))
            ctx.fill(body, with: .radialGradient(Gradient(colors: [.white.opacity(0.55), .clear, .black.opacity(0.38)]),
                                                 center: CGPoint(x: w * 0.33, y: tall * 0.26), startRadius: 0, endRadius: tall * 0.95))
        }
        .overlay(alignment: .top) {
            if !label.isEmpty {
                Text(label).font(.custom("Bungee", fixedSize: size * 0.42)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2)
                    .frame(width: size, height: size * 1.2)
            }
        }
        .frame(width: size, height: size * 1.95)
    }
}

/// The skyline, drawn once: dark towers with some of the windows lit.
private struct Skyline: View {
    let height: CGFloat
    var body: some View {
        Canvas { ctx, size in
            for (layer, color) in [Color(hex: 0x2A1650), Color(hex: 0x0D0A1C)].enumerated() {
                var d = NewYear.Dice(40 + layer), x: CGFloat = -8
                var towers = Path(), windows = Path()
                while x < size.width {
                    let w = CGFloat(d.roll(26...52))
                    let h = height * CGFloat(layer == 0 ? d.roll(0.6...1) : d.roll(0.3...0.7)), top = size.height - h
                    towers.addRect(CGRect(x: x, y: top, width: w + 0.5, height: h))
                    if d.roll() > 0.72 {             // a spire
                        towers.move(to: CGPoint(x: x + w * 0.3, y: top)); towers.addLine(to: CGPoint(x: x + w / 2, y: top - h * 0.28))
                        towers.addLine(to: CGPoint(x: x + w * 0.7, y: top)); towers.closeSubpath()
                    }
                    if layer == 1 {
                        for wy in stride(from: top + 7, to: size.height - 4, by: 9) {
                            for wx in stride(from: x + 6, to: x + w - 6, by: 8) where d.roll() > 0.55 {
                                windows.addRect(CGRect(x: wx, y: wy, width: 3, height: 4))
                            }
                        }
                    }
                    x += w
                }
                ctx.fill(towers, with: .color(color))
                ctx.fill(windows, with: .color(Color(hex: 0xFFD27A).opacity(0.65)))
            }
        }
    }
}

/// Pennants and streamers along the top of the banner, drawn once.
private struct Trim: View {
    let compact: Bool
    var body: some View {
        Canvas { ctx, size in
            Pennants.draw(ctx, width: size.width, flag: 22)
            Streamers.draw(ctx, width: size.width, length: compact ? 74 : 120, count: compact ? 3 : 4)
        }
    }
}

private struct PartyButtonStyle: ButtonStyle {
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.jagBody(13, weight: .bold)).lineLimit(1).fixedSize()
            .foregroundStyle(filled ? Color(hex: 0x1B1204) : .white)
            .padding(.horizontal, 13).frame(minHeight: 40)
            .background(filled ? Color(hex: 0xFFC247) : Color(hex: 0x0D0A1C).opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(NewYear.gold, lineWidth: 1.2))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: Home banner

struct NewYearBanner: View {
    @Environment(\.isCompact) private var compact
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var launched: [(seed: Int, at: Date)] = []
    @State private var popped: [Int: Date] = [:]
    @State private var practice: Date?               // when a practice drop starts; always a whole second

    /// What the ball and the countdown are doing at one moment.
    private struct Moment { var ball = 0.0, count: Int?, finale = false }

    private func moment(_ now: Date) -> Moment {
        if let practice {
            let e = now.timeIntervalSince(practice)
            if e < 10 { return Moment(ball: max(0, e / 10), count: min(10, 10 - Int(e.rounded(.down)))) }
            if e < 18 { return Moment(ball: 1, finale: true) }
        }
        let left = NewYear.midnight.timeIntervalSince(now)
        if left <= 0 { return Moment(ball: 1, finale: left > -30) }
        return Moment(ball: left < 60 ? 1 - left / 60 : 0, count: left <= 10 ? Int(left.rounded(.up)) : nil)
    }

    /// The part of the banner kept free of words for the ball: the bottom on iPhone, the right side elsewhere.
    private var ballRoom: CGFloat { compact ? 150 : 200 }

    var body: some View {
        words
            .padding(.top, compact ? 46 : 52).padding(.bottom, compact ? ballRoom : 40).padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .padding(.trailing, compact ? 0 : ballRoom)
            .frame(minHeight: compact ? 0 : 340)
            .background { scene }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(NewYear.gold, lineWidth: 1.5).allowsHitTesting(false))
            .background {                            // the glow has its own still shape, so it isn't blurred again on every frame
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x24104A)).glow(color: NewYear.gold.opacity(0.35), radius: 16)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // MARK: Words and buttons

    private var words: some View {
        // Whole seconds, counted from a date in the past so the ticks line up with midnight.
        TimelineView(.periodic(from: NewYear.midnight.addingTimeInterval(-10_000_000), by: 1)) { tick in
            let now = tick.date, m = moment(now)
            VStack(spacing: compact ? 9 : 11) {
                Text("HAPPY NEW YEAR").font(.jagDisplay(compact ? 19 : 23)).foregroundStyle(.white)
                    .shadow(color: NewYear.pink, radius: 3).shadow(color: NewYear.pink.opacity(0.8), radius: 10)
                    .lineLimit(1).minimumScaleFactor(0.6)
                year
                if let count = m.count {
                    Text("\(count)").font(.jagDisplay(44)).foregroundStyle(.white).shadow(color: NewYear.cyan, radius: 10)
                        .frame(height: 56).accessibilityHidden(practice != nil)
                } else if m.finale || now >= NewYear.midnight {
                    Text("From all of us at Jaguars Academy Elite").font(.jagBody(15, weight: .semibold)).foregroundStyle(.white)
                        .shadow(color: .black, radius: 4).multilineTextAlignment(.center).frame(minHeight: 56)
                } else {
                    countdown(Int(NewYear.midnight.timeIntervalSince(now).rounded(.up)))
                }
                if !still {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { buttons(now) }
                        VStack(spacing: 8) { buttons(now) }
                    }
                }
            }
        }
    }

    private var year: some View {
        let text = Text(verbatim: "2027").font(.jagDisplay(compact ? 66 : 84))
        return text
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFF0C2), Color(hex: 0xFFC247), Color(hex: 0xF59A12)], startPoint: .top, endPoint: .bottom))
            .overlay {                               // rows of small lights, like a marquee sign
                Canvas { ctx, size in
                    var dots = Path()
                    for y in stride(from: CGFloat(4), to: size.height, by: 8) {
                        for x in stride(from: CGFloat(4), to: size.width, by: 8) { dots.addPath(NewYear.circle(CGPoint(x: x, y: y), 1.2)) }
                    }
                    ctx.fill(dots, with: .color(Color(hex: 0x8A4B00).opacity(0.6)))
                }
                .mask { text }
                .accessibilityHidden(true)
            }
            .lineLimit(1).fixedSize()
            .padding(.vertical, compact ? -10 : -13)  // Bungee leaves tall gaps above and below its numbers
            .shadow(color: NewYear.gold.opacity(0.75), radius: 12)
    }

    private func countdown(_ left: Int) -> some View {
        HStack(spacing: 8) {
            clock(left / 3600, "Hours", NewYear.pink)
            clock(left / 60 % 60, "Minutes", NewYear.blue)
            clock(left % 60, "Seconds", NewYear.green)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(left / 3600) hours and \(left / 60 % 60) minutes until midnight in New York")
    }

    private func clock(_ n: Int, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(String(format: "%02d", n)).font(.jagKicker(23)).monospacedDigit().foregroundStyle(.white)
            Text(unit.uppercased()).font(.jagKicker(8.5)).tracking(0.8).foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 78, height: 56)
        .background(Color(hex: 0x0D0A1C).opacity(0.88), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: 1.2))
    }

    @ViewBuilder private func buttons(_ now: Date) -> some View {
        Button("Launch fireworks") {
            let at = Date()
            launched.removeAll { at.timeIntervalSince($0.at) > Firework.life + 1 }
            guard launched.count < 18 else { return }
            for i in 0..<3 { launched.append((seed: Int.random(in: 0..<1_000_000), at: at.addingTimeInterval(Double(i) * 0.22))) }
        }
        .buttonStyle(PartyButtonStyle(filled: true))
        Button(now < NewYear.midnight ? "Practice the ball drop" : "Drop the ball again") {
            practice = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.up))
        }
        .buttonStyle(PartyButtonStyle())
        .disabled(practice.map { now.timeIntervalSince($0) < 18 } ?? false)
    }

    // MARK: Scene

    private var scene: some View {
        PartyClock { now in
            let t = still ? 1000.4 : now.timeIntervalSinceReferenceDate, m = moment(now)
            ZStack {
                LinearGradient(colors: [Color(hex: 0x0B0720), Color(hex: 0x24104A), Color(hex: 0x6B2A4E), Color(hex: 0x8A4A2C)], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    for f in Firework.show(t, slots: m.finale ? 7 : compact ? 3 : 5) { f.0.draw(ctx, size, age: f.age) }
                    for l in launched { Firework(seed: l.seed).draw(ctx, size, age: now.timeIntervalSince(l.at)) }
                }
                .allowsHitTesting(false)
                Skyline(height: compact ? 84 : 120).allowsHitTesting(false)
                GeometryReader { g in balloons(g.size, t, now) }
                Canvas { ctx, size in
                    drawBall(ctx, size, t, m)
                    Confetti.draw(ctx, size, t, count: m.finale ? 80 : compact ? 26 : 44, opacity: 0.85)
                }
                .allowsHitTesting(false)
                Trim(compact: compact).allowsHitTesting(false)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawBall(_ ctx: GraphicsContext, _ size: CGSize, _ t: TimeInterval, _ m: Moment) {
        let r: CGFloat = compact ? 19 : 27
        let x = compact ? size.width / 2 : size.width - ballRoom * 0.55
        let top = compact ? size.height - ballRoom + r + 6 : r + 44, roof = size.height - (compact ? 42 : 74)
        let c = CGPoint(x: x, y: top + (roof - r - 4 - top) * m.ball)

        // The tower it lands on, with the year on its sign.
        let half: CGFloat = compact ? 38 : 50
        ctx.fill(Path(CGRect(x: x - half, y: roof, width: half * 2, height: size.height - roof)), with: .color(Color(hex: 0x07050F)))
        var pole = Path()
        pole.move(to: CGPoint(x: x, y: compact ? top - r - 4 : 30)); pole.addLine(to: CGPoint(x: x, y: roof))
        ctx.stroke(pole, with: .color(Color(hex: 0xE8E4F5)), lineWidth: 2.5)
        let lit = m.ball >= 1
        ctx.draw(Text(verbatim: "2027").font(.custom("Bungee", fixedSize: compact ? 19 : 25)).foregroundColor(lit ? Color(hex: 0xFFE9B8) : NewYear.gold),
                 at: CGPoint(x: x, y: roof + (compact ? 21 : 30)))

        // Slow beams of light, then the mirrored ball.
        var beams = Path()
        let long = r * (lit ? 4.4 : 3.2)
        for i in 0..<10 {
            let a = Double(i) / 10 * 2 * .pi + t * 0.25
            beams.move(to: c)
            for edge in [a - 0.1, a + 0.1] {
                beams.addLine(to: CGPoint(x: c.x + CGFloat(cos(edge)) * long, y: c.y + CGFloat(sin(edge)) * long))
            }
            beams.closeSubpath()
        }
        ctx.fill(beams, with: .radialGradient(Gradient(colors: [Color(hex: 0xFFD9F0).opacity(0.5), .clear]), center: c, startRadius: r, endRadius: long))
        let ball = NewYear.circle(c, r)
        ctx.fill(ball, with: .color(Color(hex: 0x39405E)))
        var tiles = ctx
        tiles.clip(to: ball)
        let cell = r * 2 / 8
        var paths = [Path](repeating: Path(), count: 7)
        for row in 0..<8 {
            for col in 0..<9 {
                let twinkle = Int((t * 1.5 + Double(row * 5 + col * 3)).rounded(.down)) + row * 7 + col * 11
                paths[abs(twinkle) % 7].addRect(CGRect(x: c.x - r + CGFloat(col) * cell - (row % 2 == 0 ? 0 : cell / 2), y: c.y - r + CGFloat(row) * cell,
                                                       width: cell - 0.8, height: cell - 0.8))
            }
        }
        for (i, p) in paths.enumerated() { tiles.fill(p, with: .color(i < 6 ? NewYear.colors[i].opacity(0.7) : .white.opacity(0.9))) }
        ctx.fill(ball, with: .radialGradient(Gradient(colors: [.white.opacity(0.75), .clear, .black.opacity(0.5)]),
                                             center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.7))
    }

    /// Balloons stay beside the ball and the words, never on them. A popped one floats back after a few seconds.
    private func balloons(_ size: CGSize, _ t: TimeInterval, _ now: Date) -> some View {
        let w = size.width
        var spots: [(x: CGFloat, up: CGFloat, size: CGFloat, color: Color)]
        if compact {
            spots = [(w * 0.11, 78, 40, NewYear.pink), (w * 0.27, 52, 32, NewYear.purple), (w * 0.74, 54, 32, NewYear.green), (w * 0.89, 80, 42, NewYear.blue)]
        } else {
            spots = [(32, 96, 44, NewYear.pink), (w - 32, 100, 46, NewYear.purple), (w - 194, 66, 38, NewYear.green)]
            if w > 780 { spots.append((86, 66, 40, NewYear.gold)) }
        }
        return ForEach(Array(spots.enumerated()), id: \.offset) { i, s in
            let gone = popped[i].map { now.timeIntervalSince($0) } ?? 100
            let bob = still ? 0 : sin(t * 1.1 + Double(i) * 1.7) * 5
            ZStack {
                if gone >= 5 {
                    Balloon(color: s.color, size: s.size)
                        .scaleEffect(min(1, (gone - 5) * 2.5 + 0.1))
                        .contentShape(Rectangle())
                        .onTapGesture { popped[i] = Date() }
                } else if gone < 0.45 {
                    Pop(color: s.color, p: max(0, gone / 0.45)).frame(width: s.size * 1.8, height: s.size * 1.8).offset(y: -s.size * 0.35)
                }
            }
            .frame(width: s.size, height: s.size * 1.95)
            .position(x: s.x, y: size.height - s.up + bob)
        }
    }
}

/// Scraps flying out of a popped balloon.
private struct Pop: View {
    let color: Color
    let p: Double
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<11 {
                let a = Double(i) / 11 * 2 * .pi, r = size.width / 2 * (0.25 + 0.7 * p)
                ctx.fill(NewYear.circle(CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r), 3.2 * (1 - p) + 0.6), with: .color(color))
            }
        }
        .allowsHitTesting(false)
    }
}
