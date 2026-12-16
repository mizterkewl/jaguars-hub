import SwiftUI

// MARK: Home

struct HomeView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var inbox: InboxStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact

    var upcoming: [Doc] {
        hub.list("schedule").filter { $0.key != "_meta" && $0["date"].str >= Dates.today }
            .sorted { ($0["date"].str, $0["start"].str) < ($1["date"].str, $1["start"].str) }
    }
    var openOrders: Int {
        hub.list("orders").flatMap { $0["list"].array }.filter { !["Delivered", "Cancelled"].contains($0["status"]?.str ?? "") }.count
    }
    var pendingRegs: Int {
        hub.list("registrations").flatMap { $0["kids"].array }.filter { ($0["status"]?.str ?? "pending") == "pending" }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AdaptiveStack(spacing: compact ? 14 : 26, rowAlignment: .center) {
                    Logo().frame(width: compact ? 84 : 132, height: compact ? 84 : 132).neon(.jagPink, radius: 26)
                    VStack(alignment: .leading, spacing: 8) {
                        Kicker(text: Date().formatted(.dateTime.weekday(.wide).month(.wide).day()), color: .jagCyan)
                        Text("JAGUARS ACADEMY ELITE").font(.jagDisplay(compact ? 26 : 34)).foregroundStyle(Color.white)
                            .neon(.jagPink, radius: 16).lineLimit(2).minimumScaleFactor(0.6)
                        Text("Team hub for coaches and players.").font(.jagBody(15)).foregroundStyle(Color.jagMute)
                        AdaptiveStack(spacing: compact ? 6 : 16, rowAlignment: .center) {
                            statusDot("Synced", hub.syncText.isEmpty)
                            statusDot("\(hub.players.filter { $0["active"].bool }.count) players active", true)
                            statusDot(inbox.totalUnread == 0 ? "Inbox clear" : "\(inbox.totalUnread) unread", inbox.totalUnread == 0)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(compact ? 18 : 26)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [Color.jagPink.opacity(0.15), Color.jagBlue.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 26))
                .background(Color(hex: 0x11131C), in: RoundedRectangle(cornerRadius: 26))
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.white.opacity(0.12)))
                AnnouncementsSection()
                TileRow(spacing: 12, compactColumns: 2) {
                    stat("Players", "\(hub.players.filter { $0["active"].bool }.count)", .roster, .jagPink)
                    stat("Games", "\(hub.list("games").count)", .games, .jagBlue)
                    stat("Unread", "\(inbox.totalUnread)", .inbox, .jagCyan)
                    stat("Open orders", "\(openOrders)", .orders, .jagGold)
                    stat("New sign-ups", "\(pendingRegs)", .registrations, .jagGreen)
                }
                HighlightsSection()
                HomeStatsSection()
                CollegeSection()
                AdaptiveStack(spacing: 14) {
                    Card(title: "Coming up", icon: "calendar") {
                        if upcoming.isEmpty { Text("Nothing on the schedule.").foregroundStyle(Color.jagMute) }
                        ForEach(upcoming.prefix(6)) { EventRow(e: $0) }
                        Button("Open Schedule") { nav.section = .schedule }.buttonStyle(.jag(.jagPink, prominent: false, compact: true))
                    }
                    Card(title: "Latest messages", icon: "bubble.left.and.bubble.right") {
                        if inbox.sortedThreads.isEmpty { Text("No conversations yet.").foregroundStyle(Color.jagMute) }
                        ForEach(inbox.sortedThreads.prefix(5)) { t in
                            Button { nav.section = .inbox; inbox.openThread = t.id } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(inbox.title(t)).fontWeight((inbox.unread[t.id] ?? 0) > 0 ? .bold : .regular)
                                        Text(inbox.latest[t.id]?.body ?? "").font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
                                    }
                                    Spacer()
                                    if let n = inbox.unread[t.id], n > 0 { Tag(text: "\(n)", color: .jagPink) }
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Card(title: "News & reminders", icon: "newspaper") {
                    let items = (hub.list("news") + hub.list("reminders")).sorted { $0["created"].int > $1["created"].int }
                    if items.isEmpty { Text("Nothing posted yet.").foregroundStyle(Color.jagMute) }
                    ForEach(items.prefix(5)) { d in
                        Button { if d.collection == "news" { nav.openNews(d.path) } else { nav.section = .reminders } } label: {
                        HStack(alignment: d["photo"].str.isEmpty ? .firstTextBaseline : .center) {
                            if !d["photo"].str.isEmpty {
                                MediaImage(id: d["photo"].str).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            Tag(text: d["cat"].str.isEmpty ? "Update" : d["cat"].str, color: d["pinned"].bool ? .jagPink : .jagBlue)
                            Text(d["title"].str).font(.jagBody(14, weight: .medium))
                            Spacer()
                            Text(Dates.short(d["date"].str)).foregroundStyle(Color.jagMute).font(.jagBody(12))
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.jagMute)
                        }
                        .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button("All news") { nav.section = .news }.buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
                }
            }
            .padding(compact ? 14 : 24)
            .fitScreenWidth()
        }
        .jagPage("Home")
    }

    func stat(_ label: String, _ value: String, _ to: Section, _ color: Color) -> some View {
        Button { nav.section = to } label: {
            GlowStat(value: value, label: label, color: color)
                .jagCard(padding: 16, radius: 20, accent: color)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    func statusDot(_ text: String, _ good: Bool) -> some View {
        HStack(spacing: 7) {
            Circle().fill(good ? Color.jagGreen : Color.jagGold).frame(width: 7, height: 7).neon(good ? .jagGreen : .jagGold, radius: 6)
            Text(text.uppercased()).font(.jagKicker(10)).tracking(1.2).foregroundStyle(Color.jagMute)
        }
    }
}

// MARK: Schedule

struct EventRow: View {
    let e: Doc
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text((Dates.day(e["date"].str)?.formatted(.dateTime.month(.abbreviated)) ?? "").uppercased()).font(.jagKicker(9.5)).foregroundStyle(Color.jagPink)
                Text(Dates.day(e["date"].str)?.formatted(.dateTime.day()) ?? "").font(.jagDisplay(20)).foregroundStyle(Color.jagInk)
            }
            .frame(width: 42)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(headline).font(.jagBody(14, weight: .semibold))
                    if !e["team"].str.isEmpty { Tag(text: e["team"].str) }
                }
                Text([timeRange, e["location"].str].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                if !e["notes"].str.isEmpty { Text(e["notes"].str).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(2) }
            }
            Spacer()
        }
    }
    var headline: String {
        let t = e["type"].str.isEmpty ? "Event" : e["type"].str
        let opp = e["opp"].str
        return opp.isEmpty ? t : "\(t) \(e["site"].str == "Away" ? "at" : "vs") \(opp)"
    }
    var timeRange: String {
        [e["start"].str, e["end"].str].filter { !$0.isEmpty }.map(Dates.time).joined(separator: " – ")
    }
}

