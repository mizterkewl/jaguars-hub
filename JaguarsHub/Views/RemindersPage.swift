import SwiftUI

/// Readable on top of a topic's own bright color.
private let onBright = Color(hex: 0x07080C)

/// What a reminder is about. Saved by name in the record's "cat".
enum ReminderTopic {
    static let all = ["College applications", "Financial aid", "Testing (SAT/ACT)", "Jaguars", "Other"]

    /// A topic the app doesn't know counts as "Other".
    static func of(_ r: Doc) -> String { all.contains(r["cat"].str) ? r["cat"].str : "Other" }

    static func color(_ cat: String) -> Color {
        switch cat {
        case "College applications": .jagCyan
        case "Financial aid": .jagGreen
        case "Testing (SAT/ACT)": .jagBlue
        case "Jaguars": .jagPink
        default: .jagGold
        }
    }
    static func icon(_ cat: String) -> String {
        switch cat {
        case "College applications": "graduationcap.fill"
        case "Financial aid": "dollarsign.circle.fill"
        case "Testing (SAT/ACT)": "pencil.and.list.clipboard"
        case "Jaguars": "basketball.fill"
        default: "bell.fill"
        }
    }
    static func short(_ cat: String) -> String {
        switch cat {
        case "College applications": "College"
        case "Testing (SAT/ACT)": "SAT / ACT"
        default: cat
        }
    }
}

/// How soon a reminder is due. Each is one section of the page.
enum ReminderTime: String, CaseIterable, Identifiable {
    case crunch, deck, later, past
    var id: String { rawValue }

    init(_ r: Doc) {
        guard let n = r.reminderDays, n >= 0 else { self = .past; return }
        self = n <= 7 ? .crunch : n <= 30 ? .deck : .later
    }

    var title: String {
        switch self {
        case .crunch: "Crunch Time"
        case .deck: "On Deck"
        case .later: "Later On"
        case .past: "Past"
        }
    }
    var detail: String {
        switch self {
        case .crunch: "Due within 7 days"
        case .deck: "Due in 8 to 30 days"
        case .later: "More than 30 days away"
        case .past: "These dates have passed"
        }
    }
    /// For the small tabs on a phone.
    var tab: String {
        switch self {
        case .crunch: "7 days"
        case .deck: "30 days"
        case .later: "Later"
        case .past: "Past"
        }
    }
    var empty: String {
        switch self {
        case .crunch: "Nothing due this week."
        case .deck: "Nothing due in this stretch."
        case .later: "Nothing further out yet."
        case .past: "No past reminders."
        }
    }
    var icon: String {
        switch self {
        case .crunch: "flame.fill"
        case .deck: "figure.basketball"
        case .later: "calendar"
        case .past: "clock.arrow.circlepath"
        }
    }
    var color: Color {
        switch self {
        case .crunch: .jagPink
        case .deck: .jagGold
        case .later: .jagCyan
        case .past: .jagMute
        }
    }
}

/// Reading a `reminders` record: { title, cat, date "yyyy-MM-dd", details, link }.
extension Doc {
    /// Days until it's due: 0 today, negative once it has passed, nothing without a date.
    var reminderDays: Int? {
        guard let d = Dates.day(self["date"].str), let t = Dates.day(Dates.today) else { return nil }
        return Calendar.current.dateComponents([.day], from: t, to: d).day
    }
    /// "Friday, January 15"
    var reminderDate: String { Dates.day(self["date"].str)?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? "No date" }

