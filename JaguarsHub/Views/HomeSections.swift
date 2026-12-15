import SwiftUI
import UniformTypeIdentifiers

/// Section frame used by the Home sections: icon + Bungee title, optional actions, glass card with a colored glow.
struct HomeSection<Actions: View, Content: View>: View {
    let title: String
    let icon: String
    var color: Color = .jagPink
    @ViewBuilder var actions: Actions
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(color).neon(color, radius: 8)
                Text(title.uppercased()).font(.jagDisplay(18)).foregroundStyle(Color.jagInk).neon(color, radius: 8)
                Spacer()
                actions
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [color.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24))
        .background(Color(hex: 0x11131C), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(color.opacity(0.35)))
    }
}

// MARK: Stats

struct HomeStatsSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var mode = ""

    struct Leader: Identifiable { let id: String; let name: String; let team: String; var gp = 0, pts = 0, reb = 0, ast = 0
        var ppg: Double { gp > 0 ? Double(pts) / Double(gp) : 0 }
        var rpg: Double { gp > 0 ? Double(reb) / Double(gp) : 0 }
        var apg: Double { gp > 0 ? Double(ast) / Double(gp) : 0 }
    }

    /// Tournament games only; scrimmages are kept out of the headline numbers.
    var games: [Doc] { hub.list("games").filter { !$0["live"].bool && $0["ctx"].str == "Jaguars" && Games.kind($0.data) == "Tournament" } }

    var jaguars: [Leader] {
        var m: [String: Leader] = [:]
        for g in games {
            for (pid, l) in g["box"].object {
                var t = m[pid] ?? Leader(id: pid, name: hub.playerName(pid), team: "Jaguars")
                t.gp += 1; t.pts += Box.pts(l); t.reb += Box.reb(l); t.ast += Box.n(l, "ast")
                m[pid] = t
            }
        }
        return Array(m.values)
    }

    var highSchool: [Leader] {
        let season = hub.list("hsstats").compactMap { d -> Leader? in
            guard d.key != "_log", let (_, l) = d["seasons"].object.max(by: { $0.key < $1.key }), (l["gp"]?.int ?? 0) > 0 else { return nil }
            return Leader(id: d.key, name: hub.playerName(d.key), team: l["team"]?.str ?? "",
                          gp: l["gp"]?.int ?? 0, pts: l["pts"]?.int ?? 0, reb: l["reb"]?.int ?? 0, ast: l["ast"]?.int ?? 0)
        }
        return season
    }

    var body: some View {
        let mode = self.mode.isEmpty ? (jaguars.isEmpty && !highSchool.isEmpty ? "High School" : "Jaguars") : self.mode
        let rows = mode == "Jaguars" ? jaguars : highSchool
        HomeSection(title: "Stats", icon: "chart.bar.fill", color: .jagBlue) {
            Picker("", selection: Binding(get: { mode }, set: { self.mode = $0 })) {
                Text("Tournament").tag("Jaguars")
                Text("High School").tag("High School")
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 220)
            Button(mode == "Jaguars" ? "Season Stats" : "High School Stats") { nav.section = mode == "Jaguars" ? .stats : .hsstats }
                .buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
        } content: {
            if mode == "Jaguars" { record(games) }
            if rows.isEmpty {
                Text(mode == "Jaguars" ? "No Jaguars box scores yet. Start one from a game on the Schedule or in Games & Box Scores."
                                       : "No high school games recorded yet.")
                    .font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    leaderBoard("Points", rows.sorted { $0.ppg > $1.ppg }, { String(format: "%.1f", $0.ppg) }, "PPG", .jagPink)
                    leaderBoard("Rebounds", rows.sorted { $0.rpg > $1.rpg }, { String(format: "%.1f", $0.rpg) }, "RPG", .jagCyan)
                    leaderBoard("Assists", rows.sorted { $0.apg > $1.apg }, { String(format: "%.1f", $0.apg) }, "APG", .jagGold)
                }
            }
        }
    }

    @ViewBuilder func record(_ games: [Doc]) -> some View {
        let w = games.filter { $0["us"].int > $0["them"].int }.count
        let l = games.filter { $0["us"].int < $0["them"].int }.count
        let pf = games.map { $0["us"].int }.reduce(0, +), pa = games.map { $0["them"].int }.reduce(0, +)
        HStack(spacing: 12) {
            GlowStat(value: "\(w)-\(l)", label: "Record", color: .jagGreen).jagCard(padding: 14, radius: 18)
            GlowStat(value: games.isEmpty ? "—" : String(format: "%.1f", Double(pf) / Double(games.count)), label: "Points for / game", color: .jagPink)
                .jagCard(padding: 14, radius: 18)
            GlowStat(value: games.isEmpty ? "—" : String(format: "%.1f", Double(pa) / Double(games.count)), label: "Points against / game", color: .jagBlue)
                .jagCard(padding: 14, radius: 18)
            GlowStat(value: "\(games.count)", label: "Games played", color: .jagGold).jagCard(padding: 14, radius: 18)
        }
    }

    func leaderBoard(_ title: String, _ rows: [Leader], _ value: @escaping (Leader) -> String, _ unit: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker(text: title, color: c)
            ForEach(Array(rows.prefix(3).enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 10) {
                    Text("\(i + 1)").font(.jagNumber(16)).foregroundStyle(i == 0 ? c : Color.jagMute).frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name.isEmpty ? "Former player" : r.name).font(.jagBody(13.5, weight: i == 0 ? .bold : .medium)).lineLimit(1)
                        Text("\(r.team) · \(r.gp) GP").font(.jagBody(11)).foregroundStyle(Color.jagMute).lineLimit(1)
                    }
                    Spacer()
                    Text(value(r)).font(.jagNumber(i == 0 ? 24 : 18)).foregroundStyle(i == 0 ? c : Color.jagInk)
                        .shadow(color: i == 0 ? c.opacity(0.7) : .clear, radius: 8)
                    Text(unit).font(.jagKicker(8)).foregroundStyle(Color.jagMute)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard(padding: 14, radius: 18, accent: c)
    }
}