struct ScheduleView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var showPast = false
    @State private var typeFilter = "All"
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    static let types = ["Practice", "Game", "Tournament", "Scrimmage", "Team event"]

    var events: [Doc] {
        hub.list("schedule").filter { $0.key != "_meta" && !$0["date"].str.isEmpty }
            .filter { showPast ? $0["date"].str < Dates.today : $0["date"].str >= Dates.today }
            .filter { typeFilter == "All" || $0["type"].str == typeFilter }
            .sorted { showPast ? $0["date"].str > $1["date"].str : ($0["date"].str, $0["start"].str) < ($1["date"].str, $1["start"].str) }
    }

    var body: some View {
        List {
            if events.isEmpty {
                EmptyState(icon: "calendar", title: showPast ? "No past events" : "Nothing coming up",
                           message: "Add practices, games and team events with the + button.")
            }
            ForEach(groupedByMonth, id: \.0) { month, items in
                SwiftUI.Section(month) {
                    ForEach(items) { e in
                        EventRow(e: e)
                            .padding(.vertical, 4)
                            .contextMenu {
                                Button("Edit…") { editing = e }
                                if ["Game", "Tournament", "Scrimmage"].contains(e["type"].str) {
                                    Button("Start Box Score") { startBox(e) }
                                }
                                Divider()
                                Button("Delete", role: .destructive) { deleting = e }
                            }
                            .onTapGesture(count: 2) { editing = e }
                    }
                }
            }
        }
        .jagPage("Schedule")
        .toolbar {
            ToolbarItemGroup {
                Picker("Type", selection: $typeFilter) {
                    Text("All types").tag("All")
                    ForEach(Self.types, id: \.self) { Text($0).tag($0) }
                }
                Picker("When", selection: $showPast) {
                    Text("Upcoming").tag(false); Text("Past").tag(true)
                }.pickerStyle(.segmented)
                Button { adding = true } label: { Label("Add Event", systemImage: "plus") }
                    .keyboardShortcut("n")
            }
        }
        .sheet(isPresented: $adding) { EventEditor(doc: nil) }
        .sheet(item: $editing) { EventEditor(doc: $0) }
        .confirmDelete("this event", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }

    var groupedByMonth: [(String, [Doc])] {
        var out: [(String, [Doc])] = []
        for e in events {
            let m = Dates.day(e["date"].str)?.formatted(.dateTime.month(.wide).year()) ?? "Undated"
            if let i = out.firstIndex(where: { $0.0 == m }) { out[i].1.append(e) } else { out.append((m, [e])) }
        }
        return out
    }

    func startBox(_ e: Doc) {
        hub.add("games", ["date": e["date"], "ctx": "Jaguars", "label": e["team"], "opp": .string(e["opp"].str.isEmpty ? "TBA" : e["opp"].str),
                          "kind": .string(e["type"].str == "Scrimmage" ? "Scrimmage" : "Tournament"),
                          "site": .string(e["site"].str.isEmpty ? "Home" : e["site"].str), "event": e["title"], "us": 0, "them": 0, "box": [:]])
        nav.section = .games
    }
}