    /// The link as the coach typed it, also when it was typed without "https://".
    var reminderLink: URL? {
        let s = self["link"].str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        return URL(string: s.contains(":") ? s : "https://" + s)
    }
    var reminderShareText: String {
        [self["title"].str, self["date"].str.isEmpty ? "" : "Due " + Dates.pretty(self["date"].str), self["details"].str, reminderLink?.absoluteString ?? ""]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
    /// The reminder as an all-day event, for the "Add to Calendar" button.
    var reminderEvent: Doc {
        Doc(path: path, data: ["type": self["title"], "date": self["date"],
                               "notes": .string([self["details"].str, reminderLink?.absoluteString ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"))])
    }
}

/// The reminders this person checked off. It's their own list, kept on this device and never sent anywhere.
/// Each is saved with its date, so a reminder the coach moves to a new date comes back unchecked.
struct ReminderChecks: Equatable {
    static let key = "checkedReminders"
    private var done: Set<String>

    init(_ saved: String) { done = Set(saved.split(separator: "\n").map(String.init)) }
    var saved: String { done.sorted().joined(separator: "\n") }

    private func mark(_ r: Doc) -> String { r.path + "@" + r["date"].str }
    func has(_ r: Doc) -> Bool { done.contains(mark(r)) }
    /// Returns whether it's checked off now. Marks of reminders that no longer exist are dropped on the way.
    mutating func toggle(_ r: Doc, in all: [Doc]) -> Bool {
        done.formIntersection(all.map(mark))
        if done.remove(mark(r)) != nil { return false }
        done.insert(mark(r))
        return true
    }
}

// MARK: Page

/// Reminders: a shot clock counting down to one deadline, a ball to slide through the others, a tile for each topic,
/// and short sections by how soon things are due. Tapping any reminder puts it on the clock, so the page stays short.
struct RemindersView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact
    @AppStorage(ReminderChecks.key) private var saved = ""
    @State private var topic = "All"
    /// The reminder on the clock. Until one is picked, it's the next one that isn't checked off.
    @State private var picked: String?
    /// The section on show where there isn't room for all of them. Until one is tapped, it's the first with something in it.
    @State private var tab: ReminderTime?
    @State private var swishes = 0
    @State private var adding = false
    @State private var editing: Doc?
    @State private var deleting: Doc?
    @State private var width: CGFloat = 0

    private var checks: ReminderChecks { ReminderChecks(saved) }

    var body: some View {
        let all = hub.list("reminders").sorted { ($0["date"].str, $0["title"].str) < ($1["date"].str, $1["title"].str) }
        // A topic whose last reminder was deleted has no tile any more, so it doesn't count.
        let topic = all.contains { ReminderTopic.of($0) == self.topic } ? self.topic : "All"
        let shown = topic == "All" ? all : all.filter { ReminderTopic.of($0) == topic }
        let upcoming = shown.filter { ReminderTime($0) != .past }
        let past = Array(shown.filter { ReminderTime($0) == .past }.reversed())
        let current = shown.first { $0.path == picked } ?? upcoming.first { !checks.has($0) } ?? upcoming.first

        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 12 : 18) {
                    if all.isEmpty {
                        EmptyState(icon: "bell", title: "No reminders", message: "Deadlines for college applications, testing and financial aid go here.")
                            .frame(minHeight: 360)
                    } else {
                        if let current { clock(current, upcoming).id("clock") } else { allClear(topic) }
                        tiles(all, topic)
                        sections(upcoming, past, topic: topic, current: current?.path) { r in
                            withAnimation(.snappy) { picked = r.path; scroll.scrollTo("clock", anchor: .top) }
                        }
                    }
                }
                .pagePadding()
                .fitScreenWidth()
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .clearTitleWhenScrolled()
        .jagPage("Reminders", "\(all.filter { ReminderTime($0) != .past }.count) coming up")
        .toolbar { Button { adding = true } label: { Label("Add Reminder", systemImage: "plus") }.keyboardShortcut("n").coachOnly() }
        .sheet(isPresented: $adding) { SimplePostEditor(collection: "reminders", doc: nil, cats: ReminderTopic.all, bodyKey: "details") }
        .sheet(item: $editing) { SimplePostEditor(collection: "reminders", doc: $0, cats: ReminderTopic.all, bodyKey: "details") }
        .confirmDelete("this reminder", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
        .onAppear {
            guard let path = nav.reminder else { return }   // opened from Home
            picked = path; nav.reminder = nil
            if let r = hub.doc(path) { tab = ReminderTime(r) }
        }
    }

    private func toggle(_ r: Doc) {
        var c = checks
        let done = c.toggle(r, in: hub.list("reminders"))
        withAnimation(.snappy) {
            picked = r.path   // stays on the clock instead of jumping to the next one
            saved = c.saved
        }
        if done { swishes += 1 }
    }

    /// The coach's shortcuts on a reminder.
    @ViewBuilder private func menu(_ r: Doc) -> some View {
        if hub.role.isCoach {
            Button("Edit…", systemImage: "pencil") { editing = r }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = r }
        }
    }

    // MARK: On the clock

    private func clock(_ r: Doc, _ upcoming: [Doc]) -> some View {
        let c = ReminderTopic.color(ReminderTopic.of(r))
        let done = checks.has(r), past = ReminderTime(r) == .past
        let i = upcoming.firstIndex { $0.path == r.path }
        return VStack(alignment: .leading, spacing: compact ? 12 : 16) {
            HStack(spacing: 8) {
                Kicker(text: past ? "Past reminder" : done ? "Checked off" : "On the clock", color: past ? .jagMute : done ? .jagGreen : c)
                Spacer(minLength: 4)
                if let i, upcoming.count > 1 {
                    Text("\(i + 1) of \(upcoming.count)").font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagMute).monospacedDigit()
                    StepArrow(icon: "chevron.left", label: "Previous reminder", color: c, works: i > 0) { pick(upcoming[i - 1]) }
                    StepArrow(icon: "chevron.right", label: "Next reminder", color: c, works: i < upcoming.count - 1) { pick(upcoming[i + 1]) }
                } else if past {
                    Button("Back to what's next") { withAnimation(.snappy) { picked = nil; tab = nil } }
                        .buttonStyle(.jag(.jagPink, prominent: false, compact: true))
                }
                Menu { menu(r) } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(Color.jagMute) }
                    .borderlessMenu().fixedSize().accessibilityLabel("Edit or delete").coachOnly()
            }
            .frame(minHeight: 36)
            if upcoming.count > 1 && i != nil {
                BallTrack(items: upcoming, current: r.path, checks: checks) { pick($0) }
            }
            if compact {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 16) {
                        dial(r, c, done: done, size: 122)
                        headline(r, c, done: done)
                        Spacer(minLength: 0)
                    }
                    details(r)
                    actions(r, done: done, past: past)
                }
            } else {
                HStack(spacing: 28) {
                    dial(r, c, done: done, size: 190)
                    VStack(alignment: .leading, spacing: 12) {
                        headline(r, c, done: done)
                        details(r)
                        actions(r, done: done, past: past)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(compact ? 16 : 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            Image(systemName: ReminderTopic.icon(ReminderTopic.of(r))).font(.system(size: compact ? 120 : 170, weight: .bold))
                .foregroundStyle(c.opacity(0.06)).rotationEffect(.degrees(-12)).offset(x: 24, y: 30).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [c.opacity(0.20), Color.jagPink.opacity(0.08), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(c.opacity(0.45)))
        .contextMenu { menu(r) }
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: r.path)
        .sensoryFeedback(.success, trigger: swishes)
        #endif
    }

    private func pick(_ r: Doc) {
        guard r.path != picked else { return }
        withAnimation(.snappy) { picked = r.path }
    }

    private func dial(_ r: Doc, _ c: Color, done: Bool, size: CGFloat) -> some View {
        ShotClock(days: r.reminderDays, color: c, done: done, size: size, swishes: swishes)
    }

    private func headline(_ r: Doc, _ c: Color, done: Bool) -> some View {
        let cat = ReminderTopic.of(r)
        return VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Label(compact ? ReminderTopic.short(cat) : cat, systemImage: ReminderTopic.icon(cat)).font(.jagBody(12.5, weight: .bold)).foregroundStyle(c)
            Text(r["title"].str).font(.jagDisplay(compact ? 17 : 25)).foregroundStyle(Color.jagTitle).neon(c, radius: 10)
                .lineLimit(5).minimumScaleFactor(0.7).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Label(r.reminderDate, systemImage: "calendar").font(.jagBody(compact ? 13 : 14.5, weight: .semibold)).foregroundStyle(Color.jagInk)
        }
    }

    @ViewBuilder private func details(_ r: Doc) -> some View {
        if !r["details"].str.isEmpty {
            Text(r["details"].str).font(.jagBody(14)).foregroundStyle(Color.jagInk.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private func actions(_ r: Doc, done: Bool, past: Bool) -> some View {
        FlowRow(spacing: compact ? 8 : 10) {
            if !past {
                Button { toggle(r) } label: { EventAction(title: done ? "Undo" : "Check It Off", icon: done ? "arrow.uturn.backward" : "checkmark.circle.fill") }
                    .buttonStyle(.jagProminent)
            }
            if let u = r.reminderLink {
                Link(destination: u) { EventAction(title: "Open Link", icon: "arrow.up.right.square") }.buttonStyle(.jag)
            }
            if !past { AddToCalendarButton(event: r.reminderEvent, prominent: false) }
            ShareLink(item: r.reminderShareText) { EventAction(title: "Share", icon: "square.and.arrow.up") }.buttonStyle(.jag)
        }
    }

    /// In place of the clock when nothing is coming up.
    private func allClear(_ topic: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 34)).foregroundStyle(Color.jagGreen).neon(.jagGreen, radius: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text("ALL CLEAR").font(.jagDisplay(20)).foregroundStyle(Color.jagTitle)
                Text(topic == "All" ? "Nothing coming up." : "Nothing coming up in \(topic).").font(.jagBody(14)).foregroundStyle(Color.jagMute)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .jagCard(accent: .jagGreen)
    }

    // MARK: Topics

    private func tiles(_ all: [Doc], _ topic: String) -> some View {
        let cats = ["All"] + ReminderTopic.all.filter { t in all.contains { ReminderTopic.of($0) == t } }
        let columns = compact ? min(3, cats.count) : cats.count
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 8 : 12), count: columns), spacing: compact ? 8 : 12) {
            ForEach(cats, id: \.self) { cat in
                let mine = cat == "All" ? all : all.filter { ReminderTopic.of($0) == cat }
                tile(cat, mine.filter { ReminderTime($0) != .past }, on: cat == topic)
            }
        }
    }

    private func tile(_ cat: String, _ upcoming: [Doc], on: Bool) -> some View {
        let c = cat == "All" ? Color.jagPurple : ReminderTopic.color(cat)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            withAnimation(.snappy) { topic = cat; picked = nil; tab = nil }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: cat == "All" ? "square.grid.2x2.fill" : ReminderTopic.icon(cat)).font(.system(size: compact ? 15 : 18, weight: .bold))
                    Spacer(minLength: 2)
                    Text("\(upcoming.count)").font(.jagNumber(compact ? 20 : 26))
                }
                .foregroundStyle(on ? onBright : c)
                Text(cat == "All" ? "All" : ReminderTopic.short(cat)).font(.jagBody(compact ? 12.5 : 14, weight: .bold)).foregroundStyle(on ? onBright : Color.jagTitle)
                    .lineLimit(1).minimumScaleFactor(0.75)
                if !compact {
                    Text(upcoming.first.map { "Next: " + $0.eventCountdown.lowercased() } ?? "Nothing due").font(.jagBody(12))
                        .foregroundStyle(on ? onBright.opacity(0.75) : Color.jagMute).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .padding(.horizontal, compact ? 11 : 14).padding(.vertical, compact ? 8 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? c : c.opacity(0.09), in: shape)
            .overlay(shape.stroke(c.opacity(on ? 0 : 0.4)))
            .glow(color: on ? c.opacity(0.5) : .clear, radius: 10)
            .contentShape(shape)
        }
        .buttonStyle(RosterCardPress())
        .accessibilityLabel("\(cat), \(upcoming.count) coming up")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Sections