// MARK: Video highlights

struct HighlightsSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var playing: Doc?
    @State private var adding = false

    /// Highlight videos first (newest first), then the newest gallery videos.
    var videos: [Doc] {
        let h = hub.list("highlights").filter { $0["kind"].str == "video" }
        let g = hub.list("gallery").filter { $0["kind"].str == "video" }
        let byDate: (Doc, Doc) -> Bool = { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
        return h.sorted(by: byDate) + g.sorted(by: byDate)
    }

    var body: some View {
        HomeSection(title: "Video Highlights", icon: "play.rectangle.fill", color: .jagPink) {
            Text("\(videos.count) videos").font(.jagBody(12)).foregroundStyle(Color.jagMute)
            Button("Gallery") { nav.section = .gallery }.buttonStyle(.jag(.jagPink, prominent: false, compact: true))
            Button { adding = true } label: { Label("Add Highlight", systemImage: "plus") }.buttonStyle(.jag(.jagPink, compact: true))
        } content: {
            if videos.isEmpty {
                Text("No videos yet. Add a highlight or upload videos to the Gallery.").font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 14) {
                        ForEach(videos.prefix(16)) { tile($0) }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .sheet(item: $playing) { v in HighlightPlayer(doc: v) }
        .sheet(isPresented: $adding) { HighlightEditor() }
    }

    func title(_ d: Doc) -> String {
        if !d["title"].str.isEmpty { return d["title"].str }
        if !d["caption"].str.isEmpty { return d["caption"].str }
        let who = hub.playerName(d["pid"].str)
        return who.isEmpty ? "Jaguars video" : who
    }

    func tile(_ d: Doc) -> some View {
        let featured = d.collection == "highlights"
        return Button { playing = d } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    MediaImage(id: d["asset"].str)
                        .frame(width: 236, height: 136).clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                    Image(systemName: "play.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 50, height: 50).background(Color.jagPink.opacity(0.9), in: Circle()).neon(.jagPink, radius: 10)
                    if featured {
                        VStack { HStack { Tag(text: "Highlight", color: .jagGold).padding(8); Spacer() }; Spacer() }
                    }
                }
                .frame(width: 236, height: 136)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(featured ? Color.jagGold.opacity(0.6) : Theme.line))
                Text(title(d)).font(.jagBody(13, weight: .semibold)).lineLimit(1).frame(width: 236, alignment: .leading)
                Text(Dates.pretty(d["date"].str)).font(.jagBody(11)).foregroundStyle(Color.jagMute)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct HighlightPlayer: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text((doc["title"].str.isEmpty ? (doc["caption"].str.isEmpty ? "Jaguars Video" : doc["caption"].str) : doc["title"].str).uppercased())
                    .font(.jagDisplay(17)).neon(.jagPink, radius: 8).lineLimit(1)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag)
            }
            MediaPlayerView(id: doc["asset"].str)
                .frame(minWidth: 760, minHeight: 430)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            if !doc["desc"].str.isEmpty { Text(doc["desc"].str).font(.jagBody(13.5)).foregroundStyle(Color.jagMute) }
            let who = hub.playerName(doc["pid"].str)
            HStack {
                if !who.isEmpty { Tag(text: who, color: .jagPink) }
                Text(Dates.pretty(doc["date"].str)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
        }
        .padding(20)
        .background(JagBackground())
        .preferredColorScheme(.dark)
    }
}

