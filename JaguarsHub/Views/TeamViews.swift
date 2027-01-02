import SwiftUI
import UniformTypeIdentifiers

// MARK: Roster

struct RosterView: View {
    @Environment(\.isCompact) private var compact
    @EnvironmentObject var hub: HubStore
    @State private var showInactive = false
    @State private var search = ""
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    @State private var team = "All"
    @State private var addingTeam = false
    @State private var fillingTeam = false
    @State private var removingTeam: Doc?
    @State private var group = "All"
    @State private var sort = "Name"

    static let groups: [(String, String, Color)] = [("All", "person.3.fill", .jagInk), ("Guards", "figure.basketball", .jagPink),
                                                   ("Forwards", "figure.run", .jagCyan), ("Centers", "figure.stand", .jagGold)]
    static let sorts = ["Name", "Number", "Class", "HS points", "Height"]

    var teams: [String] { ["All"] + hub.teams(of: hub.players.filter { showInactive || $0["active"].bool }) }

    func inGroup(_ p: Doc) -> Bool {
        let pos = p["pos"].str.uppercased()
        switch group {
        case "Guards": return pos.contains("G") || pos == "WING"
        case "Forwards": return pos.contains("F") || pos == "WING"
        case "Centers": return pos.contains("C")
        default: return true
        }
    }

    var players: [Doc] {
        let list = hub.players.filter { showInactive || $0["active"].bool }
            .filter { team == "All" || HubStore.teamKey($0["team"].str) == HubStore.teamKey(team) }
            .filter(inGroup)
            .filter { search.isEmpty || $0["name"].str.localizedCaseInsensitiveContains(search) || $0["school"].str.localizedCaseInsensitiveContains(search) }
        switch sort {
        case "Number": return list.sorted { (Int($0["num"].str) ?? 999) < (Int($1["num"].str) ?? 999) }
        case "Class": return list.sorted { ($0["grad"].str.isEmpty ? "9999" : $0["grad"].str) < ($1["grad"].str.isEmpty ? "9999" : $1["grad"].str) }
        case "HS points": return list.sorted { (RosterStats.hs(hub, $0.key)?.ppg ?? -1) > (RosterStats.hs(hub, $1.key)?.ppg ?? -1) }
        case "Height": return list.sorted { RosterStats.inches($0["ht"].str) > RosterStats.inches($1["ht"].str) }
        default: return list
        }
    }

    struct TeamSection: Identifiable {
        let id: String   // the team's key, empty for players who aren't on a team
        let name: String
        let players: [Doc]
    }

    /// The players grouped by team, in the same order as the team buttons. Teams with nobody to show are left out,
    /// and players without a team come last.
    func teamSections(_ shown: [Doc]) -> [TeamSection] {
        let byTeam = Dictionary(grouping: shown) { HubStore.teamKey($0["team"].str) }
        let named = teams.dropFirst().map { (HubStore.teamKey($0), $0) }.filter { !$0.0.isEmpty }
        return (named + [("", "No team")]).compactMap { key, name in
            byTeam[key].map { TeamSection(id: key, name: name, players: $0) }
        }
    }

