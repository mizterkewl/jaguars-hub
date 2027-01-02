import SwiftUI

/// Opens one event's own page from the schedule (pushed onto the page's navigation stack).
struct EventRef: Hashable { let path: String }

/// Readable on top of an event's own bright color.
private let onEventColor = Color(hex: 0x07080C)

/// Schedule: a countdown to the next event, a month to tap through, and a section each for games, practices and other
/// events. A section shows a few events at a time and turns pages in place, so the page stays short in a busy season.
struct ScheduleView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact
    @State private var showPast = false
    @State private var team = "All"
    /// The section on show on a phone. Until one is tapped, it is the next event's.
    @State private var tab: EventGroup?
    /// The day tapped on the calendar, "yyyy-MM-dd".
    @State private var day: String?
    @State private var adding: NewEvent?
    @State private var editing: Doc?
    @State private var deleting: Doc?
    @State private var width: CGFloat = 0

    static let types = ["Practice", "Game", "Tournament", "Scrimmage", "Team event", Join.eventType]
    /// Events without another team.
    static let noOpponent = ["Practice", "Team event", Join.eventType]

    struct NewEvent: Identifiable { let id = UUID(); var type = "Practice"; var date = Dates.today }

    /// Every event with a date, soonest first.
    static func events(_ hub: HubStore) -> [Doc] {
        hub.list("schedule").filter { $0.key != "_meta" && Dates.day($0["date"].str) != nil }
            .sorted { ($0["date"].str, $0["start"].str) < ($1["date"].str, $1["start"].str) }
    }

    var body: some View {
        let all = Self.events(hub)
        let teams = hub.teams(of: hub.players).filter { t in all.contains { HubStore.teamKey($0["team"].str) == HubStore.teamKey(t) } }
        // A team whose last event was deleted has no button any more, so it doesn't count.
        let team = teams.contains(self.team) ? self.team : "All"
        let shown = all.filter { team == "All" || HubStore.teamKey($0["team"].str) == HubStore.teamKey(team) }
        let upcoming = shown.filter { !$0.eventIsOver() }, past = Array(shown.filter { $0.eventIsOver() }.reversed())
        let items = showPast ? past : upcoming

        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 14 : 18) {
                    if let next = all.first(where: { !$0.eventIsOver() }) {
                        NavigationLink(value: EventRef(path: next.path)) { NextEventCard(e: next) }
                            .buttonStyle(RosterCardPress())
                            .contextMenu { menu(next) }
                    }
                    let calendar = EventCalendar(events: shown, day: $day, month: showPast ? Self.openingMonth(past, upcoming) : Self.openingMonth(upcoming, past),
                                                 add: { adding = NewEvent(date: $0) }, menu: { menu($0) })
                    if compact {
                        controls(upcoming: upcoming.count, past: past.count, teams: teams, team: team)
                        let tab = self.tab ?? items.first?.eventGroup ?? .practices
                        tabs(items, tab)
                        section(tab, items, rows: 3, team: team)
                        calendar.id("calendar")
                    } else {
                        controls(upcoming: upcoming.count, past: past.count, teams: teams, team: team)
                        HStack(alignment: .top, spacing: 18) {
                            calendar.frame(width: width < 800 ? 290 : 340)   // leaves the cards room in a small window
                            section(.practices, items, rows: 4, team: team)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .top, spacing: 18) {
                            section(.games, items, rows: 3, team: team)
                            section(.other, items, rows: 3, team: team)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .pagePadding()
                .fitScreenWidth()
            }
            .onChange(of: day) { d in
                // On a phone the day's events open under the calendar, which can be below the edge of the screen.
                guard compact, d != nil else { return }
                withAnimation(.snappy) { scroll.scrollTo("calendar", anchor: .bottom) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationDestination(for: EventRef.self) { EventPage(path: $0.path).compactWhenNarrow() }
        .clearTitleWhenScrolled()
        .jagPage("Schedule", "\(upcoming.count) coming up")
        .toolbar {
            Button { adding = NewEvent(date: day ?? Dates.today) } label: { Label("Add Event", systemImage: "plus") }
                .keyboardShortcut("n").coachOnly()
        }
        .sheet(item: $adding) { EventEditor(doc: nil, type: $0.type, date: $0.date) }
        .sheet(item: $editing) { EventEditor(doc: $0) }
        .confirmDelete("this event", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }

    func section(_ g: EventGroup, _ items: [Doc], rows: Int, team: String) -> some View {
        EventSection(group: g, events: items.filter { $0.eventGroup == g }, rows: rows, past: showPast,
                     add: { adding = NewEvent(type: g.newType) }, menu: { menu($0) })
            .id("\(g.id) \(showPast) \(team)")   // a new list starts on its first page
            .transition(.opacity)
    }

    // MARK: Controls

    /// Upcoming or Past for every section, and the teams once more than one has events.
    func controls(upcoming: Int, past: Int, teams: [String], team: String) -> some View {
        AdaptiveStack(spacing: 12, rowAlignment: .center) {
            HStack(spacing: 4) {
                pill("Upcoming", upcoming, on: !showPast) { showPast = false }
                pill("Past", past, on: showPast) { showPast = true }
            }
            .padding(4)
            .background(Theme.wash(0.06), in: Capsule())
            .overlay(Capsule().stroke(Theme.line))
            .frame(maxWidth: compact ? .infinity : 340)
            if teams.count > 1 {
                FlowRow(spacing: 8) {
                    ForEach(["All"] + teams, id: \.self) { t in chip(t == "All" ? "All teams" : t, on: team == t) { self.team = t } }
                }
            }
        }
    }

    func pill(_ title: String, _ count: Int, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            HStack(spacing: 7) {
                Text(title).font(.jagBody(13.5, weight: .semibold))
                Text("\(count)").font(.jagBody(11.5, weight: .bold)).opacity(0.8)
            }
            .foregroundStyle(on ? Color.white : Color.jagInk)
            .frame(maxWidth: .infinity, minHeight: Platform.isMac ? 30 : 36)
            .background {
                if on {
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0xC9146C), Color(hex: 0x8A1C9C)], startPoint: .leading, endPoint: .trailing))
                        .glow(color: Color.jagPink.opacity(0.5), radius: 8)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Label(title, systemImage: "flag.fill").font(.jagBody(12.5, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(on ? onEventColor : Color.jagBlue)
                .background(on ? Color.jagBlue : Color.jagBlue.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(on ? Color.clear : Color.jagBlue.opacity(0.4)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// On a phone the three sections share one spot, picked here.
    func tabs(_ items: [Doc], _ current: EventGroup) -> some View {
        HStack(spacing: 8) {
            ForEach(EventGroup.allCases) { g in
                let on = g == current, n = items.filter { $0.eventGroup == g }.count
                Button { withAnimation(.snappy) { tab = g } } label: {
                    VStack(spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: g.icon).font(.system(size: 15, weight: .bold))
                            Text("\(n)").font(.jagNumber(19))
                        }
                        Text(g.title).font(.jagBody(12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? onEventColor : g.color)
                    .frame(maxWidth: .infinity).padding(.vertical, 9).padding(.horizontal, 4)
                    .background(on ? g.color : g.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(g.color.opacity(on ? 0 : 0.4)))
                    .glow(color: on ? g.color.opacity(0.5) : .clear, radius: 8)
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(RosterCardPress())
                .accessibilityLabel("\(g.title), \(n)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    static func firstOfMonth(_ date: Date) -> Date {
        let c = Calendar(identifier: .gregorian)
        return c.date(from: c.dateComponents([.year, .month], from: date)) ?? date
    }
    /// The month the calendar opens on: the first event's in the list on show, else in the other list, else this month.
    static func openingMonth(_ shown: [Doc], _ other: [Doc]) -> Date {
        firstOfMonth((shown.first ?? other.first).flatMap { Dates.day($0["date"].str) } ?? Date())
    }

    /// The coach's shortcuts on an event.
    @ViewBuilder func menu(_ e: Doc) -> some View {
        if hub.role.isCoach {
            Button("Edit…") { editing = e }
            if e.eventGroup == .games { Button("Start Box Score") { Self.startBox(e, hub, nav) } }
            Divider()
            Button("Delete", role: .destructive) { deleting = e }
        }
    }

    static func startBox(_ e: Doc, _ hub: HubStore, _ nav: Navigator) {
        let id = hub.add("games", ["date": e["date"], "ctx": "Jaguars", "label": e["team"], "opp": .string(e["opp"].str.isEmpty ? "TBA" : e["opp"].str),
                                   "kind": .string(e["type"].str == "Scrimmage" ? "Scrimmage" : "Tournament"),
                                   "site": .string(e["site"].str.isEmpty ? "Home" : e["site"].str), "event": e["type"].str == "Tournament" ? e["name"] : "", "us": 0, "them": 0, "box": [:]])
        nav.openGame("games/" + id)
    }
}

/// Finished box scores that belong to an event: same day, same team, and the same opponent when the event names one.
@MainActor func eventResults(_ e: Doc, _ hub: HubStore) -> [Doc] {
    guard e.eventGroup == .games else { return [] }
    let team = HubStore.teamKey(e["team"].str), opp = e["opp"].str.trimmingCharacters(in: .whitespaces)
    return hub.list("games").filter { g in
        let label = HubStore.teamKey(g["label"].str)
        return g["date"].str == e["date"].str && g["ctx"].str != "High school" && !g["live"].bool
            && (g["us"].int > 0 || g["them"].int > 0)
            && (team.isEmpty || label.isEmpty || team == label)
            && (opp.isEmpty || g["opp"].str.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(opp) == .orderedSame)
    }
}

/// "W 62–55", green for a win.
struct ResultTag: View {
    let game: Doc
    var size: CGFloat = 17
    var body: some View {
        let us = game["us"].int, them = game["them"].int
        Text("\(us > them ? "W" : us < them ? "L" : "T") \(us)–\(them)").font(.jagNumber(size))
            .foregroundStyle(us > them ? Color.jagGreen : us < them ? Color.jagPink : Color.jagMute).fixedSize()
    }
}

// MARK: Cards

/// "FEB 20 SAT" in the event's color.
struct EventDateBadge: View {
    let date: String
    let color: Color
    var scale: CGFloat = 1
    var body: some View {
        let d = Dates.day(date)
        VStack(spacing: 1) {
            Text((d?.formatted(.dateTime.month(.abbreviated)) ?? "").uppercased()).font(.jagKicker(10 * scale)).foregroundStyle(color)
            Text(d?.formatted(.dateTime.day()) ?? "").font(.jagDisplay(22 * scale)).foregroundStyle(Color.jagTitle)
            Text((d?.formatted(.dateTime.weekday(.abbreviated)) ?? "").uppercased()).font(.jagKicker(8.5 * scale)).foregroundStyle(Color.jagMute)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(width: 58 * scale, height: 66 * scale)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14 * scale))
        .overlay(RoundedRectangle(cornerRadius: 14 * scale).stroke(color.opacity(0.5)))
        .glow(color: color.opacity(0.35), radius: 8)
        .accessibilityElement()
        .accessibilityLabel(d?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "")
    }
}

/// Time and place, each with its icon.
private struct EventFacts: View {
    let e: Doc
    var size: CGFloat = 12.5
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !e.eventTimes.isEmpty { Label(e.eventTimes, systemImage: "clock") }
            if !e["location"].str.isEmpty { Label(e["location"].str, systemImage: "mappin.and.ellipse") }
        }
        .font(.jagBody(size)).foregroundStyle(Color.jagMute).lineLimit(2).multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One section of the schedule: its name, how many events it has, and a few of them at a time.
struct EventSection<Actions: View>: View {
    @Environment(\.isCompact) private var compact
    let group: EventGroup
    let events: [Doc]
    /// How many events fit on one page of the section.
    let rows: Int
    let past: Bool
    let add: () -> Void
    @ViewBuilder let menu: (Doc) -> Actions
    @State private var page = 0
    @State private var forward = true

    var body: some View {
        let pages = max(1, (events.count + rows - 1) / rows)
        let page = min(page, pages - 1)   // the last page can go away when an event is deleted
        let first = page * rows
        let on = Array(events.dropFirst(first).prefix(rows))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: group.icon).font(.system(size: 16, weight: .bold)).foregroundStyle(group.color).neon(group.color, radius: 7)
                Text(group.title.uppercased()).font(.jagDisplay(compact ? 16 : 17)).foregroundStyle(Color.jagTitle)
                    .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button(action: add) { Label("Add", systemImage: "plus") }
                    .buttonStyle(.jag(group.color, prominent: false, compact: true)).fixedSize()
                    .accessibilityLabel("Add to \(group.title)").coachOnly()
                Text("\(events.count)").font(.jagNumber(20)).foregroundStyle(group.color)
                    .accessibilityLabel("\(events.count) \(past ? "past" : "upcoming")")
            }
            if events.isEmpty {
                VStack(spacing: 3) {
                    Text(past ? "None yet" : "None scheduled yet").font(.jagBody(14, weight: .bold)).foregroundStyle(Color.jagTitle)
                    Text("\(group.what) \(past ? "move here when they're over." : "will show here.")")
                        .font(.jagBody(12.5)).foregroundStyle(Color.jagMute).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 8) {
                    ForEach(on) { e in
                        NavigationLink(value: EventRef(path: e.path)) { EventCard(e: e) }
                            .buttonStyle(RosterCardPress())
                            .contextMenu { menu(e) }
                    }
                    // A short last page keeps the height of a full one, so the arrows don't move.
                    if pages > 1 { ForEach(on.count..<rows, id: \.self) { _ in Color.clear.frame(height: EventCard.height) } }
                }
                .id(page)
                .transition(.push(from: forward ? .trailing : .leading))
                .clippedWithRoom()
            }
            if pages > 1 {
                HStack(spacing: 8) {
                    Text("\(first + 1)–\(first + on.count) of \(events.count)").font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagMute)
                    Spacer(minLength: 4)
                    arrow("chevron.left", "Earlier \(group.title.lowercased())", to: page - 1, in: pages)
                    arrow("chevron.right", "More \(group.title.lowercased())", to: page + 1, in: pages)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .jagCard(padding: compact ? 14 : 16, radius: 22, accent: group.color)
    }

    private func arrow(_ icon: String, _ label: String, to target: Int, in pages: Int) -> some View {
        let works = (0..<pages).contains(target)
        return Button {
            forward = target > page
            withAnimation(.snappy) { page = target }
        } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(works ? group.color : Color.jagMute)
                .frame(width: compact ? 44 : 34, height: compact ? 36 : 28)
                .background(works ? group.color.opacity(0.14) : Theme.wash(0.04), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(RosterCardPress()).disabled(!works).opacity(works ? 1 : 0.5)
        .help(label).accessibilityLabel(label)
    }
}

/// One event in a section: the date, what it is, and when and where.
struct EventCard: View {
    @EnvironmentObject var hub: HubStore
    let e: Doc
    @State private var hover = false
    static let height: CGFloat = 74

    var body: some View {
        let c = e.eventColor
        let results = eventResults(e, hub)
        HStack(spacing: 12) {
            EventDateBadge(date: e["date"].str, color: c, scale: 0.84)
            VStack(alignment: .leading, spacing: 3) {
                // The team goes in front of the title, which leaves a long opponent's name the whole width.
                (Text(e["team"].str.isEmpty ? "" : e["team"].str + " ").foregroundColor(RosterCard.accent(e["team"].str))
                    + Text(e.eventTitle).foregroundColor(.jagTitle))
                    .font(.jagBody(14.5, weight: .bold)).lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !e.eventTimes.isEmpty {
                    Text(e.eventTimes).font(.jagBody(12.5)).foregroundStyle(Color.jagInk.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.85)
                }
                // Just the name of the place. The whole address is on the event's page.
                if let place = e["location"].str.split(separator: ",").first {
                    Text(place.trimmingCharacters(in: .whitespaces)).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
                }
            }
            .padding(.vertical, 8)
            Spacer(minLength: 2)
            if results.count == 1 {
                ResultTag(game: results[0])
            } else if e.eventIsOn() {
                Text("NOW").font(.jagKicker(10)).foregroundStyle(Color.jagGreen).neon(.jagGreen, radius: 6)
            }
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(hover ? c : Color.jagMute)
                .offset(x: hover ? 3 : 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .leading)
        .background(hover ? c.opacity(0.12) : Theme.wash(0.04), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(hover ? c : Theme.line, lineWidth: hover ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the event")
    }
}

/// The banner at the top: what's next and how long until it starts.
struct NextEventCard: View {
    @Environment(\.isCompact) private var compact
    let e: Doc
    @State private var hover = false

    var body: some View {
        let c = e.eventColor
        TimelineView(.everyMinute) { t in
            let on = e.eventIsOn(t.date)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: compact ? 14 : 22) {
                    EventDateBadge(date: e["date"].str, color: c, scale: compact ? 1.15 : 1.5)
                    VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                        HStack(spacing: 7) {
                            if on { Circle().fill(Color.jagGreen).frame(width: 8, height: 8).neon(.jagGreen, radius: 6) }
                            Kicker(text: on ? "Happening now" : "Next up", color: on ? .jagGreen : c)
                        }
                        Text([e["team"].str, e.eventTitle].filter { !$0.isEmpty }.joined(separator: " ").uppercased())
                            .font(.jagDisplay(compact ? 20 : 28)).foregroundStyle(Color.jagTitle).neon(c, radius: 12)
                            .lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        EventFacts(e: e, size: compact ? 13 : 14.5)
                    }
                    Spacer(minLength: 0)
                    if !compact { countdown(t.date, c, on: on) }
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(c).offset(x: hover ? 4 : 0)
                }
                if compact { countdown(t.date, c, on: on) }
            }
        }
        .padding(compact ? 16 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            Image(systemName: e.eventIcon).font(.system(size: compact ? 120 : 170, weight: .bold)).foregroundStyle(c.opacity(0.06))
                .rotationEffect(.degrees(-12)).offset(x: 24, y: 30).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [c.opacity(hover ? 0.26 : 0.18), Color.jagPink.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(c.opacity(hover ? 0.9 : 0.45), lineWidth: hover ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 26))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the event")
    }

    /// Days, hours and minutes to go. Just the days when the event has no start time.
    @ViewBuilder func countdown(_ now: Date, _ c: Color, on: Bool) -> some View {
        if on {
            EmptyView()
        } else if let start = e.eventStart, start > now {
            let m = Int((start.timeIntervalSince(now) / 60).rounded(.up))
            HStack(spacing: 8) {
                if m >= 1440 { block(m / 1440, "day", c) }
                block(m % 1440 / 60, "hour", c)
                block(m % 60, "min", c)
            }
            .accessibilityElement()
            .accessibilityLabel("Starts in \(m / 1440) days, \(m % 1440 / 60) hours and \(m % 60) minutes")
        } else {
            Text(e.eventCountdown.uppercased()).font(.jagDisplay(22)).foregroundStyle(c)
        }
    }

    func block(_ n: Int, _ unit: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.jagNumber(compact ? 28 : 34)).foregroundStyle(Color.jagTitle).monospacedDigit()
            Text((n == 1 || unit == "min" ? unit : unit + "s").uppercased()).font(.jagKicker(9)).tracking(1).foregroundStyle(Color.jagMute)
        }
        .frame(minWidth: compact ? nil : 62, maxWidth: compact ? .infinity : nil)
        .padding(.vertical, 8)
        .background(c.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(c.opacity(0.3)))
    }
}

// MARK: Calendar

/// A month at a time. Days with events light up in the event's color; tapping one opens its events underneath.
struct EventCalendar<Actions: View>: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    let events: [Doc]
    @Binding var day: String?
    /// The month to open on. It follows the schedule, which can still be loading when the page opens.
    let opening: Date
    /// The month the reader went to, if any.
    @State private var turned: Date?
    let add: (String) -> Void
    let menu: (Doc) -> Actions
    @State private var forward = true

    init(events: [Doc], day: Binding<String?>, month: Date, add: @escaping (String) -> Void, @ViewBuilder menu: @escaping (Doc) -> Actions) {
        self.events = events
        _day = day
        opening = month
        self.add = add
        self.menu = menu
    }

    /// The first of the month on show.
    private var month: Date { turned ?? opening }

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = Calendar.current.firstWeekday
        return c
    }

    var body: some View {
        let byDay = Dictionary(grouping: events) { String($0["date"].str.prefix(10)) }
        VStack(alignment: .leading, spacing: 12) {
            header
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(Array(weekdays.enumerated()), id: \.offset) { _, w in
                        Text(w).font(.jagKicker(9)).foregroundStyle(Color.jagMute).frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                VStack(spacing: 4) {
                    ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                        HStack(spacing: 4) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, d in
                                if let d { cell(d, byDay[Dates.iso.string(from: d)] ?? []) } else { Color.clear.frame(maxWidth: .infinity).frame(height: cellHeight) }
                            }
                        }
                    }
                }
                .id(month)
                .transition(.push(from: forward ? .trailing : .leading))
            }
            .clippedWithRoom()
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { g in
                guard abs(g.translation.width) > 2 * abs(g.translation.height) else { return }
                move(g.translation.width < 0 ? 1 : -1)
            })
            HStack(spacing: 14) {
                ForEach(EventGroup.allCases) { g in
                    HStack(spacing: 5) {
                        Circle().fill(g.color).frame(width: 7, height: 7)
                        Text(g == .other ? "Other" : g.title).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                    }
                }
            }
            .accessibilityHidden(true)
            if let day { opened(day, byDay[day] ?? []) } else {
                Text("\(Platform.isMac ? "Click" : "Tap") a day to see what's on").font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .jagCard(padding: compact ? 14 : 16, radius: 22)
    }

    private let cellHeight: CGFloat = 44

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Text(month.formatted(.dateTime.month(.wide).year()).uppercased()).font(.jagDisplay(compact ? 17 : 15)).foregroundStyle(Color.jagTitle)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if !cal.isDate(month, equalTo: Date(), toGranularity: .month) {
                Button("Today") { show(Date()) }.buttonStyle(.jag(.jagPink, prominent: false, compact: true)).fixedSize()
            }
            arrow("chevron.left", "Previous month", -1)
            arrow("chevron.right", "Next month", 1)
        }
    }

    private func arrow(_ icon: String, _ label: String, _ step: Int) -> some View {
        Button { move(step) } label: {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.jagPink)
                .frame(width: compact ? 38 : 30, height: compact ? 38 : 30)
                .background(Color.jagPink.opacity(0.12), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(RosterCardPress())
        .help(label).accessibilityLabel(label)
    }

    private func move(_ step: Int) {
        guard let m = cal.date(byAdding: .month, value: step, to: month) else { return }
        show(m)
    }
    private func show(_ date: Date) {
        let m = ScheduleView.firstOfMonth(date)
        guard m != month else { return }
        forward = m > month
        withAnimation(.snappy) { turned = m; day = nil }
    }

    // MARK: Days

    private var weekdays: [String] {
        let s = cal.veryShortWeekdaySymbols, f = cal.firstWeekday - 1
        return Array(s[f...] + s[..<f])
    }
    /// The month in rows of seven, with gaps before the 1st and after the last day.
    private var weeks: [[Date?]] {
        let n = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (cal.component(.weekday, from: month) - cal.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: lead) + (0..<n).map { cal.date(byAdding: .day, value: $0, to: month) }
        while days.count % 7 != 0 { days.append(nil) }
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<$0 + 7]) }
    }

    private func cell(_ d: Date, _ on: [Doc]) -> some View {
        let key = Dates.iso.string(from: d)
        let picked = day == key, today = key == Dates.today
        let c = on.first?.eventColor ?? .jagPink
        let over = key < Dates.today
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { withAnimation(.snappy) { day = picked ? nil : key; turned = month } } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: d))").font(.jagBody(14, weight: on.isEmpty ? .regular : .bold))
                    .foregroundStyle(picked ? onEventColor : on.isEmpty ? Color.jagMute : Color.jagTitle)
                if !on.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(on.prefix(3)) { Circle().fill(picked ? onEventColor : $0.eventColor).frame(width: 5, height: 5) }
                    }
                }
            }
            .frame(maxWidth: .infinity).frame(height: cellHeight)
            .background(picked ? c : on.isEmpty ? Color.clear : c.opacity(over ? 0.07 : 0.16), in: shape)
            .overlay(shape.strokeBorder(today ? Color.jagPink : picked || on.isEmpty ? Color.clear : c.opacity(over ? 0.2 : 0.5), lineWidth: today ? 2 : 1))
            .glow(color: picked ? c.opacity(0.6) : .clear, radius: 8)
            .contentShape(shape)
        }
        .buttonStyle(RosterCardPress())
        .accessibilityLabel([d.formatted(.dateTime.weekday(.wide).month(.wide).day()), today ? "today" : "",
                             on.isEmpty ? "nothing scheduled" : on.map(\.eventTitle).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    /// What's on the tapped day.
    private func opened(_ key: String, _ on: [Doc]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text(Dates.day(key)?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "").font(.jagBody(13.5, weight: .bold)).foregroundStyle(Color.jagTitle)
                Spacer(minLength: 4)
                Button { withAnimation(.snappy) { day = nil } } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.jagMute)
                }
                .buttonStyle(.plain).accessibilityLabel("Close this day")
            }
            if on.isEmpty { Text("Nothing scheduled.").font(.jagBody(13)).foregroundStyle(Color.jagMute) }
            ForEach(on) { e in
                NavigationLink(value: EventRef(path: e.path)) { row(e) }.buttonStyle(RosterCardPress()).contextMenu { menu(e) }
            }
            Button { add(key) } label: { Label("Add an event this day", systemImage: "plus") }
                .buttonStyle(.jag(.jagGreen, prominent: false, compact: true)).coachOnly()
        }
        .transition(.opacity)
    }

    private func row(_ e: Doc) -> some View {
        HStack(spacing: 10) {
            Image(systemName: e.eventIcon).font(.system(size: 14, weight: .bold)).foregroundStyle(e.eventColor)
                .frame(width: 34, height: 34).background(e.eventColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text([e["team"].str, e.eventTitle].filter { !$0.isEmpty }.joined(separator: " ")).font(.jagBody(13.5, weight: .semibold))
                    .foregroundStyle(Color.jagInk).lineLimit(2).multilineTextAlignment(.leading)
                if !e.eventTimes.isEmpty { Text(e.eventTimes).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.jagMute)
        }
        .padding(8)
        .background(e.eventColor.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(e.eventColor.opacity(0.35)))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: One event

/// An event's own page: when and where, things to do with it, and the events before and after.
struct EventPage: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact
    @Environment(\.dismiss) private var dismiss
    /// Changes as the reader steps through the schedule.
    @State var path: String
    @State private var editing: Doc?
    @State private var deleting = false

    var body: some View {
        let e = hub.doc(path)
        ScrollView {
            if let e {
                VStack(alignment: .leading, spacing: 18) {
                    hero(e)
                    let results = eventResults(e, hub)
                    if !results.isEmpty { scores(results) }
                    facts(e)
                    if !e["notes"].str.isEmpty { notes(e) }
                    if e.eventType == Join.eventType { joinButton }
                    neighbors(e)
                }
                .id(path)
                .transition(.opacity)
                .pagePadding()
                .fitScreenWidth()
            } else {
                EmptyState(icon: "calendar.badge.exclamationmark", title: "Event not found", message: "This event may have been deleted.")
                    .frame(height: 400)
            }
        }
        .clearTitleWhenScrolled()
        .jagPage(e?.eventType ?? "Event")
        .toolbar {
            if let e {
                Button { editing = e } label: { Label("Edit Event", systemImage: "pencil") }.coachOnly()
                Button { deleting = true } label: { Label("Delete Event", systemImage: "trash") }.coachOnly()
            }
        }
        .sheet(item: $editing) { EventEditor(doc: $0) }
        .confirmDelete("this event", isPresented: $deleting) { hub.delete(path); dismiss() }
    }

    func hero(_ e: Doc) -> some View {
        let c = e.eventColor
        return VStack(alignment: .leading, spacing: 18) {
            let title = Text(e.eventTitle.uppercased()).font(.jagDisplay(compact ? 24 : 34)).foregroundStyle(Color.jagTitle).neon(c, radius: 14)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            HStack(spacing: compact ? 16 : 24) {
                EventDateBadge(date: e["date"].str, color: c, scale: compact ? 1.3 : 1.7)
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(text: e.eventIsOn() ? "Happening now" : e.eventIsOver() && e["date"].str == Dates.today ? "Finished today" : e.eventCountdown,
                           color: e.eventIsOn() ? .jagGreen : c)
                    if !compact { title }
                    FlowRow(spacing: 8) {
                        if !e["team"].str.isEmpty { Tag(text: e["team"].str, color: RosterCard.accent(e["team"].str)) }
                        if !e["opp"].str.isEmpty && !e["site"].str.isEmpty { Tag(text: e["site"].str, color: .jagGold) }
                    }
                }
                Spacer(minLength: 0)
            }
            if compact { title }   // beside the date there's too little room for a long word
            FlowRow(spacing: 10) {
                if !e.eventIsOver() { AddToCalendarButton(event: e) }
                if let map = e.eventMap {
                    Link(destination: map) { EventAction(title: "Find on Map", icon: "map") }.buttonStyle(.jag)
                }
                ShareLink(item: e.eventShareText) { EventAction(title: "Share", icon: "square.and.arrow.up") }.buttonStyle(.jag)
                if e.eventGroup == .games {
                    Button { ScheduleView.startBox(e, hub, nav) } label: { EventAction(title: "Start Box Score", icon: "sportscourt") }
                        .buttonStyle(.jag).coachOnly()
                }
            }
        }
        .padding(compact ? 18 : 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            Image(systemName: e.eventIcon).font(.system(size: compact ? 130 : 200, weight: .bold)).foregroundStyle(c.opacity(0.07))
                .rotationEffect(.degrees(-12)).offset(x: 20, y: -6).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [c.opacity(0.20), Color.jagPink.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(c.opacity(0.4)))
    }

    /// Only what the coach has filled in. The coach also sees when the place is still missing.
    func facts(_ e: Doc) -> some View {
        let place = e["location"].str
        let items: [(String, String, String, Color)] = [
            ("Date", Dates.day(e["date"].str)?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "", "calendar", .jagPink),
            ("Time", e.eventTimes, "clock.fill", .jagCyan),
            ("Length", e.eventLength, "hourglass", .jagBlue),
            ("Place", place.isEmpty && hub.role.isCoach ? "Not added yet" : place, "mappin.and.ellipse", .jagGold),
            ("Team", e["team"].str, "person.3.fill", .jagGreen),
            ("Opponent", e["opp"].str, "flag.fill", .jagPurple),
        ].filter { !$0.1.isEmpty }
        let columns = compact ? 2 : items.count <= 4 ? items.count : 3
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
            ForEach(items, id: \.0) { label, value, icon, c in
                VStack(alignment: .leading, spacing: 6) {
                    Label(label.uppercased(), systemImage: icon).font(.jagKicker(9.5)).foregroundStyle(c)
                    Text(value).font(.jagBody(compact ? 15 : 16.5, weight: .bold)).foregroundStyle(Color.jagTitle)
                        .lineLimit(3).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
                .background(c.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(c.opacity(0.3)))
                .accessibilityElement(children: .combine)
            }
        }
    }

    func notes(_ e: Doc) -> some View {
        Card(title: "Notes", icon: "text.alignleft") {
            Text(e["notes"].str).font(.jagBody(15)).foregroundStyle(Color.jagInk).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    func scores(_ games: [Doc]) -> some View {
        Card(title: games.count == 1 ? "Final score" : "Final scores", icon: "sportscourt.fill") {
            ForEach(games) { g in
                Button { nav.openGame(g.path) } label: {
                    HStack(spacing: 12) {
                        ResultTag(game: g, size: 26)
                        Text("vs \(g["opp"].str)").font(.jagBody(15, weight: .semibold)).foregroundStyle(Color.jagInk).lineLimit(1)
                        Spacer(minLength: 4)
                        Text("Box score").font(.jagBody(12.5, weight: .semibold)).foregroundStyle(Color.jagCyan)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.jagCyan)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RosterCardPress())
            }
        }
    }

    var joinButton: some View {
        Button { nav.section = .join } label: { Label("Register for tryouts", systemImage: Section.join.icon) }
            .buttonStyle(.jag(.jagPink))
    }

    /// The events before and after this one, to step through the schedule without going back.
    @ViewBuilder func neighbors(_ e: Doc) -> some View {
        let all = ScheduleView.events(hub)
        if let i = all.firstIndex(where: { $0.path == e.path }), all.count > 1 {
            HStack(spacing: 12) {
                if i > 0 { neighbor(all[i - 1], next: false) }
                if i < all.count - 1 { neighbor(all[i + 1], next: true) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    func neighbor(_ e: Doc, next: Bool) -> some View {
        Button { withAnimation(.snappy) { path = e.path } } label: {
            HStack(spacing: 10) {
                if !next { Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold)).foregroundStyle(e.eventColor) }
                VStack(alignment: next ? .trailing : .leading, spacing: 4) {
                    Kicker(text: next ? "Next" : "Previous", color: e.eventColor)
                    Text(e.eventTitle).font(.jagBody(14, weight: .bold)).foregroundStyle(Color.jagTitle).lineLimit(2)
                        .multilineTextAlignment(next ? .trailing : .leading)
                    Text(Dates.day(e["date"].str)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? "")
                        .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                .frame(maxWidth: .infinity, alignment: next ? .trailing : .leading)
                if next { Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(e.eventColor) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(RosterCardPress())
    }
}