    @ViewBuilder private func sections(_ upcoming: [Doc], _ past: [Doc], topic: String, current: String?, show: @escaping (Doc) -> Void) -> some View {
        let groups = Dictionary(grouping: upcoming) { ReminderTime($0) }
        let ahead: [ReminderTime] = [.crunch, .deck, .later]
        let toDo = ahead.first { t in (groups[t] ?? []).contains { !checks.has($0) } }
        let tab: ReminderTime = self.tab ?? toDo ?? ahead.first { groups[$0] != nil } ?? (past.isEmpty ? .crunch : .past)
        let wide = !compact && width >= 880
        let section = { (t: ReminderTime, rows: Int, columns: Int) in
            ReminderSection(time: t, items: t == .past ? past : groups[t] ?? [], rows: rows, columns: columns, current: current, checks: checks,
                            show: show, toggle: { toggle($0) }, menu: { menu($0) })
                .id("\(t.id) \(topic)")   // a new list starts on its first page
                .transition(.opacity)
        }
        if wide {
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    pill("Coming up", upcoming.count, on: tab != .past) { self.tab = nil }
                    pill("Past", past.count, on: tab == .past) { self.tab = .past }
                }
                .padding(4).background(Theme.wash(0.06), in: Capsule()).overlay(Capsule().stroke(Theme.line))
                .frame(width: 300)
                scoreboard(upcoming)
            }
            if tab == .past {
                section(.past, 2, 3)
            } else {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(ahead) { section($0, 4, 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            scoreboard(upcoming)
            tabs(groups, past.count, tab)
            section(tab, compact ? 4 : 3, compact ? 1 : 2)
        }
    }

    /// How many of the reminders on show this person has checked off.
    @ViewBuilder private func scoreboard(_ upcoming: [Doc]) -> some View {
        if !upcoming.isEmpty {
            let n = upcoming.filter { checks.has($0) }.count
            HStack(spacing: 12) {
                Text("\(n)/\(upcoming.count)").font(.jagNumber(24)).foregroundStyle(Color.jagGreen).monospacedDigit().fixedSize()
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.wash(0.10))
                            Capsule().fill(LinearGradient(colors: [.jagCyan, .jagGreen], startPoint: .leading, endPoint: .trailing))
                                .frame(width: g.size.width * CGFloat(n) / CGFloat(upcoming.count))
                                .glow(color: n > 0 ? Color.jagGreen.opacity(0.5) : .clear, radius: 6)
                        }
                    }
                    .frame(height: 7)
                    Text(n == upcoming.count ? "Everything is checked off. Nice work!" : "Checked off. This is your own list, saved on this device only.")
                        .font(.jagBody(11.5)).foregroundStyle(Color.jagMute).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(n) of \(upcoming.count) checked off. This is your own list, saved on this device only.")
        }
    }

    private func pill(_ title: String, _ count: Int, on: Bool, action: @escaping () -> Void) -> some View {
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

    /// Where the sections can't sit side by side they share one spot, picked here.
    private func tabs(_ groups: [ReminderTime: [Doc]], _ past: Int, _ current: ReminderTime) -> some View {
        HStack(spacing: 8) {
            ForEach(ReminderTime.allCases) { t in
                let on = t == current, n = t == .past ? past : groups[t]?.count ?? 0
                Button { withAnimation(.snappy) { tab = t } } label: {
                    VStack(spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: t.icon).font(.system(size: 13, weight: .bold))
                            Text("\(n)").font(.jagNumber(19))
                        }
                        Text(t.tab).font(.jagBody(12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(on ? onBright : t.color)
                    .frame(maxWidth: .infinity).padding(.vertical, 8).padding(.horizontal, 4)
                    .background(on ? t.color : t.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.color.opacity(on ? 0 : 0.4)))
                    .glow(color: on ? t.color.opacity(0.5) : .clear, radius: 8)
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(RosterCardPress())
                .accessibilityLabel("\(t.title), \(t.detail), \(n)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: Pieces

/// A small round arrow that steps to the one before or after.
struct StepArrow: View {
    @Environment(\.isCompact) private var compact
    let icon: String, label: String
    let color: Color
    let works: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(works ? color : Color.jagMute)
                .frame(width: compact ? 44 : 34, height: compact ? 36 : 28)
                .background(works ? color.opacity(0.14) : Theme.wash(0.04), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(RosterCardPress()).disabled(!works).opacity(works ? 1 : 0.5)
        .help(label).accessibilityLabel(label)
    }
}

/// A shot clock with 30 lights, one for each day. They go out one by one as the deadline gets closer.
struct ShotClock: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let days: Int?
    let color: Color
    let done: Bool
    let size: CGFloat
    /// Goes up by one each time something is checked off; the ball drops through the clock.
    let swishes: Int
    @State private var drop: CGFloat = 1
    @State private var cheer = false
    private static let lights = 30

    private var past: Bool { (days ?? -1) < 0 }
    private var tint: Color { done ? .jagGreen : past ? .jagMute : color }

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [tint.opacity(0.22), Theme.field], center: .center, startRadius: 0, endRadius: size * 0.5))
            Circle().stroke(tint.opacity(0.35), lineWidth: 1)
            ForEach(0..<Self.lights, id: \.self) { i in light(i) }
            face
            Image(systemName: "basketball.fill").font(.system(size: size * 0.24)).foregroundStyle(Color.jagGold).neon(.jagGold, radius: 8)
                .offset(y: size * (drop - 0.55)).opacity(drop < 1 ? 1 : 0).accessibilityHidden(true)
            if cheer {
                Text("SWISH!").font(.jagDisplay(size * 0.17)).foregroundStyle(Color.jagTitle).neon(.jagGreen, radius: 12)
                    .rotationEffect(.degrees(-10)).transition(.scale(scale: 0.3).combined(with: .opacity)).accessibilityHidden(true)
            }
        }
        .frame(width: size, height: size)
        .glow(color: tint.opacity(0.4), radius: size * 0.09)
        .onChange(of: swishes) { _ in celebrate() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func light(_ i: Int) -> some View {
        let on = done || (!past && i < (days ?? 0))
        return Capsule().fill(on ? tint : Theme.wash(0.10))
            .frame(width: size * 0.028, height: size * 0.08)
            .glow(color: on ? tint.opacity(0.7) : .clear, radius: 3)
            .offset(y: -size * 0.43)
            .rotationEffect(.degrees(Double(i) * 360 / Double(Self.lights)))
    }

    @ViewBuilder private var face: some View {
        if done {
            VStack(spacing: 2) {
                Image(systemName: "checkmark").font(.system(size: size * 0.26, weight: .black)).foregroundStyle(Color.jagGreen).neon(.jagGreen, radius: 10)
                caption("DONE")
            }
            .opacity(cheer ? 0.15 : 1)
        } else if past {
            Text("PAST").font(.jagDisplay(size * 0.17)).foregroundStyle(Color.jagMute)
        } else if days == 0 {
            VStack(spacing: 2) {
                Text("TODAY").font(.jagDisplay(size * 0.17)).foregroundStyle(Color.jagTitle).neon(color, radius: 12)
                caption("LAST DAY")
            }
        } else {
            VStack(spacing: 0) {
                Text("\(days ?? 0)").font(.jagNumber(size * 0.42)).foregroundStyle(Color.jagTitle).neon(color, radius: 12)
                    .monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                caption(days == 1 ? "DAY" : "DAYS")   // more words would run into the lights
            }
            .frame(width: size * 0.66)
        }
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.jagKicker(max(8.5, size * 0.058))).tracking(1).foregroundStyle(Color.jagMute).lineLimit(1).fixedSize()
    }

    private var label: String {
        if done { return "Checked off" }
        if past { return "This date has passed" }
        return days == 0 ? "Due today" : days == 1 ? "1 day left" : "\(days ?? 0) days left"
    }

    private func celebrate() {
        if !still {
            drop = 0
            DispatchQueue.main.async { withAnimation(.easeIn(duration: 0.55)) { drop = 1 } }
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.5).delay(still ? 0 : 0.35)) { cheer = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation(.easeOut(duration: 0.3)) { cheer = false }
        }
    }
}

/// Everything coming up as a line of dots, soonest first. Slide the ball along it, or tap a dot, to put that one on the clock.
struct BallTrack: View {
    let items: [Doc]
    let current: String
    let checks: ReminderChecks
    let pick: (Doc) -> Void

    var body: some View {
        let at = items.firstIndex { $0.path == current } ?? 0
        GeometryReader { g in
            let step = g.size.width / CGFloat(max(items.count, 1)), mid = g.size.height / 2
            ZStack {
                Capsule().fill(Theme.wash(0.14)).frame(height: 3).position(x: g.size.width / 2, y: mid)
                ForEach(Array(items.enumerated()), id: \.element.id) { i, r in
                    let d: CGFloat = min(10, step * 0.7)
                    Circle().fill(checks.has(r) ? Color.jagGreen : ReminderTopic.color(ReminderTopic.of(r)))
                        .frame(width: d, height: d).position(x: step * (CGFloat(i) + 0.5), y: mid)
                }
                Image(systemName: "basketball.fill").font(.system(size: 24)).foregroundStyle(Color.jagGold)
                    .background(Circle().fill(Color.black).padding(2))
                    .neon(.jagGold, radius: 7)
                    .rotationEffect(.degrees(Double(at) * 90))
                    .position(x: step * (CGFloat(at) + 0.5), y: mid)
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in choose(p.x, step) }
            .gesture(DragGesture(minimumDistance: 6).onChanged { v in
                guard abs(v.translation.width) >= abs(v.translation.height) else { return }
                choose(v.location.x, step)
            })
        }
        .frame(height: 34)
        .accessibilityElement()
        .accessibilityLabel("Reminder on the clock")
        .accessibilityValue("\(at + 1) of \(items.count), \(items.indices.contains(at) ? items[at]["title"].str : "")")
        .accessibilityAdjustableAction { d in
            let to = d == .increment ? at + 1 : at - 1
            if items.indices.contains(to) { pick(items[to]) }
        }
    }

    private func choose(_ x: CGFloat, _ step: CGFloat) {
        guard step > 0, !items.isEmpty else { return }
        let r = items[min(max(Int(x / step), 0), items.count - 1)]
        if r.path != current { pick(r) }
    }
}

/// One section: what's due in this stretch of time, a few at a time.
struct ReminderSection<Actions: View>: View {
    @Environment(\.isCompact) private var compact
    let time: ReminderTime
    let items: [Doc]
    /// How many rows and columns of reminders fit on one page of the section.
    let rows: Int, columns: Int
    let current: String?
    let checks: ReminderChecks
    let show: (Doc) -> Void
    let toggle: (Doc) -> Void
    @ViewBuilder let menu: (Doc) -> Actions
    @State private var page = 0
    @State private var forward = true

    var body: some View {
        let size = rows * columns
        let pages = max(1, (items.count + size - 1) / size)
        let page = min(page, pages - 1)   // the last page can go away when a reminder is deleted
        let first = page * size
        let on = Array(items.dropFirst(first).prefix(size))
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: time.icon).font(.system(size: 16, weight: .bold)).foregroundStyle(time.color).neon(time.color, radius: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(time.title.uppercased()).font(.jagDisplay(compact ? 16 : 17)).foregroundStyle(Color.jagTitle)
                        .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                    Text(time.detail).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text("\(items.count)").font(.jagNumber(20)).foregroundStyle(time.color)
            }
            if items.isEmpty {
                Text(time.empty).font(.jagBody(13)).foregroundStyle(Color.jagMute).padding(.vertical, 6)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 8) {
                    ForEach(on) { r in
                        ReminderRow(r: r, picked: r.path == current, done: checks.has(r), past: time == .past, show: { show(r) }, toggle: { toggle(r) })
                            .contextMenu { menu(r) }
                    }
                    // A short last page keeps the height of a full one, so the arrows don't move.
                    if pages > 1 { ForEach(on.count..<size, id: \.self) { _ in Color.clear.frame(height: ReminderRow.height) } }
                }
                .id(page)
                .transition(.push(from: forward ? .trailing : .leading))
            }
            if pages > 1 {
                HStack(spacing: 8) {
                    Text("\(first + 1)–\(first + on.count) of \(items.count)").font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagMute)
                    Spacer(minLength: 4)
                    StepArrow(icon: "chevron.left", label: "Back in \(time.title)", color: time.color, works: page > 0) { turn(page - 1, forward: false) }
                    StepArrow(icon: "chevron.right", label: "More in \(time.title)", color: time.color, works: page < pages - 1) { turn(page + 1, forward: true) }
                }
            }
        }
        .padding(compact ? 14 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))   // pages slide in from the card's edge
        .jagCard(padding: 0, radius: 22, accent: time.color)
    }

    private func turn(_ to: Int, forward f: Bool) {
        forward = f
        withAnimation(.snappy) { page = to }
    }
}

