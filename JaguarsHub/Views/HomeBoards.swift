import SwiftUI

// The Home sections that show one big card at a time: event tickets and news. Announcements use the same deck.

/// One card at a time. On iPhone and iPad it swipes; on the Mac the buttons under it change the card.
struct HomeDeck<Page: View>: View {
    let ids: [String]
    @Binding var at: String?
    @ViewBuilder let page: (String) -> Page

    /// The card on show. The chosen one can go away when it's deleted or over.
    static func current(_ ids: [String], _ at: String?) -> String? { ids.contains(at ?? "") ? at : ids.first }

    var body: some View {
        #if os(iOS)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(ids, id: \.self) { page($0).containerRelativeFrame(.horizontal) }
            }
            .scrollTargetLayout()
            .fixedSize(horizontal: false, vertical: true)   // every card gets the height of the tallest
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $at)
        .onScrollPhaseChange { _, phase, context in   // after a swipe, light the button of the card it stopped on
            guard phase == .idle else { return }
            let g = context.geometry, i = Int((g.contentOffset.x / max(1, g.containerSize.width)).rounded())
            if ids.indices.contains(i), ids[i] != Self.current(ids, at) { at = ids[i] }
        }
        #else
        let current = Self.current(ids, at)
        ZStack {   // all of them, so the section keeps the height of the tallest
            ForEach(ids, id: \.self) { id in
                let on = id == current
                page(id).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.97).zIndex(on ? 1 : 0)
                    .disabled(!on).allowsHitTesting(on).accessibilityHidden(!on)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        #endif
    }
}

/// The row of buttons under a deck, one for each card. It keeps the chosen one in view.
struct DeckRail<Label: View>: View {
    let ids: [String]
    @Binding var at: String?
    let name: (String) -> String
    @ViewBuilder let label: (String, Bool) -> Label

    var body: some View {
        let current = HomeDeck<EmptyView>.current(ids, at)
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        Button { withAnimation(.snappy) { at = id } } label: { label(id, id == current).contentShape(Rectangle()) }
                            .buttonStyle(RosterCardPress())
                            .help(name(id))
                            .accessibilityLabel(name(id))
                            .accessibilityAddTraits(id == current ? .isSelected : [])
                            .id(id)
                    }
                }
                .padding(14)   // room for the glow
            }
            .onChange(of: at) { id in if let id { withAnimation(.snappy) { scroll.scrollTo(id, anchor: .center) } } }
        }
        .padding(-14)
    }
}

// MARK: Coming up

/// The next events as game tickets.
struct ComingUpSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var at: String?

    var body: some View {
        let events = Self.next(ScheduleView.events(hub).filter { !$0.eventIsOver() })
        let ids = events.map(\.path)
        HomeSection(title: "Coming up", icon: "ticket.fill", color: .jagPink) {
            Button("Open Schedule") { nav.section = .schedule }.buttonStyle(.jag(.jagPink, prominent: false, compact: true))
        } content: {
            if events.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "basketball").font(.system(size: 26)).foregroundStyle(Color.jagPink)
                    Text("Nothing on the schedule yet. New games and practices show up here.")
                        .font(.jagBody(14)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
            } else {
                HomeDeck(ids: ids, at: $at) { id in
                    if let e = events.first(where: { $0.path == id }) {
                        NavigationLink(value: EventRef(path: e.path)) { EventTicket(e: e, first: id == ids.first) }
                            .buttonStyle(RosterCardPress())
                    }
                }
                if events.count > 1 {
                    DeckRail(ids: ids, at: $at, name: { id in
                        let e = events.first { $0.path == id }
                        return [Dates.pretty(e?["date"].str ?? ""), e?["team"].str ?? "", e?.eventTitle ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
                    }) { id, on in
                        if let e = events.first(where: { $0.path == id }) { dateButton(e, on: on) }
                    }
                }
            }
        }
    }

    /// The next 8 events. Up to 4 games and tournaments always get a ticket, even behind a long run of practices.
    private static func next(_ all: [Doc]) -> [Doc] {
        let games = Set(all.filter { ["Game", "Tournament", "Scrimmage"].contains($0["type"].str) }.prefix(4).map(\.path))
        let others = Set(all.filter { !games.contains($0.path) }.prefix(8 - games.count).map(\.path))
        return all.filter { games.contains($0.path) || others.contains($0.path) }
    }

    private func dateButton(_ e: Doc, on: Bool) -> some View {
        VStack(spacing: 6) {
            EventDateBadge(date: e["date"].str, color: e.eventColor, scale: 0.84).opacity(on ? 1 : 0.5)
            Capsule().fill(on ? e.eventColor : .clear).frame(width: 26, height: 3)
        }
    }
}