    var body: some View {
        let shown = players
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 16 : 20) {
                summary
                VideoHighlightsSection()
                filters(count: shown.count)
                if shown.isEmpty {
                    emptyRoster
                        .frame(height: 320)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 158 : 230), spacing: compact ? 12 : 18)], spacing: compact ? 12 : 18) {
                        if team == "All" {
                            let sections = teamSections(shown)
                            ForEach(sections) { s in
                                SwiftUI.Section {
                                    ForEach(s.players) { card($0) }
                                } header: {
                                    teamHeader(s).padding(.top, s.id == sections.first?.id ? 0 : compact ? 12 : 18)
                                }
                            }
                        } else {
                            ForEach(shown) { card($0) }
                        }
                    }
                }
            }
            .pagePadding()
            .fitScreenWidth()
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: shown.map(\.key))
        }
        .navigationDestination(for: PlayerRef.self) { PlayerProfileView(pid: $0.id).compactWhenNarrow() }
        .searchable(text: $search, prompt: "Search players or schools")
        .jagPage("Roster", "\(hub.players.filter { $0["active"].bool }.count) active")
        .toolbar {
            Toggle("Show inactive", isOn: $showInactive).checkboxToggle()
            Button { adding = true } label: { Label("Add Player", systemImage: "plus") }.keyboardShortcut("n").coachOnly()
        }
        .sheet(isPresented: $adding) { PlayerEditor(doc: nil, team: team == "All" ? HubStore.builtInTeams[0] : team) }
        .sheet(isPresented: $fillingTeam) { TeamPlayersSheet(team: team) }
        .newTeamAlert(isPresented: $addingTeam) { team = $0 }
        .confirmDelete("the team \(removingTeam?["name"].str ?? "")", isPresented: Binding(get: { removingTeam != nil }, set: { if !$0 { removingTeam = nil } })) {
            if let t = removingTeam { hub.delete(t.path); team = "All" }
        }
        .sheet(item: $editing) { PlayerEditor(doc: $0) }
        .confirmDelete("this player", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.deletePlayer(d) }
        }
    }

    func card(_ p: Doc) -> some View {
        NavigationLink(value: PlayerRef(id: p.key)) { RosterCard(p: p) }
            .buttonStyle(RosterCardPress())
            .help("Open \(p["name"].str)'s page")
            .contextMenu {
                if hub.role.isCoach {
                    Button("Edit…") { editing = p }
                    Button(p["active"].bool ? "Mark Inactive" : "Mark Active") { hub.update(p.path) { $0["active"] = .bool(!p["active"].bool) } }
                    Divider()
                    Button("Delete", role: .destructive) { deleting = p }
                }
            }
    }

    func teamHeader(_ s: TeamSection) -> some View {
        let c = s.id.isEmpty ? Color.jagMute : RosterCard.accent(s.name)
        return HStack(spacing: 10) {
            Image(systemName: "flag.fill").font(.system(size: compact ? 15 : 17, weight: .bold)).foregroundStyle(c).neon(c, radius: 8)
            Text(s.name.uppercased()).font(.jagDisplay(compact ? 17 : 21)).foregroundStyle(Color.jagInk)
                .lineLimit(1).minimumScaleFactor(0.7)
            Rectangle().fill(c.opacity(0.35)).frame(height: 1)
            Text("\(s.players.count) player\(s.players.count == 1 ? "" : "s")")
                .font(.jagBody(12.5, weight: .semibold)).foregroundStyle(Color.jagMute).fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    var emptyRoster: some View {
        let teamIsEmpty = team != "All" && !hub.players.contains {
            (showInactive || $0["active"].bool) && HubStore.teamKey($0["team"].str) == HubStore.teamKey(team)
        }
        let coachHint = hub.role.isCoach ? "Use the Add players button above to put players on this team." : "Players will show here once they join."
        return EmptyState(icon: "person.3", title: teamIsEmpty ? "No \(team) players yet" : hub.players.isEmpty ? "No players" : "No matches",
                          message: teamIsEmpty ? coachHint : hub.players.isEmpty ? (hub.role.isCoach ? "Add players with the + button." : coachHint) : "Try another team, position or search.")
    }

    // MARK: Summary

    var summary: some View {
        let active = hub.players.filter { $0["active"].bool }
        let leader = active.compactMap { p in RosterStats.hs(hub, p.key).map { (p, $0) } }.max { $0.1.ppg < $1.1.ppg }
        let tallest = active.max { RosterStats.inches($0["ht"].str) < RosterStats.inches($1["ht"].str) }
        return TileRow(spacing: 12, compactColumns: 2) {
            summaryTile("Active players", "\(active.count)", "person.3.fill", .jagPink, nil)
            summaryTile("Teams", "\(hub.teams(of: active).count)", "flag.fill", .jagCyan, nil)
            summaryTile(compact ? "HS scorer" : "Top HS scorer", leader.map { "\(firstName($0.0)) · \(String(format: "%.1f", $0.1.ppg))" } ?? "—",
                        "flame.fill", .jagGold, leader?.0)
            summaryTile("Tallest", tallest.map { "\(firstName($0)) · \($0["ht"].str)" } ?? "—", "ruler.fill", .jagGreen, tallest)
        }
    }

    func firstName(_ p: Doc) -> String { String(p["name"].str.split(separator: " ").first ?? "") }

    @ViewBuilder func summaryTile(_ label: String, _ value: String, _ icon: String, _ c: Color, _ player: Doc?) -> some View {
        let tile = HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: compact ? 15 : 18, weight: .bold)).foregroundStyle(c)
                .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                .background(c.opacity(0.15), in: RoundedRectangle(cornerRadius: 12)).neon(c, radius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(.jagNumber(compact ? 18 : 22)).foregroundStyle(Color.jagTitle).lineLimit(1).minimumScaleFactor(0.6)
                Text(label.uppercased()).font(.jagKicker(compact ? 8 : 9)).tracking(1).foregroundStyle(Color.jagMute).lineLimit(1)
            }
            Spacer(minLength: 0)
            if player != nil { Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(c.opacity(0.8)) }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [c.opacity(0.14), c.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(c.opacity(0.35)))
        if let player {
            NavigationLink(value: PlayerRef(id: player.key)) { tile }.buttonStyle(RosterCardPress())
        } else { tile }
    }

    // MARK: Filters

    func filters(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                FlowRow(spacing: 8) {
                    ForEach(Self.groups, id: \.0) { name, icon, c in chip(name, icon, c, on: group == name) { group = name } }
                }
                Spacer(minLength: 8)
                Menu {
                    Picker("Sort by", selection: $sort) { ForEach(Self.sorts, id: \.self) { Text($0).tag($0) } }
                } label: {
                    Label(compact ? sort : "Sort: \(sort)", systemImage: "arrow.up.arrow.down")
                        .font(.jagBody(12.5, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Theme.wash(0.06), in: Capsule())
                        .overlay(Capsule().stroke(Theme.line))
                }
                .menuStyle(.button).buttonStyle(.plain).fixedSize()
            }
            FlowRow(spacing: 8) {
                ForEach(teams, id: \.self) { t in
                    chip(t == "All" ? "All teams" : t, "flag.fill", .jagBlue, on: team == t) { team = t }
                        .contextMenu {
                            if hub.role.isCoach, let d = hub.removableTeam(t) {
                                Button("Remove Team", role: .destructive) { removingTeam = d }
                            }
                        }
                }
                chip("Add team", "plus", .jagGreen, on: false) { addingTeam = true }.coachOnly()
            }
            if team != "All" {
                Button { fillingTeam = true } label: { Label("Add players to \(team)", systemImage: "person.badge.plus") }
                    .buttonStyle(.jag(.jagPink, compact: true)).coachOnly()
            }
            Text("\(count) player\(count == 1 ? "" : "s") · tap a card to open their page")
                .font(.jagBody(12)).foregroundStyle(Color.jagMute)
        }
    }

    func chip(_ title: String, _ icon: String, _ c: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Label(title, systemImage: icon)
                .font(.jagBody(12.5, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(on ? Color.white : c == .jagInk ? Color.jagInk : c)
                .background(on ? (c == .jagInk ? Color.jagPink : c).opacity(0.85) : c.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(on ? Color.clear : c.opacity(0.4)))
                .glow(color: on ? (c == .jagInk ? Color.jagPink : c).opacity(0.6) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
    }
}

/// Stat previews shown on roster cards.
@MainActor enum RosterStats {
    struct HS { let season: String; let gp: Int; let ppg: Double }
    static func hs(_ hub: HubStore, _ pid: String) -> HS? {
        guard let (season, l) = (hub.doc("hsstats/" + pid)?["seasons"].object ?? [:]).max(by: { $0.key < $1.key }) else { return nil }
        let gp = l["gp"]?.int ?? 0
        return HS(season: season, gp: gp, ppg: gp > 0 ? Double(l["pts"]?.int ?? 0) / Double(gp) : 0)
    }
    static func jaguars(_ hub: HubStore, _ pid: String) -> (gp: Int, ppg: Double) {
        let lines = hub.list("games").filter { !$0["live"].bool && $0["ctx"].str != "High school" && Games.kind($0.data) == "Tournament" }
            .compactMap { $0["box"].object[pid] }
        let pts = lines.reduce(0) { $0 + Box.pts($1) }
        return (lines.count, lines.isEmpty ? 0 : Double(pts) / Double(lines.count))
    }
    /// "6'2", "5-10" or "74" → inches, for sorting.
    nonisolated static func inches(_ s: String) -> Int {
        let n = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        if n.count >= 2 { return n[0] * 12 + n[1] }
        if let f = n.first { return f < 9 ? f * 12 : f }
        return 0
    }
}

/// Cards sink a little when pressed.
struct RosterCardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct RosterCard: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    let p: Doc
    @State private var hover = false

    var accent: Color { Self.accent(p["team"].str) }

    /// Each team's color, on its cards and its heading.
    static func accent(_ team: String) -> Color {
        let t = team.uppercased()
        if t.contains("POST") { return .jagPurple }
        if t.contains("17") { return .jagCyan }
        if t.contains("15") { return .jagGold }
        if t.contains("14") || t.contains("13") { return .jagGreen }
        return .jagPink
    }

    var body: some View {
        let hs = RosterStats.hs(hub, p.key)
        let jag = RosterStats.jaguars(hub, p.key)
        let active = p["active"].bool
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [accent.opacity(hover ? 0.55 : 0.35), accent.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: compact ? 64 : 78)
                if !p["num"].str.isEmpty {
                    Text(p["num"].str).font(.jagDisplay(compact ? 40 : 52)).foregroundStyle(Color.jagTitle.opacity(hover ? 0.28 : 0.14))
                        .padding(.trailing, 12).padding(.top, 2)
                }
                if !active {
                    Text("INACTIVE").font(.jagKicker(8.5)).tracking(1).foregroundStyle(Color.jagMute)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(Theme.labelBacking(0.5), in: Capsule())
                        .padding(8).frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            Avatar(name: p["name"].str, photo: p["photo"].str, size: compact ? 86 : 108)
                .scaleEffect(hover ? 1.06 : 1)
                .padding(.top, compact ? -46 : -58)
            VStack(spacing: 6) {
                Text(p["name"].str).font(.jagBody(compact ? 14.5 : 16.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(Color.jagTitle)
                Text([p["pos"].str, p["ht"].str, p["wt"].str.isEmpty ? "" : p["wt"].str + " lb"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.jagBody(compact ? 11.5 : 12.5)).foregroundStyle(Color.jagMute).lineLimit(1)
                HStack(spacing: 6) {
                    if !p["team"].str.isEmpty { Tag(text: p["team"].str, color: accent) }
                    if !p["grad"].str.isEmpty { Tag(text: compact ? "'" + p["grad"].str.suffix(2) : "Class of \(p["grad"].str)", color: .jagGold) }
                }
                if !p["school"].str.isEmpty && !compact {
                    Label(p["school"].str, systemImage: "building.columns").font(.jagBody(11)).foregroundStyle(Color.jagMute).lineLimit(1)
                }
            }
            .padding(.horizontal, 10).padding(.top, 8)
            HStack(spacing: 0) {
                mini(hs.map { String(format: "%.1f", $0.ppg) } ?? "—", "HS PPG", .jagGold)
                Rectangle().fill(Theme.line).frame(width: 1, height: 26)
                mini(jag.gp > 0 ? String(format: "%.1f", jag.ppg) : "—", "JAG PPG", .jagPink)
                Rectangle().fill(Theme.line).frame(width: 1, height: 26)
                mini("\((hs?.gp ?? 0) + jag.gp)", "GAMES", .jagCyan)
            }
            .padding(.vertical, 8)
            .background(Theme.wash(0.035), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 10).padding(.top, 10)
            HStack(spacing: 6) {
                Text("View profile").font(.jagBody(12, weight: .semibold))
                Image(systemName: "arrow.right").font(.caption.bold()).offset(x: hover ? 4 : 0)
            }
            .foregroundStyle(hover ? Color.white : accent)
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(hover ? accent.opacity(0.75) : accent.opacity(0.1))
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(hover ? accent : Theme.line, lineWidth: hover ? 1.5 : 1))
        .glow(color: hover ? accent.opacity(0.45) : .black.opacity(0.25), radius: hover ? 18 : 6, y: hover ? 8 : 3)
        .offset(y: hover ? -4 : 0)
        .opacity(active ? 1 : 0.55)
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
    }

    func mini(_ value: String, _ label: String, _ c: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.jagNumber(compact ? 15 : 17)).foregroundStyle(value == "—" ? Color.jagMute : c)
            Text(label).font(.jagKicker(compact ? 7 : 7.5)).tracking(0.8).foregroundStyle(Color.jagMute).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct PlayerEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    var team = HubStore.builtInTeams[0]   // for a new player
    static func isPostGrad(_ team: String) -> Bool { HubStore.teamKey(team) == "postgrad" }
    @State private var d: JSON = [:]
    @State private var uploading = false
    @State private var picking = false

    /// A field that keeps its name visible once it's filled in (on iPhone the placeholder disappears).
    func labeled(_ label: String, _ prompt: String, _ key: String) -> some View {
        LabeledContent(label) {
            TextField(label, text: field($d, key), prompt: Text(prompt)).multilineTextAlignment(.trailing).labelsHidden()
        }
    }

    var body: some View {
        EditorSheet(title: doc == nil ? "New Player" : "Edit Player", canSave: (d["name"]?.str ?? "").count >= 2 && !uploading,
                    onSave: { hub.savePlayer(doc?.path, d) }) {
            HStack {
                Avatar(name: d["name"]?.str ?? "", photo: d["photo"]?.str ?? "", size: 64)
                Button(uploading ? "Uploading…" : "Choose Photo…") { picking = true }.disabled(uploading)
                if !(d["photo"]?.str ?? "").isEmpty { Button("Remove") { d["photo"] = "" } }
            }
            labeled("Name", "Full name", "name")
            labeled("Number", "e.g. 5", "num")
            labeled("Position", "e.g. PG, G/F", "pos")
            labeled("Height", "e.g. 6'1", "ht")
            labeled("Weight (lb)", "e.g. 165", "wt")
            TeamPicker(team: Binding(get: { d["team"]?.str ?? "" }, set: {
                d["team"] = .string($0)
                if Self.isPostGrad($0) { d["lvl"] = "Post grad" }
            }))
            labeled("Class (grad year)", "e.g. 2029", "grad")
            Toggle("Birth date known", isOn: Binding(get: { !(d["dob"]?.str ?? "").isEmpty },
                                                     set: { d["dob"] = .string($0 ? Dates.iso.string(from: Calendar.current.date(byAdding: .year, value: -15, to: Date()) ?? Date()) : "") }))
            if !(d["dob"]?.str ?? "").isEmpty {
                DatePicker("Birth date", selection: dateField($d, "dob"), in: ...Date(), displayedComponents: .date)
                if !PlayerProfileView.age(d["dob"]?.str ?? "").isEmpty { LabeledContent("Age", value: PlayerProfileView.age(d["dob"]?.str ?? "")) }
            }
            labeled("School", "High school name", "school")
            Picker("Level", selection: field($d, "lvl")) { ForEach(["High school", "Middle school", "Post grad"], id: \.self) { Text($0).tag($0) } }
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
            d = doc?.data ?? ["name": "", "num": "", "pos": "", "ht": "", "wt": "", "team": .string(team), "grad": "", "school": "",
                              "lvl": .string(Self.isPostGrad(team) ? "Post grad" : "High school"), "photo": "", "active": true]
            if let doc { d["dob"] = .string(hub.birthDate(doc.key)) }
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
    @EnvironmentObject var nav: Navigator
    @State private var selection: String?
    @State private var adding = false
    @State private var deleting: Doc?

    var games: [Doc] { hub.list("games").sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) } }

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                if games.isEmpty { Text(hub.role.isCoach ? "No games yet. Add one with +." : "No games yet.").foregroundStyle(Color.jagMute) }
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
                    .contextMenu { Button("Delete Game", role: .destructive) { deleting = g }.coachOnly() }
                }
            }
            .macFrame(minWidth: 240, idealWidth: 280, maxWidth: 360)
            Group {
                if let s = selection, hub.docs[s] != nil { BoxScoreEditor(path: s).id(s) }
                else { EmptyState(icon: "sportscourt", title: "Pick a game", message: hub.role.isCoach ? "Select a game to see or enter its box score." : "Select a game to see its box score.") }
            }
            .macFrame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
        }
        .jagPage("Games & Box Scores")
        .toolbar { Button { adding = true } label: { Label("New Game", systemImage: "plus") }.keyboardShortcut("n").coachOnly() }
        .sheet(isPresented: $adding) { GameEditor(doc: nil) { selection = $0 } }
        .confirmDelete("this game and its box score", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path); if selection == d.path { selection = nil } }
        }
        .onAppear {
            if let g = nav.game { selection = g; nav.game = nil }   // opened from the Schedule
            else if selection == nil { selection = games.first?.path }
        }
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
            TeamPicker(team: field($d, "label"))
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
    @Environment(\.isCompact) private var compact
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
                AdaptiveStack(spacing: compact ? 10 : 20, rowAlignment: .center) {
                    VStack(alignment: .leading) {
                        Text("Jaguars vs \(game["opp"]?.str ?? "")").font(.jagDisplay(24))
                        Text([Dates.pretty(game["date"]?.str ?? ""), game["site"]?.str ?? "", game["event"]?.str ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .foregroundStyle(Color.jagMute)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 20) {
                        scoreStepper("Jaguars", "us")
                        Text("–").font(.largeTitle)
                        scoreStepper(game["opp"]?.str ?? "Them", "them")
                    }
                }
                if game["live"]?.bool == true {
                    HStack {
                        Label("This game was scored live in the old app.", systemImage: "dot.radiowaves.left.and.right")
                        Button("Mark Final") { hub.update(path) { $0["live"] = false } }.coachOnly()
                    }.font(.jagBody(13)).foregroundStyle(Color.jagMute)
                }
                // The stats are wider than an iPhone or an upright iPad, so they scroll sideways while the names stay put.
                HStack(alignment: .top, spacing: 8) {
                    nameColumn
                    ScrollView(.horizontal) {
                        Grid(alignment: .trailing, horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                ForEach(Box.keys, id: \.self) { Text(Box.labels[$0]!).frame(width: 44) }
                                Text("PTS").frame(width: 40).foregroundStyle(Color.jagPink)
                                Text("")
                            }
                            .font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute).frame(height: headHeight)
                            Divider()
                            ForEach(lines, id: \.pid) { l in
                                GridRow {
                                    ForEach(Box.keys, id: \.self) { k in
                                        if hub.role.isCoach {
                                            TextField("0", value: stat(l.pid, k), format: .number)
                                                .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder).frame(width: 44)
                                        } else {
                                            Text("\(Box.n(box[l.pid] ?? [:], k))").monospacedDigit().frame(width: 44)
                                        }
                                    }
                                    Text("\(Box.pts(box[l.pid] ?? [:]))").bold().monospacedDigit().foregroundStyle(Color.jagPink).frame(width: 40)
                                    Button { hub.update(path) { g in var b = g["box"]?.object ?? [:]; b[l.pid] = nil; g["box"] = .object(b) } } label: {
                                        Image(systemName: "minus.circle")
                                    }.buttonStyle(.borderless).help("Remove from this game").coachOnly()
                                }
                                .frame(height: rowHeight)
                            }
                            Divider()
                            GridRow {
                                ForEach(Box.keys, id: \.self) { k in Text("\(box.values.reduce(0) { $0 + Box.n($1, k) })").frame(width: 44) }
                                Text("\(box.values.reduce(0) { $0 + Box.pts($1) })").bold().foregroundStyle(Color.jagPink).frame(width: 40)
                                Text("")
                            }.monospacedDigit().frame(height: headHeight)
                        }
                        .padding(.bottom, 10)   // room for the scroll bar
                    }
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
                .coachOnly()
            }
            .padding(20)
            .fitScreenWidth()
        }
        .sheet(isPresented: $details) { GameEditor(doc: hub.doc(path)) }
    }

    // Both halves of the table use these heights, so each name lines up with its stats.
    private let headHeight: CGFloat = 20
    private var rowHeight: CGFloat {
        #if os(iOS)
        hub.role.isCoach ? 34 : 22
        #else
        22
        #endif
    }

    private var nameColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Player").font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute).frame(height: headHeight)
            Divider()
            ForEach(lines, id: \.pid) { l in
                Text((l.num.isEmpty ? "" : "#\(l.num) ") + l.name).lineLimit(1).frame(height: rowHeight)
            }
            Divider()
            Text("Team").bold().frame(height: headHeight)
        }
        .frame(width: compact ? 132 : nil, alignment: .leading).frame(minWidth: 130, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
    }

    func scoreStepper(_ label: String, _ key: String) -> some View {
        VStack {
            Text(label).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
            Group {
                if hub.role.isCoach {
                    TextField("0", value: Binding(get: { game[key]?.int ?? 0 }, set: { v in hub.update(path) { $0[key] = .n(max(0, v)) } }), format: .number)
                        .textFieldStyle(.plain)
                } else {
                    Text("\(game[key]?.int ?? 0)")
                }
            }
            .font(.system(size: 34, weight: .bold, design: .rounded)).multilineTextAlignment(.center).frame(width: 80)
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
    @Environment(\.isCompact) private var compact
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

    var lines: [Line] { lines(for: games) }

    func lines(for games: [Doc], fillRoster: Bool = true) -> [Line] {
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
        if fillRoster && ctx != "High school" {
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
                if games.isEmpty && !compact { noGamesCard }
                leaders(ls)
                HomeSection(title: "Stats Leaders", icon: "trophy.fill", color: .jagGold) {
                    Text(kind == "All" ? "All games" : kind + " games").font(.jagBody(12)).foregroundStyle(Color.jagMute)
                } content: {
                    StatsLeaders(boards: boards(ls), minWidth: 165)
                }
                if kind == "Tournament" { scrimmageSection }
                if ls.isEmpty {
                    EmptyState(icon: "chart.bar.xaxis", title: "No stats yet", message: "High school box scores will show here.").frame(height: 300)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 300 : 420)), spacing: 14)], spacing: 14) {
                        ForEach(ls) { playerCard($0) }
                    }
                }
            }
            .pagePadding()
            .fitScreenWidth()
        }
        .jagPage("Season Stats", kind == "All" ? "All games" : kind + " games")
        .toolbar {
            ToolbarItemGroup {
                Picker("Game type", selection: $kind) { Text("Tournament").tag("Tournament"); Text("Scrimmage").tag("Scrimmage"); Text("All").tag("All") }
                    .pickerStyle(.segmented).fixedSize()
                Picker("Played for", selection: $ctx) { Text("Jaguars").tag("Jaguars"); Text("High school").tag("High school"); Text("All").tag("All") }
                Picker("Sort by", selection: sortKeyBinding) { ForEach(Self.sorts, id: \.0) { Text($0.0).tag($0.0) } }
            }
        }
    }

    static var sorts: [(String, KeyPath<Line, Double>)] { [("PPG", \.ppg), ("RPG", \.rpg), ("APG", \.apg), ("SPG", \.spg), ("BPG", \.bpg)] }
    var sortKey: String {
        get { Self.sorts.first { $0.1 == sort }?.0 ?? "PPG" }
        nonmutating set { sort = Self.sorts.first { $0.0 == newValue }?.1 ?? \.ppg }
    }
    var sortKeyBinding: Binding<String> { Binding(get: { sortKey }, set: { sortKey = $0 }) }

    var noGamesCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "info.circle").foregroundStyle(Color.jagCyan)
            Text(kind == "Scrimmage"
                 ? "No scrimmage box scores yet. Scrimmage stats stay separate from tournament stats."
                 : "No \(kind == "All" ? "" : "tournament ")box scores yet. The roster is ready below; numbers fill in as box scores are finished.")
                .font(.jagBody(13)).foregroundStyle(Color.jagMute)
            Spacer()
            Button { nav.section = .games } label: { Label("Games & Box Scores", systemImage: "sportscourt") }
                .buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
        }
        .jagCard(accent: .jagCyan)
    }

    /// Team leaders for the games in view, plus the record, in the same glowing cards as High School Stats.
    func leaders(_ ls: [Line]) -> some View {
        let played = ls.filter { $0.gp > 0 }
        func best(_ title: String, _ k: KeyPath<Line, Double>, _ c: Color) -> some View {
            let top = played.max { $0[keyPath: k] < $1[keyPath: k] }
            return VStack(alignment: .leading, spacing: 6) {
                GlowStat(value: top.map { String(format: "%.1f", $0[keyPath: k]) } ?? "—", label: title, color: c)
                Text(top?.name ?? "No games yet").font(.jagBody(12.5, weight: .semibold)).foregroundStyle(Color.jagInk).lineLimit(1)
            }
            .jagCard(padding: 16, radius: 20, accent: c)
        }
        let gs = games
        let w = gs.filter { $0["us"].int > $0["them"].int }.count, l = gs.filter { $0["us"].int < $0["them"].int }.count
        let pf = gs.isEmpty ? "—" : String(format: "%.1f", Double(gs.map { $0["us"].int }.reduce(0, +)) / Double(gs.count))
        return TileRow(spacing: 12) {
            best("Points per game", \.ppg, .jagPink)
            best("Rebounds per game", \.rpg, .jagCyan)
            best("Assists per game", \.apg, .jagGold)
            best("Steals per game", \.spg, .jagBlue)
            VStack(alignment: .leading, spacing: 6) {
                GlowStat(value: "\(w)-\(l)", label: kind == "All" ? "Record" : kind + " record", color: .jagGreen)
                Text("\(gs.count) game\(gs.count == 1 ? "" : "s") · \(pf) pts/game").font(.jagBody(12.5)).foregroundStyle(Color.jagMute).lineLimit(1)
            }
            .jagCard(padding: 16, radius: 20, accent: .jagGreen)
        }
    }

    var scrimmages: [Doc] {
        hub.list("games").filter { !$0["live"].bool && (ctx == "All" || $0["ctx"].str == ctx) && Games.kind($0.data) == "Scrimmage" }
    }

    /// Scrimmages stay out of the tournament numbers, so they get their own record and leaders here.
    var scrimmageSection: some View {
        let gs = scrimmages
        let w = gs.filter { $0["us"].int > $0["them"].int }.count, l = gs.filter { $0["us"].int < $0["them"].int }.count
        func avg(_ k: String) -> String { gs.isEmpty ? "—" : String(format: "%.1f", Double(gs.map { $0[k].int }.reduce(0, +)) / Double(gs.count)) }
        return HomeSection(title: "Scrimmage Stats", icon: "figure.basketball", color: .jagBlue) {
            Button { kind = "Scrimmage" } label: { Label("All scrimmage stats", systemImage: "arrow.right") }
                .buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
        } content: {
            TileRow(spacing: 12) {
                GlowStat(value: "\(w)-\(l)", label: "Scrimmage record", color: .jagGreen).jagCard(padding: 14, radius: 18)
                GlowStat(value: avg("us"), label: "Points for / game", color: .jagPink).jagCard(padding: 14, radius: 18)
                GlowStat(value: avg("them"), label: "Points against / game", color: .jagBlue).jagCard(padding: 14, radius: 18)
                GlowStat(value: "\(gs.count)", label: "Scrimmages", color: .jagGold).jagCard(padding: 14, radius: 18)
            }
            if gs.isEmpty {
                Text("No scrimmage box scores yet. They show here, kept apart from tournament stats.").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else {
                Kicker(text: "Scrimmage leaders", color: .jagBlue)
                StatsLeaders(boards: boards(lines(for: gs, fillRoster: false)), minWidth: 165)
            }
        }
    }

    /// Top three per game in each category, for the Stats Leaders section.
    func boards(_ ls: [Line]) -> [StatBoard] {
        let played = ls.filter { $0.gp > 0 }
        func b(_ t: String, _ u: String, _ c: Color, _ k: KeyPath<Line, Double>) -> StatBoard {
            StatBoard(title: t, unit: u, color: c, entries: played.map { .init(id: $0.id, name: $0.name, detail: "\($0.gp) GP", value: $0[keyPath: k]) })
        }
        return [b("Points", "PPG", .jagPink, \.ppg), b("Rebounds", "RPG", .jagCyan, \.rpg), b("Assists", "APG", .jagGold, \.apg),
                b("Steals", "SPG", .jagBlue, \.spg), b("Blocks", "BPG", .jagGreen, \.bpg)]
    }

    func playerCard(_ l: Line) -> some View {
        let p = hub.docs["players/" + l.id]
        let num = p?["num"]?.str ?? "", school = p?["school"]?.str ?? "", pos = p?["pos"]?.str ?? ""
        let sub = [num.isEmpty ? "" : "#" + num, pos, school].filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Avatar(name: l.name, photo: p?["photo"]?.str ?? "", size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(l.name).font(.jagBody(15, weight: .bold))
                    Text(sub.isEmpty ? "Jaguars" : sub).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                Spacer()
                if l.gp > 0 { Tag(text: "\(l.pts) PTS", color: .jagPink) }
            }
            if l.gp == 0 {
                Text("No \(kind == "All" ? "" : kind.lowercased() + " ")games yet.").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(kind == "All" ? "All games" : kind).font(.jagNumber(17)).foregroundStyle(Color.jagGold)
                        Text("Per game").font(.jagBody(13, weight: .semibold))
                        Spacer()
                        Text("\(l.reb) REB · \(l.ast) AST · \(l.tov) TOV").font(.jagBody(11)).foregroundStyle(Color.jagMute)
                    }
                    HStack(spacing: 0) {
                        stat("GP", "\(l.gp)")
                        stat("PPG", String(format: "%.1f", l.ppg), .jagPink)
                        stat("RPG", String(format: "%.1f", l.rpg))
                        stat("APG", String(format: "%.1f", l.apg))
                        stat("SPG", String(format: "%.1f", l.spg))
                        stat("BPG", String(format: "%.1f", l.bpg))
                    }
                    HStack(spacing: 0) {
                        stat("FG", "\(l.fgm)-\(l.fga)"); stat("FG%", l.pct(l.fgm, l.fga))
                        stat("3P", "\(l.tpm)-\(l.tpa)"); stat("3P%", l.pct(l.tpm, l.tpa))
                        stat("FT", "\(l.ftm)-\(l.fta)"); stat("FT%", l.pct(l.ftm, l.fta))
                    }
                }
                .padding(12)
                .background(Theme.wash(0.03), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard()
    }

    func stat(_ label: String, _ value: String, _ c: Color = .jagInk) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.jagNumber(20)).foregroundStyle(c)
            Text(label).font(.jagKicker(8.5)).tracking(1).foregroundStyle(Color.jagMute)
        }
        .frame(maxWidth: .infinity)
    }
}
