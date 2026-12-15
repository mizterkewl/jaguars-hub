import SwiftUI
import UniformTypeIdentifiers

// MARK: Roster

struct RosterView: View {
    @EnvironmentObject var hub: HubStore
    @State private var showInactive = false
    @State private var search = ""
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?

    var players: [Doc] {
        hub.players.filter { showInactive || $0["active"].bool }
            .filter { search.isEmpty || $0["name"].str.localizedCaseInsensitiveContains(search) || $0["school"].str.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        ScrollView {
            if players.isEmpty {
                EmptyState(icon: "person.3", title: "No players", message: "Add players with the + button.").frame(height: 400)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], spacing: 14) {
                ForEach(players) { p in
                    PlayerCard(p: p)
                        .opacity(p["active"].bool ? 1 : 0.5)
                        .onTapGesture(count: 2) { editing = p }
                        .contextMenu {
                            Button("Edit…") { editing = p }
                            Button(p["active"].bool ? "Mark Inactive" : "Mark Active") { hub.update(p.path) { $0["active"] = .bool(!p["active"].bool) } }
                            Divider()
                            Button("Delete", role: .destructive) { deleting = p }
                        }
                }
            }
            .padding(20)
        }
        .searchable(text: $search, prompt: "Search players")
        .jagPage("Roster", "\(hub.players.filter { $0["active"].bool }.count) active")
        .toolbar {
            Toggle("Show inactive", isOn: $showInactive).toggleStyle(.checkbox)
            Button { adding = true } label: { Label("Add Player", systemImage: "plus") }.keyboardShortcut("n")
        }
        .sheet(isPresented: $adding) { PlayerEditor(doc: nil) }
        .sheet(item: $editing) { PlayerEditor(doc: $0) }
        .confirmDelete("this player", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }
}

struct PlayerCard: View {
    let p: Doc
    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Avatar(name: p["name"].str, photo: p["photo"].str, size: 96)
                if !p["num"].str.isEmpty {
                    Text("#\(p["num"].str)").font(.jagBody(11.5, weight: .bold)).padding(5)
                        .background(Color.jagPink, in: Capsule()).foregroundStyle(.white)
                }
            }
            Text(p["name"].str).font(.jagBody(15, weight: .semibold)).lineLimit(1)
            Text([p["pos"].str, p["ht"].str, p["wt"].str.isEmpty ? "" : p["wt"].str + " lb"].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.jagBody(12)).foregroundStyle(Color.jagMute)
            HStack(spacing: 6) {
                if !p["team"].str.isEmpty { Tag(text: p["team"].str) }
                if !p["grad"].str.isEmpty { Tag(text: "Class of \(p["grad"].str)", color: .jagGold) }
            }
            if !p["school"].str.isEmpty { Text(p["school"].str).font(.jagBody(10.5)).foregroundStyle(Color.jagMute).lineLimit(1) }
        }
        .padding(16).frame(maxWidth: .infinity)
        .jagCard(padding: 0)
    }
}

struct PlayerEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    @State private var d: JSON = [:]
    @State private var uploading = false
    @State private var picking = false

    var body: some View {
        EditorSheet(title: doc == nil ? "New Player" : "Edit Player", canSave: (d["name"]?.str ?? "").count >= 2 && !uploading,
                    onSave: { if let doc { hub.save(doc.path, d) } else { hub.add("players", d) } }) {
            HStack {
                Avatar(name: d["name"]?.str ?? "", photo: d["photo"]?.str ?? "", size: 64)
                Button(uploading ? "Uploading…" : "Choose Photo…") { picking = true }.disabled(uploading)
                if !(d["photo"]?.str ?? "").isEmpty { Button("Remove") { d["photo"] = "" } }
            }
            TextField("Name", text: field($d, "name"))
            TextField("Number", text: field($d, "num"))
            Picker("Position", selection: field($d, "pos")) {
                ForEach(["", "PG", "SG", "SF", "PF", "C", "G", "F", "Wing"], id: \.self) { Text($0.isEmpty ? "—" : $0).tag($0) }
            }
            TextField("Height", text: field($d, "ht"))
            TextField("Weight", text: field($d, "wt"))
            TextField("Team", text: field($d, "team"))
            TextField("Graduation year", text: field($d, "grad"))
            TextField("School", text: field($d, "school"))
            Picker("Level", selection: field($d, "lvl")) { ForEach(["High school", "Middle school"], id: \.self) { Text($0).tag($0) } }
            Toggle("Active", isOn: boolField($d, "active"))
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { r in
            guard case .success(let url) = r else { return }
            uploading = true
            Task {
                defer { uploading = false }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                do { d["photo"] = .string(try await MediaStore.shared.add(data, type: MediaKind.type(for: url))) }
                catch { hub.errorText = "The photo was saved on this Mac but didn't upload. Check the connection and try again." }
            }
        }
        .onAppear {
            d = doc?.data ?? ["name": "", "num": "", "pos": "", "ht": "", "wt": "", "team": "16U", "grad": "", "school": "",
                              "lvl": "High school", "photo": "", "active": true]
        }
    }
}