/// An event as a ticket: what, when and where, then the date and the countdown on the stub.
struct EventTicket: View {
    @Environment(\.isCompact) private var compact
    let e: Doc
    /// The very next event.
    let first: Bool
    @State private var hover = false
    private var stub: CGFloat { compact ? 92 : 190 }

    var body: some View {
        let c = e.eventColor
        let shape = TicketShape(stub: stub, below: compact)
        TimelineView(.everyMinute) { t in
            if compact {
                VStack(spacing: 0) {
                    details(c, t.date).padding(16).frame(maxHeight: .infinity, alignment: .topLeading)
                    HStack(spacing: 14) { date(c); Spacer(minLength: 0); countdown(c, t.date) }
                        .padding(.horizontal, 20).frame(height: stub)
                }
            } else {
                HStack(spacing: 0) {
                    details(c, t.date).padding(22)
                    VStack(spacing: 10) { date(c); countdown(c, t.date) }.frame(width: stub)
                }
                .frame(minHeight: 190)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.clear.overlay(alignment: compact ? .topTrailing : .trailing) {
                Image(systemName: e.eventIcon).font(.system(size: compact ? 120 : 180, weight: .bold)).foregroundStyle(c.opacity(0.1))
                    .rotationEffect(.degrees(-14)).offset(x: compact ? 20 : -24, y: compact ? -6 : 20)
            }
            .clipped().padding(compact ? .bottom : .trailing, stub)   // stays off the stub
            .accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [c.opacity(hover ? 0.34 : 0.24), c.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(Theme.tile)
        .clipShape(shape)
        .overlay(shape.stroke(c.opacity(hover ? 1 : 0.55), lineWidth: 1.5))
        .overlay(TearLine(stub: stub, below: compact).stroke(c.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 6])))
        .contentShape(shape)
        .onHover { h in withAnimation(.snappy) { hover = h } }
        .padding(1)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the event")
    }

    private func details(_ c: Color, _ now: Date) -> some View {
        let on = e.eventIsOn(now)
        return VStack(alignment: .leading, spacing: 8) {
            Kicker(text: on ? "Happening now" : first ? "Next up" : e.eventStart == nil ? "Coming up" : e.eventCountdown, color: on ? .jagGreen : c)
            Text(e.eventTitle.uppercased()).font(.jagDisplay(compact ? 22 : 28)).foregroundStyle(Color.jagTitle).neon(c, radius: 12)
                .lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if !e["team"].str.isEmpty { Tag(text: e["team"].str, color: RosterCard.accent(e["team"].str)) }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 4) {
                if !e.eventTimes.isEmpty { Label(e.eventTimes, systemImage: "clock") }
                if !e["location"].str.isEmpty { Label(e["location"].str, systemImage: "mappin.and.ellipse") }
            }
            .font(.jagBody(13.5)).foregroundStyle(Color.jagInk.opacity(0.85)).lineLimit(2).multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func date(_ c: Color) -> some View {
        let d = Dates.day(e["date"].str)
        return HStack(spacing: 10) {
            Text(d?.formatted(.dateTime.day()) ?? "").font(.jagDisplay(compact ? 38 : 46)).foregroundStyle(Color.jagTitle)
            VStack(alignment: .leading, spacing: 2) {
                Text((d?.formatted(.dateTime.month(.abbreviated)) ?? "").uppercased()).font(.jagKicker(14)).foregroundStyle(c)
                Text((d?.formatted(.dateTime.weekday(.abbreviated)) ?? "").uppercased()).font(.jagKicker(11)).foregroundStyle(Color.jagMute)
            }
        }
        .fixedSize()
        .accessibilityElement()
        .accessibilityLabel(d?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "")
    }

    /// Time to go, down to the minute. Just the days when the event has no start time.
    @ViewBuilder private func countdown(_ c: Color, _ now: Date) -> some View {
        if e.eventIsOn(now) {
            Text("NOW").font(.jagDisplay(20)).foregroundStyle(Color.jagGreen).neon(.jagGreen, radius: 8)
        } else if let start = e.eventStart, start > now {
            let m = Int((start.timeIntervalSince(now) / 60).rounded(.up))
            HStack(spacing: 10) {
                if m >= 1440 { part(m / 1440, "D") }
                part(m % 1440 / 60, "H")
                part(m % 60, "M")
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(c.opacity(0.14), in: Capsule())
            .fixedSize()
            .accessibilityElement()
            .accessibilityLabel("Starts in \(m / 1440) days, \(m % 1440 / 60) hours and \(m % 60) minutes")
        } else {
            Text(e.eventCountdown.uppercased()).font(.jagKicker(12)).foregroundStyle(c)
        }
    }

    private func part(_ n: Int, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text("\(n)").font(.jagNumber(20)).foregroundStyle(Color.jagTitle).monospacedDigit()
            Text(unit).font(.jagKicker(10)).foregroundStyle(Color.jagMute)
        }
    }
}

/// A ticket with a half-circle cut out at each end of the tear line. The stub is on the right, or below on a phone.
struct TicketShape: Shape {
    let stub: CGFloat
    let below: Bool
    func path(in r: CGRect) -> Path {
        let c: CGFloat = 20, n: CGFloat = 11
        let x = r.maxX - stub, y = r.maxY - stub
        var p = Path()
        p.move(to: CGPoint(x: r.minX + c, y: r.minY))
        if !below { p.addArc(center: CGPoint(x: x, y: r.minY), radius: n, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true) }
        p.addArc(center: CGPoint(x: r.maxX - c, y: r.minY + c), radius: c, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        if below { p.addArc(center: CGPoint(x: r.maxX, y: y), radius: n, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true) }
        p.addArc(center: CGPoint(x: r.maxX - c, y: r.maxY - c), radius: c, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        if !below { p.addArc(center: CGPoint(x: x, y: r.maxY), radius: n, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true) }
        p.addArc(center: CGPoint(x: r.minX + c, y: r.maxY - c), radius: c, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        if below { p.addArc(center: CGPoint(x: r.minX, y: y), radius: n, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true) }
        p.addArc(center: CGPoint(x: r.minX + c, y: r.minY + c), radius: c, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

private struct TearLine: Shape {
    let stub: CGFloat
    let below: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if below {
            p.move(to: CGPoint(x: r.minX + 18, y: r.maxY - stub)); p.addLine(to: CGPoint(x: r.maxX - 18, y: r.maxY - stub))
        } else {
            p.move(to: CGPoint(x: r.maxX - stub, y: r.minY + 18)); p.addLine(to: CGPoint(x: r.maxX - stub, y: r.maxY - 18))
        }
        return p
    }
}

// MARK: News & reminders

/// The newest stories and reminders: one big headline, and a picture button for each of the others.
struct HeadlinesSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var at: String?

    var body: some View {
        let items = Array((hub.list("news") + hub.list("reminders")).sorted { Self.posted($0) > Self.posted($1) }.prefix(6))
        let ids = items.map(\.path)
        HomeSection(title: "News & reminders", icon: "newspaper.fill", color: .jagCyan) {
            Button("All News") { nav.section = .news }.buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
            Button("All Reminders") { nav.section = .reminders }.buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
        } content: {
            if items.isEmpty { Text("Nothing posted yet.").font(.jagBody(14)).foregroundStyle(Color.jagMute) }
            HomeDeck(ids: ids, at: $at) { id in
                if let d = items.first(where: { $0.path == id }) {
                    Button { open(d) } label: { HeadlineCard(d: d) }.buttonStyle(RosterCardPress())
                }
            }
            if items.count > 1 {
                DeckRail(ids: ids, at: $at, name: { id in items.first { $0.path == id }?["title"].str ?? "" }) { id, on in
                    if let d = items.first(where: { $0.path == id }) { HeadlineThumb(d: d, on: on) }
                }
            }
        }
    }

    private func open(_ d: Doc) {
        if d.collection == "reminders" { nav.openReminder(d.path) } else { nav.openNews(d.path) }
    }

    /// A story's own date. A reminder's date is when it's due, so it goes by the day it was added.
    private static func posted(_ d: Doc) -> (String, Int) {
        let created = d["created"].int
        return (d.collection == "reminders" ? Dates.iso.string(from: Date(timeIntervalSince1970: Double(created) / 1000)) : d["date"].str, created)
    }

    static func color(_ d: Doc) -> Color { d.collection == "reminders" ? .jagGold : NewsView.color(d) }
    static func icon(_ d: Doc) -> String { d.collection == "reminders" ? "bell.fill" : "newspaper.fill" }
    static func photo(_ d: Doc) -> String { NewsView.photos(d).first ?? "" }
}

/// One story. The whole picture shows, in front of a blurred copy of itself, so a flyer's words aren't cut off.
private struct HeadlineCard: View {
    @Environment(\.isCompact) private var compact
    let d: Doc
    @State private var hover = false

    var body: some View {
        let c = HeadlinesSection.color(d)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Group {
            if compact {
                VStack(spacing: 0) {
                    picture(c).frame(height: 190)
                    words(c).padding(16).frame(maxHeight: .infinity, alignment: .topLeading)
                }
            } else {
                HStack(spacing: 0) {
                    words(c).padding(22)
                    picture(c).frame(width: 320)
                }
                .frame(height: 240)
            }
        }
        .background(LinearGradient(colors: [c.opacity(hover ? 0.28 : 0.18), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(Theme.tile)
        .clipShape(shape)
        .overlay(shape.stroke(c.opacity(hover ? 1 : 0.45), lineWidth: 1.5))
        .contentShape(shape)
        .onHover { h in withAnimation(.snappy) { hover = h } }
        .padding(1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func picture(_ c: Color) -> some View {
        let id = HeadlinesSection.photo(d)
        if id.isEmpty {
            ZStack {
                c.opacity(0.10).mask(fade)
                Image(systemName: HeadlinesSection.icon(d)).font(.system(size: 76, weight: .bold)).foregroundStyle(c.opacity(0.75)).neon(c, radius: 18)
            }
            .accessibilityHidden(true)
        } else {
            Color.clear
                .overlay { MediaImage(id: id).blur(radius: 24).opacity(0.5).mask(fade) }
                .overlay { MediaImage(id: id, contentMode: .fit) }
                .clipped()
                .accessibilityHidden(true)
        }
    }

    /// Blends the picture's background into the side with the words.
    private var fade: LinearGradient {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.4)],
                       startPoint: compact ? .bottom : .leading, endPoint: compact ? .top : .trailing)
    }

    private func words(_ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if d["pinned"].bool { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Color.jagGold) }
                Tag(text: d.collection == "reminders" ? "Reminder" : NewsView.category(d), color: c)
                Text(Dates.short(d["date"].str)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
            Text(d["title"].str).font(.jagBody(compact ? 20 : 25, weight: .bold)).foregroundStyle(Color.jagTitle)
                .lineLimit(3).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
            if !d["body"].str.isEmpty {
                Text(d["body"].str).font(.jagBody(13.5)).foregroundStyle(Color.jagInk.opacity(0.75)).lineLimit(compact ? 2 : 3).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Text(d.collection == "reminders" ? "Open the reminder" : "Read the story")
                Image(systemName: "arrow.right").offset(x: hover ? 4 : 0)
            }
            .font(.jagBody(13, weight: .bold)).foregroundStyle(c)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HeadlineThumb: View {
    let d: Doc
    let on: Bool
    var body: some View {
        let c = HeadlinesSection.color(d), id = HeadlinesSection.photo(d)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        c.opacity(0.12)
            .overlay {
                if id.isEmpty { Image(systemName: HeadlinesSection.icon(d)).font(.system(size: 20, weight: .bold)).foregroundStyle(c) } else { MediaImage(id: id) }
            }
            .frame(width: 64, height: 64)
            .clipShape(shape)
            .overlay(shape.stroke(on ? c : Theme.line, lineWidth: on ? 2.5 : 1))
            .glow(color: on ? c.opacity(0.5) : .clear, radius: 5)
            .opacity(on ? 1 : 0.6)
    }
}

// MARK: College deadlines

/// A dial for each deadline that fills up as the day gets closer. Picking one shows what it's for.
struct DeadlineDials: View {
    @EnvironmentObject var nav: Navigator
    let deadlines: [Doc]
    @State private var at: String?

    var body: some View {
        let picked = deadlines.first { $0.path == at } ?? deadlines[0]
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) { rows(of: 3, picked); rows(of: 2, picked) }
            details(picked)
        }
    }

    private func rows(of n: Int, _ picked: Doc) -> some View {
        VStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: deadlines.count, by: n)), id: \.self) { i in
                HStack(spacing: 8) {
                    ForEach(0..<n, id: \.self) { k in
                        if i + k < deadlines.count {
                            let r = deadlines[i + k]
                            Button { withAnimation(.snappy) { at = r.path } } label: { dial(r, on: r.path == picked.path) }
                                .buttonStyle(RosterCardPress())
                                .accessibilityLabel("\(r["title"].str), \(r.eventCountdown)")
                                .accessibilityAddTraits(r.path == picked.path ? .isSelected : [])
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 1)   // keeps the last row in line
                        }
                    }
                }
            }
        }
    }

    private func dial(_ r: Doc, on: Bool) -> some View {
        let c = ReminderTopic.color(r["cat"].str), n = days(r)
        return ZStack {
            Circle().stroke(c.opacity(0.18), lineWidth: 5)
            Circle().trim(from: 0, to: max(0.04, 1 - Double(min(n, 90)) / 90))   // starts to fill 90 days out
                .stroke(c, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(n == 0 ? "!" : "\(n)").font(.jagNumber(23)).foregroundStyle(Color.jagTitle).monospacedDigit()
                Text(n == 0 ? "TODAY" : n == 1 ? "DAY" : "DAYS").font(.jagKicker(8)).foregroundStyle(Color.jagMute)
            }
        }
        .frame(width: 64, height: 64)
        .background(c.opacity(on ? 0.22 : 0), in: Circle())
        .glow(color: on ? c.opacity(0.6) : .clear, radius: 8)
        .opacity(on ? 1 : 0.7)
        .padding(3)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func details(_ r: Doc) -> some View {
        let cat = r["cat"].str, c = ReminderTopic.color(cat)
        return Button { nav.openReminder(r.path) } label: {
            HStack(spacing: 10) {
                Image(systemName: ReminderTopic.icon(cat)).font(.system(size: 17, weight: .bold)).foregroundStyle(c).frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r["title"].str).font(.jagBody(13, weight: .bold)).foregroundStyle(Color.jagTitle).lineLimit(4)
                    Text("\(Dates.short(r["date"].str)) · \(ReminderTopic.short(cat))").font(.jagBody(11.5)).foregroundStyle(Color.jagMute).lineLimit(2)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(c)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(c.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.opacity(0.4)))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(RosterCardPress())
        .accessibilityHint("Opens the reminder")
    }

    private func days(_ r: Doc) -> Int {
        guard let d = Dates.day(r["date"].str), let t = Dates.day(Dates.today) else { return 0 }
        return max(0, Calendar.current.dateComponents([.day], from: t, to: d).day ?? 0)
    }
}