struct EventEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    @State private var d: JSON = [:]
    @State private var repeatWeeks = 1

    var body: some View {
        EditorSheet(title: doc == nil ? "New Event" : "Edit Event", canSave: !d["date"].isNilOrEmpty, onSave: save) {
            Picker("Type", selection: field($d, "type")) { ForEach(ScheduleView.types, id: \.self) { Text($0).tag($0) } }
            DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
            DatePicker("Starts", selection: timeField($d, "start"), displayedComponents: .hourAndMinute)
            DatePicker("Ends", selection: timeField($d, "end"), displayedComponents: .hourAndMinute)
            TextField("Location", text: field($d, "location"))
            TextField("Team (e.g. 16U)", text: field($d, "team"))
            if !["Practice", "Team event"].contains(d["type"]?.str ?? "") {
                TextField("Opponent", text: field($d, "opp"))
                Picker("Site", selection: field($d, "site")) { ForEach(["Home", "Away", "Neutral"], id: \.self) { Text($0).tag($0) } }
            }
            TextField("Notes", text: field($d, "notes"), axis: .vertical).lineLimit(2...5)
            if doc == nil {
                Stepper("Repeat weekly: \(repeatWeeks) week\(repeatWeeks == 1 ? "" : "s")", value: $repeatWeeks, in: 1...26)
            }
        }
        .onAppear {
            d = doc?.data ?? ["type": "Practice", "date": .string(Dates.today), "start": "18:00", "end": "19:30",
                              "location": "", "team": "", "opp": "", "site": "Home", "notes": ""]
        }
    }

    func save() {
        if let doc { hub.save(doc.path, d); return }
        let start = Dates.day(d["date"]?.str ?? "") ?? Date()
        for w in 0..<repeatWeeks {
            var x = d
            if ["Practice", "Team event"].contains(x["type"]?.str ?? "") { x["opp"] = "" }
            x["date"] = .string(Dates.iso.string(from: Calendar.current.date(byAdding: .day, value: 7 * w, to: start) ?? start))
            hub.add("schedule", x)
        }
    }
}

extension Optional where Wrapped == JSON {
    var isNilOrEmpty: Bool { (self?.str ?? "").isEmpty }
}

// MARK: Reminders

struct RemindersView: View {
    @EnvironmentObject var hub: HubStore
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    static let cats = ["College applications", "Financial aid", "Testing (SAT/ACT)", "Jaguars", "Other"]
    @Environment(\.isCompact) private var compact