// MARK: Box score maths (same rules as the web version)

enum Box {
    static let keys = ["min", "fgm", "fga", "tpm", "tpa", "ftm", "fta", "oreb", "dreb", "ast", "stl", "blk", "tov", "pf"]
    static let labels = ["min": "MIN", "fgm": "FGM", "fga": "FGA", "tpm": "3PM", "tpa": "3PA", "ftm": "FTM", "fta": "FTA",
                         "oreb": "OREB", "dreb": "DREB", "ast": "AST", "stl": "STL", "blk": "BLK", "tov": "TO", "pf": "PF"]
    static func n(_ l: JSON, _ k: String) -> Int { l[k]?.int ?? 0 }
    static func pts(_ l: JSON) -> Int { 2 * n(l, "fgm") + n(l, "tpm") + n(l, "ftm") }
    static func reb(_ l: JSON) -> Int { n(l, "oreb") + n(l, "dreb") }
}

/// Game types: tournament games count toward real season stats; scrimmages are tracked separately.
enum Games {
    static let kinds = ["Tournament", "Scrimmage"]
    /// Games saved before types existed count as tournament games.
    static func kind(_ g: JSON) -> String { g["kind"]?.str == "Scrimmage" ? "Scrimmage" : "Tournament" }
}

// MARK: Games

struct GamesView: View {
    @EnvironmentObject var hub: HubStore
    @State private var selection: String?
    @State private var adding = false
    @State private var deleting: Doc?

    var games: [Doc] { hub.list("games").sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) } }

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                if games.isEmpty { Text("No games yet. Add one with +.").foregroundStyle(Color.jagMute) }
                ForEach(games) { g in
                    let us = g["us"].int, them = g["them"].int
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("vs \(g["opp"].str)").font(.jagBody(14, weight: .semibold))
                            Spacer()
                            Tag(text: Games.kind(g.data), color: Games.kind(g.data) == "Scrimmage" ? .jagBlue : .jagGold)
                            if g["live"].bool { Tag(text: "LIVE", color: .red) }
                            Text("\(us)–\(them)").monospacedDigit().fontWeight(.bold)
                                .foregroundStyle(us > them ? Color.green : us < them ? Color.red : Color.jagMute)
                        }
                        Text([Dates.pretty(g["date"].str), g["label"].str, g["event"].str].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.jagBody(12)).foregroundStyle(Color.jagMute)
                    }
                    .padding(.vertical, 3).tag(g.path)
                    .contextMenu { Button("Delete Game", role: .destructive) { deleting = g } }
                }
            }
            .frame(minWidth: 240, idealWidth: 280, maxWidth: 360)
            Group {
                if let s = selection, hub.docs[s] != nil { BoxScoreEditor(path: s).id(s) }
                else { EmptyState(icon: "sportscourt", title: "Pick a game", message: "Select a game to see or enter its box score.") }
            }
            .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
        }
        .jagPage("Games & Box Scores")
        .toolbar { Button { adding = true } label: { Label("New Game", systemImage: "plus") }.keyboardShortcut("n") }
        .sheet(isPresented: $adding) { GameEditor(doc: nil) { selection = $0 } }
        .confirmDelete("this game and its box score", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path); if selection == d.path { selection = nil } }
        }
        .onAppear { if selection == nil { selection = games.first?.path } }
    }
}