struct HighlightEditor: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.dismiss) var dismiss
    @State private var d: JSON = ["title": "", "desc": "", "pid": "", "date": .string(Dates.today), "ctx": "Jaguars", "link": "", "kind": "video"]
    @State private var file: URL?
    @State private var picking = false
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        VStack(spacing: 0) {
            Text("ADD HIGHLIGHT").font(.jagDisplay(18)).neon(.jagPink, radius: 8).padding(.top, 20)
            Form {
                TextField("Title", text: field($d, "title"))
                TextField("Description", text: field($d, "desc"), axis: .vertical).lineLimit(2...5)
                Picker("Player", selection: field($d, "pid")) {
                    Text("Whole team").tag("")
                    ForEach(hub.players.filter { $0["active"].bool }) { Text($0["name"].str).tag($0.key) }
                }
                DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
                LabeledContent("Video") {
                    HStack {
                        Text(file?.lastPathComponent ?? "None chosen").foregroundStyle(Color.jagMute).lineLimit(1)
                        Button("Choose…") { picking = true }.buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
                    }
                }
                if !message.isEmpty { Text(message).foregroundStyle(Color.jagGold) }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).font(.jagBody(13.5))
            HStack {
                if busy { ProgressView().controlSize(.small); Text("Uploading…").font(.jagBody(12)).foregroundStyle(Color.jagMute) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag)
                Button("Add Highlight") { Task { await save() } }.keyboardShortcut(.defaultAction).buttonStyle(.jagProminent)
                    .disabled(busy || file == nil || (d["title"]?.str ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 500, height: 430)
        .background(JagBackground())
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.movie]) { r in if case .success(let u) = r { file = u } }
    }

    func save() async {
        guard let url = file else { return }
        busy = true; defer { busy = false }
        let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { message = "Couldn't read that file."; return }
        if data.count > 100 * 1024 * 1024 { message = "That video is over 100 MB."; return }
        do {
            d["asset"] = .string(try await MediaStore.shared.add(data, type: MediaKind.type(for: url)))
            _ = hub.add("highlights", d)
            dismiss()
        } catch { message = "The upload didn't finish. Check the connection and try again." }
    }
}

// MARK: College