/// One reminder in a section: a circle to check it off, and the rest puts it on the clock.
struct ReminderRow: View {
    let r: Doc
    let picked: Bool, done: Bool, past: Bool
    let show: () -> Void, toggle: () -> Void
    @State private var hover = false
    static let height: CGFloat = 70

    var body: some View {
        let cat = ReminderTopic.of(r)
        let c = past ? Color.jagMute : ReminderTopic.color(cat)
        let lit = picked || hover
        let shape = RoundedRectangle(cornerRadius: 16)
        HStack(spacing: 2) {
            if !past {
                Button(action: toggle) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 22, weight: .medium))
                        .foregroundStyle(done ? Color.jagGreen : Color.jagMute)
                        .frame(width: 42, height: Self.height).contentShape(Rectangle())
                }
                .buttonStyle(RosterCardPress())
                .accessibilityLabel(done ? "Uncheck \(r["title"].str)" : "Check off \(r["title"].str)")
            }
            Button(action: show) {
                HStack(spacing: 10) {
                    VStack(spacing: 0) {
                        Text((Dates.day(r["date"].str)?.formatted(.dateTime.month(.abbreviated)) ?? "").uppercased()).font(.jagKicker(8.5)).foregroundStyle(c)
                        Text(Dates.day(r["date"].str)?.formatted(.dateTime.day()) ?? "–").font(.jagDisplay(18)).foregroundStyle(past ? Color.jagMute : Color.jagTitle)
                    }
                    .frame(width: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(r["title"].str).font(.jagBody(13.5, weight: .bold)).foregroundStyle(past || done ? Color.jagMute : Color.jagTitle)
                            .strikethrough(past || done, color: Color.jagMute).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                        HStack(spacing: 5) {
                            Image(systemName: ReminderTopic.icon(cat)).font(.system(size: 10, weight: .bold))
                            Text(r.eventCountdown.isEmpty ? "No date" : r.eventCountdown).font(.jagBody(12, weight: .semibold))
                        }
                        .foregroundStyle(c).lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Image(systemName: picked ? "timer" : "chevron.right").font(.system(size: picked ? 14 : 11, weight: .bold)).foregroundStyle(lit ? c : Color.jagMute)
                }
                .padding(.leading, past ? 10 : 0).padding(.trailing, 10)
                .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RosterCardPress())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Puts it on the clock")
            .accessibilityAddTraits(picked ? .isSelected : [])
        }
        .background(lit ? c.opacity(0.14) : Theme.wash(0.04), in: shape)
        .overlay(shape.stroke(lit ? c : Theme.line, lineWidth: lit ? 1.5 : 1))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
    }
}
