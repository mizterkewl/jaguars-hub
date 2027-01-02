import SwiftUI

// MARK: Home

struct HomeView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact

    var openOrders: Int {
        hub.list("orders").flatMap { $0["list"].array }.filter { !["Delivered", "Cancelled"].contains($0["status"]?.str ?? "") }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                WhenParty { LazyVStack { NewYearBanner() } }   // lazy: it only animates while it's on screen
                AdaptiveStack(spacing: compact ? 14 : 26, rowAlignment: .center) {
                    Logo().frame(width: compact ? 84 : 132, height: compact ? 84 : 132).neon(.jagPink, radius: 26)
                    VStack(alignment: .leading, spacing: 8) {
                        Kicker(text: Date().formatted(.dateTime.weekday(.wide).month(.wide).day()), color: .jagCyan)
                        Text("JAGUARS ACADEMY ELITE").font(.jagDisplay(compact ? 26 : 34)).foregroundStyle(Color.jagTitle)
                            .neon(.jagPink, radius: 16).lineLimit(2).minimumScaleFactor(0.6)
                        Text("Team hub for coaches and players.").font(.jagBody(15)).foregroundStyle(Color.jagMute)
                        AdaptiveStack(spacing: compact ? 6 : 16, rowAlignment: .center) {
                            statusDot("Synced", hub.syncText.isEmpty)
                            statusDot("\(hub.players.filter { $0["active"].bool }.count) players active", true)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(compact ? 18 : 26)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [Color.jagPink.opacity(0.15), Color.jagBlue.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 26))
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 26))
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(Theme.wash(0.12)))
                AnnouncementsSection()
                JoinBanner()
                TileRow(spacing: 12, compactColumns: 2) {
                    stat("Players", "\(hub.players.filter { $0["active"].bool }.count)", .roster, .jagPink)
                    stat("Games", "\(hub.list("games").count)", .games, .jagBlue)
                    stat("Open orders", "\(openOrders)", .orders, .jagGold).coachOnly()
                }
                HighlightsSection()
                HomeStatsSection()
                CollegeSection()
                ComingUpSection()
                HeadlinesSection()
            }
            .padding(compact ? 14 : 24)
            .fitScreenWidth()
        }
        .navigationDestination(for: EventRef.self) { EventPage(path: $0.path).compactWhenNarrow() }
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
                    Text(e.eventTitle).font(.jagBody(14, weight: .semibold))
                    if !e["team"].str.isEmpty { Tag(text: e["team"].str) }
                }
                Text([e.eventTimes, e["location"].str].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                if !e["notes"].str.isEmpty { Text(e["notes"].str).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(2) }
            }
            Spacer()
        }
    }
}

struct EventEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    /// The type a new event starts with.
    var type = "Practice"
    /// The day a new event starts on.
    var date = Dates.today
    @State private var d: JSON = [:]
    @State private var repeatWeeks = 1

    var body: some View {
        EditorSheet(title: doc == nil ? "New Event" : "Edit Event", canSave: !d["date"].isNilOrEmpty, onSave: save) {
            Picker("Type", selection: field($d, "type")) { ForEach(ScheduleView.types, id: \.self) { Text($0).tag($0) } }
            if d["type"]?.str == "Tournament" { TextField("Tournament name", text: field($d, "name")) }
            DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
            DatePicker("Starts", selection: timeField($d, "start"), displayedComponents: .hourAndMinute)
            DatePicker("Ends", selection: timeField($d, "end"), displayedComponents: .hourAndMinute)
            TextField("Location", text: field($d, "location"))
            TeamPicker(team: field($d, "team"))
            if !ScheduleView.noOpponent.contains(d["type"]?.str ?? "") {
                TextField("Opponent", text: field($d, "opp"))
                Picker("Site", selection: field($d, "site")) { ForEach(["Home", "Away", "Neutral"], id: \.self) { Text($0).tag($0) } }
            }
            TextField("Notes", text: field($d, "notes"), axis: .vertical).lineLimit(2...5)
            if doc == nil {
                Stepper("Repeat weekly: \(repeatWeeks) week\(repeatWeeks == 1 ? "" : "s")", value: $repeatWeeks, in: 1...26)
            }
        }
        .onAppear {
            d = doc?.data ?? ["type": .string(type), "date": .string(date), "start": "18:00", "end": "19:30",
                              "location": "", "team": "", "opp": "", "site": "Home", "notes": ""]
        }
    }

    func save() {
        if let doc { hub.save(doc.path, d); return }
        let start = Dates.day(d["date"]?.str ?? "") ?? Date()
        for w in 0..<repeatWeeks {
            var x = d
            if ScheduleView.noOpponent.contains(x["type"]?.str ?? "") { x["opp"] = "" }
            x["date"] = .string(Dates.iso.string(from: Calendar.current.date(byAdding: .day, value: 7 * w, to: start) ?? start))
            hub.add("schedule", x)
        }
    }
}

extension Optional where Wrapped == JSON {
    var isNilOrEmpty: Bool { (self?.str ?? "").isEmpty }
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