struct GameEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    var created: (String) -> Void = { _ in }
    @State private var d: JSON = [:]
    var body: some View {
        EditorSheet(title: doc == nil ? "New Game" : "Game Details", canSave: !(d["opp"]?.str ?? "").isEmpty, onSave: {
            if let doc { hub.save(doc.path, d) } else { created("games/" + hub.add("games", d)) }
        }) {
            TextField("Opponent", text: field($d, "opp"))
            DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
            TextField("Team (e.g. 16U)", text: field($d, "label"))
            Picker("Site", selection: field($d, "site")) { ForEach(["Home", "Away", "Neutral"], id: \.self) { Text($0).tag($0) } }
            TextField("Event or tournament", text: field($d, "event"))
            Picker("Played for", selection: field($d, "ctx")) { ForEach(["Jaguars", "High school"], id: \.self) { Text($0).tag($0) } }
            Picker("Game type", selection: Binding(get: { Games.kind(d) }, set: { d["kind"] = .string($0) })) {
                ForEach(Games.kinds, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .onAppear {
            d = doc?.data ?? ["date": .string(Dates.today), "ctx": "Jaguars", "kind": "Tournament", "label": "", "opp": "", "site": "Home", "event": "",
                              "us": 0, "them": 0, "box": [:]]
        }
    }
}

struct BoxScoreEditor: View {
    @EnvironmentObject var hub: HubStore
    let path: String
    @State private var details = false
    @State private var adding = false

    var game: JSON { hub.docs[path] ?? [:] }
    var box: [String: JSON] { game["box"]?.object ?? [:] }
    var lines: [(pid: String, name: String, num: String)] {
        box.keys.map { (pid: $0, name: hub.playerName($0).isEmpty ? "Former player" : hub.playerName($0), num: hub.docs["players/" + $0]?["num"]?.str ?? "") }
            .sorted { (Int($0.num) ?? 999, $0.name) < (Int($1.num) ?? 999, $1.name) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 20) {
                    VStack(alignment: .leading) {
                        Text("Jaguars vs \(game["opp"]?.str ?? "")").font(.jagDisplay(24))
                        Text([Dates.pretty(game["date"]?.str ?? ""), game["site"]?.str ?? "", game["event"]?.str ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .foregroundStyle(Color.jagMute)
                    }
                    Spacer()
                    scoreStepper("Jaguars", "us")
                    Text("–").font(.largeTitle)
                    scoreStepper(game["opp"]?.str ?? "Them", "them")
                }
                if game["live"]?.bool == true {
                    HStack {
                        Label("This game was scored live in the old app.", systemImage: "dot.radiowaves.left.and.right")
                        Button("Mark Final") { hub.update(path) { $0["live"] = false } }
                    }.font(.jagBody(13)).foregroundStyle(Color.jagMute)
                }
                Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Text("Player").gridColumnAlignment(.leading)
                        ForEach(Box.keys, id: \.self) { Text(Box.labels[$0]!).frame(width: 44) }
                        Text("PTS").frame(width: 40).foregroundStyle(Color.jagPink)
                        Text("")
                    }
                    .font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute)
                    Divider()
                    ForEach(lines, id: \.pid) { l in
                        GridRow {
                            Text((l.num.isEmpty ? "" : "#\(l.num) ") + l.name).lineLimit(1).frame(minWidth: 130, alignment: .leading)
                            ForEach(Box.keys, id: \.self) { k in
                                TextField("0", value: stat(l.pid, k), format: .number)
                                    .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 44)
                            }
                            Text("\(Box.pts(box[l.pid] ?? [:]))").bold().monospacedDigit().foregroundStyle(Color.jagPink).frame(width: 40)
                            Button { hub.update(path) { g in var b = g["box"]?.object ?? [:]; b[l.pid] = nil; g["box"] = .object(b) } } label: {
                                Image(systemName: "minus.circle")
                            }.buttonStyle(.borderless).help("Remove from this game")
                        }
                    }
                    Divider()
                    GridRow {
                        Text("Team").bold()
                        ForEach(Box.keys, id: \.self) { k in Text("\(box.values.reduce(0) { $0 + Box.n($1, k) })").frame(width: 44) }
                        Text("\(box.values.reduce(0) { $0 + Box.pts($1) })").bold().foregroundStyle(Color.jagPink).frame(width: 40)
                        Text("")
                    }.monospacedDigit()
                }
                HStack {
                    Menu("Add Player") {
                        ForEach(hub.players.filter { $0["active"].bool && box[$0.key] == nil }) { p in
                            Button(p["name"].str) { addLine(p.key) }
                        }
                        Divider()
                        Button("Add All Active Players") { hub.players.filter { $0["active"].bool }.forEach { addLine($0.key) } }
                    }.fixedSize()
                    Button("Set Score from Box") {
                        let total = box.values.reduce(0) { $0 + Box.pts($1) }
                        hub.update(path) { $0["us"] = .n(total) }
                    }
                    Spacer()
                    Button("Game Details…") { details = true }
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $details) { GameEditor(doc: hub.doc(path)) }
    }

    func scoreStepper(_ label: String, _ key: String) -> some View {
        VStack {
            Text(label).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
            TextField("0", value: Binding(get: { game[key]?.int ?? 0 }, set: { v in hub.update(path) { $0[key] = .n(max(0, v)) } }), format: .number)
                .font(.system(size: 34, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
                .textFieldStyle(.plain).frame(width: 80)
        }
    }

    func stat(_ pid: String, _ k: String) -> Binding<Int> {
        Binding(get: { Box.n(box[pid] ?? [:], k) }, set: { v in
            hub.update(path) { g in
                var b = g["box"]?.object ?? [:]
                var line = b[pid] ?? [:]
                line[k] = .n(max(0, v))
                b[pid] = line
                g["box"] = .object(b)
            }
        })
    }

    func addLine(_ pid: String) {
        hub.update(path) { g in var b = g["box"]?.object ?? [:]; if b[pid] == nil { b[pid] = [:] }; g["box"] = .object(b) }
    }
}

// MARK: Season stats

struct StatsView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var ctx = "Jaguars"
    @State private var kind = "Tournament"
    @State private var sort: KeyPath<Line, Double> = \Line.ppg

    struct Line: Identifiable {
        let id: String, name: String
        var gp = 0, pts = 0, reb = 0, ast = 0, stl = 0, blk = 0, fgm = 0, fga = 0, tpm = 0, tpa = 0, ftm = 0, fta = 0, tov = 0
        func per(_ v: Int) -> Double { gp == 0 ? 0 : Double(v) / Double(gp) }
        var ppg: Double { per(pts) }; var rpg: Double { per(reb) }; var apg: Double { per(ast) }
        var spg: Double { per(stl) }; var bpg: Double { per(blk) }
        func pct(_ m: Int, _ a: Int) -> String { a == 0 ? "–" : String(format: "%.0f%%", Double(m) * 100 / Double(a)) }
    }

    var lines: [Line] {
        var m: [String: Line] = [:]
        for g in games {
            for (pid, l) in g["box"].object {
                var t = m[pid] ?? Line(id: pid, name: hub.playerName(pid).isEmpty ? "Former player" : hub.playerName(pid))
                t.gp += 1; t.pts += Box.pts(l); t.reb += Box.reb(l)
                t.ast += Box.n(l, "ast"); t.stl += Box.n(l, "stl"); t.blk += Box.n(l, "blk"); t.tov += Box.n(l, "tov")
                t.fgm += Box.n(l, "fgm"); t.fga += Box.n(l, "fga"); t.tpm += Box.n(l, "tpm"); t.tpa += Box.n(l, "tpa")
                t.ftm += Box.n(l, "ftm"); t.fta += Box.n(l, "fta")
                m[pid] = t
            }
        }
        // Fill out the active roster so every player has a row, ready for stats.
        if ctx != "High school" {
            for p in hub.players where p["active"].bool && m[p.key] == nil { m[p.key] = Line(id: p.key, name: p["name"].str) }
        }
        return m.values.sorted { ($0[keyPath: sort], $0.gp, $1.name) > ($1[keyPath: sort], $1.gp, $0.name) }
    }

    var games: [Doc] {
        hub.list("games").filter { !$0["live"].bool && (ctx == "All" || $0["ctx"].str == ctx) && (kind == "All" || Games.kind($0.data) == kind) }
    }

    var body: some View {
        let ls = lines
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summary
                if games.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "info.circle").foregroundStyle(Color.jagCyan)
                        Text(kind == "Scrimmage"
                             ? "No scrimmage box scores yet. Scrimmage stats stay separate from tournament stats."
                             : "No \(kind == "All" ? "" : "tournament ")box scores yet. The roster is ready below; numbers fill in as you finish box scores in Games & Box Scores.")
                            .font(.jagBody(13)).foregroundStyle(Color.jagMute)
                        Spacer()
                        Button { nav.section = .games } label: { Label("Games & Box Scores", systemImage: "sportscourt") }
                            .buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
                    }
                    .jagCard(padding: 14, radius: 16)
                }
                if ls.isEmpty {
                    EmptyState(icon: "chart.bar.xaxis", title: "No stats yet", message: "High school box scores will show here.").frame(height: 300)
                } else {
                    if !games.isEmpty {
                        HStack(alignment: .top, spacing: 14) {
                            leader("Points", ls, \.ppg); leader("Rebounds", ls, \.rpg); leader("Assists", ls, \.apg); leader("Steals", ls, \.spg)
                        }
                    }
                    Card(title: "\(kind == "All" ? "All games" : kind + " stats") · per game", icon: "tablecells") {
                        Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                            GridRow {
                                Text("Player").gridColumnAlignment(.leading)
                                Text("GP"); sortHeader("PPG", \.ppg); sortHeader("RPG", \.rpg); sortHeader("APG", \.apg)
                                sortHeader("SPG", \.spg); sortHeader("BPG", \.bpg); Text("FG%"); Text("3P%"); Text("FT%")
                            }.font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute)
                            Divider()
                            ForEach(ls) { l in
                                GridRow {
                                    HStack(spacing: 8) {
                                        Text(hub.docs["players/" + l.id]?["num"]?.str.isEmpty == false ? "#" + (hub.docs["players/" + l.id]?["num"]?.str ?? "") : "")
                                            .font(.jagNumber(13)).foregroundStyle(Color.jagMute).frame(width: 28, alignment: .leading)
                                        Text(l.name).lineLimit(1).foregroundStyle(l.gp == 0 ? Color.jagMute : Color.jagInk)
                                    }
                                    Text("\(l.gp)")
                                    Text(String(format: "%.1f", l.ppg)).bold().foregroundStyle(Color.jagPink)
                                    Text(String(format: "%.1f", l.rpg)); Text(String(format: "%.1f", l.apg))
                                    Text(String(format: "%.1f", l.spg)); Text(String(format: "%.1f", l.bpg))
                                    Text(l.pct(l.fgm, l.fga)); Text(l.pct(l.tpm, l.tpa)); Text(l.pct(l.ftm, l.fta))
                                }.monospacedDigit()
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .jagPage("Season Stats", kind == "All" ? "All games" : kind + " games")
        .toolbar {
            ToolbarItemGroup {
                Picker("Game type", selection: $kind) { Text("Tournament").tag("Tournament"); Text("Scrimmage").tag("Scrimmage"); Text("All").tag("All") }
                    .pickerStyle(.segmented).fixedSize()
                Picker("Played for", selection: $ctx) { Text("Jaguars").tag("Jaguars"); Text("High school").tag("High school"); Text("All").tag("All") }
            }
        }
    }

    /// Record and scoring for the games in view, with tournament and scrimmage side by side.
    var summary: some View {
        func rec(_ gs: [Doc]) -> (String, String) {
            let w = gs.filter { $0["us"].int > $0["them"].int }.count, l = gs.filter { $0["us"].int < $0["them"].int }.count
            let pf = gs.isEmpty ? "—" : String(format: "%.1f", Double(gs.map { $0["us"].int }.reduce(0, +)) / Double(gs.count))
            return ("\(w)-\(l)", pf)
        }
        let base = hub.list("games").filter { !$0["live"].bool && (ctx == "All" || $0["ctx"].str == ctx) }
        let t = base.filter { Games.kind($0.data) == "Tournament" }, sc = base.filter { Games.kind($0.data) == "Scrimmage" }
        let (tr, tp) = rec(t), (sr, sp) = rec(sc)
        return HStack(spacing: 12) {
            GlowStat(value: tr, label: "Tournament record", color: .jagGold).jagCard(padding: 14, radius: 18, accent: kind != "Scrimmage" ? .jagGold : nil)
            GlowStat(value: tp, label: "Tournament pts / game", color: .jagPink).jagCard(padding: 14, radius: 18)
            GlowStat(value: "\(t.count)", label: "Tournament games", color: .jagGold).jagCard(padding: 14, radius: 18)
            GlowStat(value: sr, label: "Scrimmage record", color: .jagBlue).jagCard(padding: 14, radius: 18, accent: kind != "Tournament" ? .jagBlue : nil)
            GlowStat(value: sp, label: "Scrimmage pts / game", color: .jagCyan).jagCard(padding: 14, radius: 18)
            GlowStat(value: "\(sc.count)", label: "Scrimmages", color: .jagBlue).jagCard(padding: 14, radius: 18)
        }
    }

    func sortHeader(_ t: String, _ k: KeyPath<Line, Double>) -> some View {
        Button(t) { sort = k }.buttonStyle(.plain).foregroundStyle(sort == k ? Color.jagPink : Color.jagMute)
    }

    func leader(_ title: String, _ ls: [Line], _ k: KeyPath<Line, Double>) -> some View {
        let top = ls.sorted { $0[keyPath: k] > $1[keyPath: k] }.prefix(3)
        let maxV = max(top.first?[keyPath: k] ?? 1, 0.1)
        return Card(title: title, icon: "trophy") {
            ForEach(Array(top)) { l in
                VStack(alignment: .leading, spacing: 3) {
                    HStack { Text(l.name).lineLimit(1); Spacer(); Text(String(format: "%.1f", l[keyPath: k])).bold().monospacedDigit() }
                    GeometryReader { g in
                        Capsule().fill(Color.jagPink.opacity(0.8)).frame(width: g.size.width * l[keyPath: k] / maxV)
                    }.frame(height: 5)
                }
            }
        }
    }
}