    var body: some View {
        let items = hub.list("reminders").sorted { $0["date"].str < $1["date"].str }
        List {
            if items.isEmpty { EmptyState(icon: "bell", title: "No reminders", message: "Deadlines for college applications, testing and financial aid go here.") }
            ForEach(items) { r in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: r["date"].str < Dates.today ? "checkmark.circle" : "bell.badge")
                        .foregroundStyle(r["date"].str < Dates.today ? Color.jagMute : Color.jagPink)
                    VStack(alignment: .leading, spacing: 3) {
                        if compact {
                            Text(r["title"].str).font(.jagBody(15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 8) {
                                Tag(text: r["cat"].str)
                                Text(Dates.pretty(r["date"].str)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                            }
                        } else {
                            HStack { Text(r["title"].str).font(.jagBody(14, weight: .semibold)); Tag(text: r["cat"].str) }
                        }
                        if !r["details"].str.isEmpty { Text(r["details"].str).foregroundStyle(Color.jagMute) }
                        if let u = URL(string: r["link"].str), !r["link"].str.isEmpty { Link(r["link"].str, destination: u).font(.jagBody(12)).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    if !compact { Text(Dates.pretty(r["date"].str)).font(.jagBody(13)).foregroundStyle(Color.jagMute) }
                }
                .padding(.vertical, compact ? 6 : 4)
                .contextMenu {
                    Button("Edit…") { editing = r }
                    Button("Delete", role: .destructive) { deleting = r }
                }
            }
        }
        .jagPage("Reminders")
        .toolbar { Button { adding = true } label: { Label("Add Reminder", systemImage: "plus") }.keyboardShortcut("n") }
        .sheet(isPresented: $adding) { SimplePostEditor(collection: "reminders", doc: nil, cats: Self.cats, bodyKey: "details") }
        .sheet(item: $editing) { SimplePostEditor(collection: "reminders", doc: $0, cats: Self.cats, bodyKey: "details") }
        .confirmDelete("this reminder", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }
}

/// Editor shared by reminders and news posts.
struct SimplePostEditor: View {
    @EnvironmentObject var hub: HubStore
    let collection: String
    let doc: Doc?
    let cats: [String]
    let bodyKey: String
    var news = false
    @State private var d: JSON = [:]

    var body: some View {
        EditorSheet(title: doc == nil ? "New" : "Edit", canSave: !(d["title"]?.str ?? "").trimmingCharacters(in: .whitespaces).isEmpty,
                    onSave: { if let doc { hub.save(doc.path, d) } else { hub.add(collection, d) } }) {
            TextField("Title", text: field($d, "title"))
            Picker("Category", selection: field($d, "cat")) { ForEach(cats, id: \.self) { Text($0).tag($0) } }
            DatePicker(news ? "Date" : "Due", selection: dateField($d, "date"), displayedComponents: .date)
            TextField(news ? "Post" : "Details", text: field($d, bodyKey), axis: .vertical).lineLimit(3...10)
            TextField("Link (optional)", text: field($d, "link"))
            if news {
                HStack {
                    let photo = d["photo"]?.str ?? ""
                    if !photo.isEmpty {
                        MediaImage(id: photo).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    Button(uploading ? "Uploading…" : (photo.isEmpty ? "Add Photo…" : "Change Photo…")) { pickingPhoto = true }
                        .disabled(uploading)
                    if !photo.isEmpty { Button("Remove Photo") { d["photo"] = ""; d["photos"] = nil } }
                }
                .fileImporter(isPresented: $pickingPhoto, allowedContentTypes: [.image]) { r in
                    guard case .success(let url) = r else { return }
                    Task { await uploadPhoto(url) }
                }
                Toggle("Pin to the top", isOn: boolField($d, "pinned"))
                DatePicker("Hide after", selection: dateField($d, "expires"), displayedComponents: .date)
            }
        }
        .onAppear {
            d = doc?.data ?? ["title": "", "cat": .string(cats.first ?? ""), "date": .string(Dates.today), bodyKey: "", "link": "",
                              "pid": "", "pinned": false, "expires": .string(Dates.iso.string(from: Date().addingTimeInterval(86400 * 30)))]
            if !news { d["pinned"] = nil; d["expires"] = nil; if doc == nil { d["pid"] = nil } }
        }
    }

    @State private var pickingPhoto = false
    @State private var uploading = false

    func uploadPhoto(_ url: URL) async {
        uploading = true; defer { uploading = false }
        let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        if data.count > 25 * 1024 * 1024 { hub.errorText = "\(url.lastPathComponent) is over 25 MB."; return }
        do { d["photo"] = .string(try await MediaStore.shared.add(data, type: MediaKind.type(for: url))); d["photos"] = nil }
        catch { hub.errorText = "\(url.lastPathComponent) didn't upload. Check the connection and try again." }
    }
}