struct CollegeSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var addingDeadline = false
    @State private var addingCommit = false

    static let collegeCats = ["College applications", "Financial aid", "Testing (SAT/ACT)"]

    var commitments: [Doc] {
        hub.list("highlights").filter { $0["title"].str.localizedCaseInsensitiveContains("commit") }
            .sorted { $0["date"].str > $1["date"].str }
    }
    var deadlines: [Doc] {
        hub.list("reminders").filter { Self.collegeCats.contains($0["cat"].str) && $0["date"].str >= Dates.today }
            .sorted { $0["date"].str < $1["date"].str }
    }
    var classes: [(String, [Doc])] {
        Dictionary(grouping: hub.players.filter { $0["active"].bool && !$0["grad"].str.isEmpty }) { $0["grad"].str }
            .sorted { $0.key < $1.key }
    }

    static let links: [(String, String, String)] = [
        ("NCAA Eligibility Center", "https://web3.ncaa.org/ecwr3/", "checkmark.seal"),
        ("FAFSA", "https://studentaid.gov/h/apply-for-aid/fafsa", "dollarsign.circle"),
        ("SAT dates", "https://satsuite.collegeboard.org/sat/dates-deadlines", "pencil.and.list.clipboard"),
        ("CUNY admissions", "https://www.cuny.edu/admissions/undergraduate/", "building.columns"),
        ("NY TAP", "https://www.hesc.ny.gov/pay-for-college/financial-aid/types-of-financial-aid/nys-grants-scholarships-awards/tuition-assistance-program-tap.html", "graduationcap"),
        ("NAIA Eligibility", "https://play.mynaia.org/", "figure.basketball"),
    ]

    var body: some View {
        HomeSection(title: "College", icon: "graduationcap.fill", color: .jagCyan) {
            Button { addingCommit = true } label: { Label("Add Commitment", systemImage: "plus") }
                .buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
            Button { addingDeadline = true } label: { Label("Add Deadline", systemImage: "plus") }
                .buttonStyle(.jag(.jagCyan, compact: true))
        } content: {
            HStack(alignment: .top, spacing: 12) {
                column("Commitments", .jagGold) {
                    if commitments.isEmpty { empty("No commitments posted yet.") }
                    ForEach(commitments.prefix(4)) { c in
                        HStack(spacing: 10) {
                            MediaImage(id: c["asset"].str).frame(width: 46, height: 46).clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.jagGold.opacity(0.6)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c["title"].str).font(.jagBody(13, weight: .bold)).lineLimit(2)
                                Text(c["desc"].str).font(.jagBody(11.5)).foregroundStyle(Color.jagMute).lineLimit(2)
                            }
                        }
                    }
                }
                column("Upcoming deadlines", .jagPink) {
                    if deadlines.isEmpty { empty("No college deadlines coming up.") }
                    ForEach(deadlines.prefix(5)) { r in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(spacing: 0) {
                                Text((Dates.day(r["date"].str)?.formatted(.dateTime.month(.abbreviated)) ?? "").uppercased())
                                    .font(.jagKicker(8.5)).foregroundStyle(Color.jagPink)
                                Text(Dates.day(r["date"].str)?.formatted(.dateTime.day()) ?? "").font(.jagDisplay(16))
                            }
                            .frame(width: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r["title"].str).font(.jagBody(12.5, weight: .semibold)).lineLimit(2)
                                HStack(spacing: 6) {
                                    Text(r["cat"].str).font(.jagBody(10.5)).foregroundStyle(Color.jagMute)
                                    if let u = URL(string: r["link"].str), !r["link"].str.isEmpty {
                                        Link("Details", destination: u).font(.jagBody(10.5, weight: .semibold)).foregroundStyle(Color.jagCyan)
                                    }
                                }
                            }
                        }
                    }
                    if deadlines.count > 5 {
                        Button("All \(deadlines.count) in Reminders") { nav.section = .reminders }.buttonStyle(.plain)
                            .font(.jagBody(11.5, weight: .semibold)).foregroundStyle(Color.jagCyan)
                    }
                }
                column("Recruiting classes", .jagCyan) {
                    if classes.isEmpty { empty("Add graduation years on the Roster.") }
                    ForEach(classes, id: \.0) { year, kids in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("Class of \(year)").font(.jagNumber(17)).foregroundStyle(Color.jagCyan)
                                Spacer()
                                Text(yearsLeft(year)).font(.jagBody(10.5)).foregroundStyle(Color.jagMute)
                            }
                            Text(kids.map { $0["name"].str }.joined(separator: ", ")).font(.jagBody(11.5)).foregroundStyle(Color.jagInk.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(Self.links, id: \.0) { name, url, icon in
                    if let u = URL(string: url) {
                        Link(destination: u) {
                            Label(name, systemImage: icon).font(.jagBody(12, weight: .semibold))
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .overlay(Capsule().stroke(Color.jagCyan.opacity(0.5)))
                        }
                        .foregroundStyle(Color.jagCyan)
                    }
                }
            }
        }
        .sheet(isPresented: $addingDeadline) {
            SimplePostEditor(collection: "reminders", doc: nil, cats: Self.collegeCats, bodyKey: "details")
        }
        .sheet(isPresented: $addingCommit) { CommitmentEditor() }
    }

    func yearsLeft(_ year: String) -> String {
        guard let y = Int(year) else { return "" }
        let c = Calendar.current, now = Date()
        let senior = c.component(.year, from: now) + (c.component(.month, from: now) >= 8 ? 1 : 0)
        let left = y - senior
        switch left {
        case ..<0: return "Graduated"
        case 0: return "Seniors"
        case 1: return "Juniors"
        case 2: return "Sophomores"
        case 3: return "Freshmen"
        default: return "Grade \(12 - left)"
        }
    }

    func column<C: View>(_ title: String, _ c: Color, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Kicker(text: title, color: c)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard(padding: 14, radius: 18, accent: c)
    }

    func empty(_ t: String) -> some View { Text(t).font(.jagBody(12.5)).foregroundStyle(Color.jagMute) }
}

struct CommitmentEditor: View {
    @EnvironmentObject var hub: HubStore
    @State private var player = ""
    @State private var college = ""
    @State private var place = ""
    @State private var grad = ""
    @State private var date = Date()

    var body: some View {
        EditorSheet(title: "Add Commitment", saveTitle: "Post",
                    canSave: !player.trimmingCharacters(in: .whitespaces).isEmpty && !college.trimmingCharacters(in: .whitespaces).isEmpty,
                    onSave: save) {
            TextField("Player name", text: $player)
            TextField("College", text: $college)
            TextField("City, state (optional)", text: $place)
            TextField("Class of (optional)", text: $grad)
            DatePicker("Date", selection: $date, displayedComponents: .date)
        }
    }

    func save() {
        let lead = grad.isEmpty ? "" : "Class of \(grad). "
        let desc = lead + "Heading to \(college)" + (place.isEmpty ? "." : " in \(place).")
        _ = hub.add("highlights", ["title": .string("\(player) commits to \(college)"), "desc": .string(desc), "ctx": "Jaguars",
                                   "pid": "", "link": "", "asset": "", "kind": "image", "date": .string(Dates.iso.string(from: date))])
    }
}
