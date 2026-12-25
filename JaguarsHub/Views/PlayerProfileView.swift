import SwiftUI

/// Opens a player's own page from the roster (pushed onto the page's navigation stack).
struct PlayerRef: Hashable { let id: String }

/// One player's page: bio, Jaguars stats from box scores, and high school seasons, with editing.
struct PlayerProfileView: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    let pid: String
    @State private var editingPlayer: Doc?
    @State private var editingSeason: HighSchoolStatsView.SeasonEdit?
    @State private var kind = "Tournament"

    var p: Doc? { hub.doc("players/" + pid) }

    var body: some View {
        ScrollView {
            if let p {
                VStack(alignment: .leading, spacing: 18) {
                    hero(p)
                    bio(p)
                    VideoHighlightsSection(pid: pid)
                    PlayerPhotosSection(pid: pid)
                    jaguars
                    highSchool(p)
                }
                .pagePadding()
                .fitScreenWidth()
            } else {
                EmptyState(icon: "person.crop.circle.badge.questionmark", title: "Player not found", message: "This player may have been deleted.")
                    .frame(height: 400)
            }
        }
        .jagPage(p?["name"].str ?? "Player")
        .toolbar {
            if let p { Button { editingPlayer = p } label: { Label("Edit Player", systemImage: "pencil") }.coachOnly() }
        }
        .sheet(item: $editingPlayer) { PlayerEditor(doc: $0) }
        .sheet(item: $editingSeason) { e in SeasonEditor(edit: e) { HighSchoolStatsView.save($0, hub: hub) } }
    }

    // MARK: Header

    func hero(_ p: Doc) -> some View {
        AdaptiveStack(spacing: compact ? 14 : 24, rowAlignment: .center) {
            ZStack(alignment: .bottomTrailing) {
                Avatar(name: p["name"].str, photo: p["photo"].str, size: compact ? 110 : 140)
                    .overlay(Circle().stroke(Color.jagPink, lineWidth: 3)).neon(.jagPink, radius: 14)
                if !p["num"].str.isEmpty {
                    Text("#\(p["num"].str)").font(.jagDisplay(compact ? 15 : 18)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.jagPink, in: Capsule()).neon(.jagPink, radius: 8)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Kicker(text: p["active"].bool ? "Jaguars Academy Elite" : "Inactive player", color: p["active"].bool ? .jagCyan : .jagMute)
                Text(p["name"].str.uppercased()).font(.jagDisplay(compact ? 24 : 32)).foregroundStyle(.white).neon(.jagPink, radius: 12)
                    .fixedSize(horizontal: false, vertical: true)
                FlowRow(spacing: 8) {
                    if !p["pos"].str.isEmpty { Tag(text: p["pos"].str, color: .jagPink) }
                    if !p["team"].str.isEmpty { Tag(text: p["team"].str, color: .jagBlue) }
                    if !p["grad"].str.isEmpty { Tag(text: "Class of \(p["grad"].str)", color: .jagGold) }
                }
                if !p["school"].str.isEmpty {
                    Label(p["school"].str, systemImage: "building.columns").font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
                }
                Button { editingPlayer = p } label: { Label("Edit Info", systemImage: "pencil") }
                    .buttonStyle(.jag(.jagPink, prominent: false, compact: true))
                    .padding(.top, 4).coachOnly()
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? 18 : 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.jagPink.opacity(0.18), Color.jagBlue.opacity(0.10), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26))
        .background(Color(hex: 0x11131C), in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.jagPink.opacity(0.35)))
    }

    // MARK: Bio

    static func age(_ dob: String) -> String {
        guard let d = Dates.day(dob) else { return "" }
        let y = Calendar.current.dateComponents([.year], from: d, to: Date()).year ?? 0
        return y > 0 ? "\(y)" : ""
    }

    func bio(_ p: Doc) -> some View {
        let wt = p["wt"].str
        let all: [(String, String, String, Color)] = [
            ("Height", p["ht"].str, "ruler", .jagCyan),
            ("Weight", wt.isEmpty ? "" : (wt.hasSuffix("lb") ? wt : wt + " lb"), "scalemass", .jagBlue),
            ("Class", p["grad"].str, "graduationcap.fill", .jagGold),
            ("Age", Self.age(hub.birthDate(p.key)), "birthday.cake.fill", .jagPink),
            ("Team", p["team"].str, "person.3.fill", .jagGreen),
            ("Position", p["pos"].str, "figure.basketball", .jagPink),
            ("Number", p["num"].str.isEmpty ? "" : "#" + p["num"].str, "number", .jagCyan),
            ("Level", p["lvl"].str, "building.columns.fill", .jagBlue),
        ]
        let items = all.filter { hub.role.isCoach || $0.0 != "Age" }   // birth dates are only shared with the coach
        return HomeSection(title: "Player Info", icon: "person.text.rectangle.fill", color: .jagCyan) {
            Button { editingPlayer = p } label: { Label("Edit", systemImage: "pencil") }
                .buttonStyle(.jag(.jagCyan, prominent: false, compact: true)).coachOnly()
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 140 : 170), spacing: 12)], spacing: 12) {
                ForEach(items, id: \.0) { label, value, icon, c in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(label.uppercased(), systemImage: icon).font(.jagKicker(9.5)).foregroundStyle(c)
                        Text(value.isEmpty ? "—" : value).font(.jagNumber(24))
                            .foregroundStyle(value.isEmpty ? Color.jagMute : Color.white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(c.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(c.opacity(0.3)))
                }
            }
            if !p["school"].str.isEmpty {
                Label("School: " + p["school"].str, systemImage: "building.columns").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            }
            if hub.role.isCoach && hub.birthDate(p.key).isEmpty {
                Text("Add a birth date in Edit to show the player's age.").font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
        }
    }

    // MARK: Jaguars stats (from box scores)

    var myGames: [Doc] {
        hub.list("games")
            .filter { !$0["live"].bool && $0["ctx"].str != "High school" && $0["box"].object[pid] != nil }
            .sorted { $0["date"].str > $1["date"].str }
    }

    func line(_ games: [Doc]) -> StatsView.Line {
        var t = StatsView.Line(id: pid, name: p?["name"].str ?? "")
        for g in games {
            guard let l = g["box"].object[pid] else { continue }
            t.gp += 1; t.pts += Box.pts(l); t.reb += Box.reb(l)
            t.ast += Box.n(l, "ast"); t.stl += Box.n(l, "stl"); t.blk += Box.n(l, "blk"); t.tov += Box.n(l, "tov")
            t.fgm += Box.n(l, "fgm"); t.fga += Box.n(l, "fga"); t.tpm += Box.n(l, "tpm"); t.tpa += Box.n(l, "tpa")
            t.ftm += Box.n(l, "ftm"); t.fta += Box.n(l, "fta")
        }
        return t
    }

    var jaguars: some View {
        let games = myGames.filter { Games.kind($0.data) == kind }
        let t = line(games)
        let f = { (v: Double) in t.gp == 0 ? "—" : String(format: "%.1f", v) }
        return HomeSection(title: "Jaguars Stats", icon: "chart.bar.fill", color: .jagPink) {
            Picker("", selection: $kind) { ForEach(Games.kinds, id: \.self) { Text($0).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().frame(width: 220).fixedSize()
        } content: {
            TileRow(spacing: 12, compactColumns: 3) {
                tile("GP", "\(t.gp)", .jagInk)
                tile("PPG", f(t.ppg), .jagPink)
                tile("RPG", f(t.rpg), .jagCyan)
                tile("APG", f(t.apg), .jagGold)
                tile("SPG", f(t.spg), .jagBlue)
                tile("BPG", f(t.bpg), .jagGreen)
            }
            TileRow(spacing: 12, compactColumns: 3) {
                tile("FG%", t.pct(t.fgm, t.fga), .jagInk)
                tile("3P%", t.pct(t.tpm, t.tpa), .jagInk)
                tile("FT%", t.pct(t.ftm, t.fta), .jagInk)
                tile("PTS", "\(t.pts)", .jagPink)
                tile("REB", "\(t.reb)", .jagCyan)
                tile("AST", "\(t.ast)", .jagGold)
            }
            if games.isEmpty {
                Text("No \(kind.lowercased()) box scores for this player yet." + (hub.role.isCoach ? " Add them in Games & Box Scores." : ""))
                    .font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else {
                Kicker(text: "Game log", color: .jagPink).padding(.top, 4)
                VStack(spacing: 6) { ForEach(games) { gameRow($0) } }
            }
        }
    }

    func tile(_ label: String, _ value: String, _ c: Color) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.jagNumber(24)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.jagKicker(8.5)).tracking(1).foregroundStyle(Color.jagMute)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }

    func gameRow(_ g: Doc) -> some View {
        let l = g["box"].object[pid] ?? [:]
        let us = g["us"].int, them = g["them"].int
        let result = us == them ? "" : (us > them ? "W" : "L")
        let stats = "\(Box.pts(l)) PTS · \(Box.reb(l)) REB · \(Box.n(l, "ast")) AST · \(Box.n(l, "stl")) STL · \(Box.n(l, "blk")) BLK"
        return AdaptiveStack(spacing: compact ? 4 : 12, rowAlignment: .center) {
            HStack(spacing: 10) {
                Text(Dates.short(g["date"].str)).font(.jagBody(12, weight: .semibold)).frame(width: 52, alignment: .leading)
                Text("vs " + (g["opp"].str.isEmpty ? "Opponent" : g["opp"].str)).font(.jagBody(13, weight: .semibold)).lineLimit(1)
                if !result.isEmpty {
                    Text("\(result) \(us)-\(them)").font(.jagBody(11.5, weight: .bold)).foregroundStyle(result == "W" ? Color.jagGreen : Color.jagPink)
                }
                if !compact { Spacer() }
            }
            Text(stats).font(.jagBody(12)).foregroundStyle(Color.jagMute)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: High school stats

    func highSchool(_ p: Doc) -> some View {
        let rec = hub.doc("hsstats/" + pid)
        let seasons = (rec?["seasons"].object ?? [:]).sorted { $0.key > $1.key }
        let current = Self.currentSeason
        return HomeSection(title: "High School Stats", icon: "graduationcap.fill", color: .jagGold) {
            Button {
                editingSeason = .init(pid: pid, season: current, data: rec?["seasons"].object[current] ?? .object([:]),
                                      isNew: rec?["seasons"].object[current] == nil)
            } label: { Label(seasons.isEmpty ? "Add Season" : "Edit \(current)", systemImage: seasons.isEmpty ? "plus" : "pencil") }
                .buttonStyle(.jag(.jagGold, prominent: false, compact: true)).coachOnly()
        } content: {
            if seasons.isEmpty {
                Text(p["school"].str.isEmpty ? "No high school stats yet." : "No high school stats yet for \(p["school"].str).")
                    .font(.jagBody(13)).foregroundStyle(Color.jagMute)
            }
            ForEach(seasons, id: \.key) { season, l in
                HSSeasonRow(season: season, l: l) { editingSeason = .init(pid: pid, season: season, data: l, isNew: false) }
            }
            if let msg = rec?["msg"].str, !msg.isEmpty {
                Text(msg).font(.jagBody(12.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    static var currentSeason: String {
        let c = Calendar.current, d = Date()
        let y = c.component(.year, from: d), start = c.component(.month, from: d) >= 8 ? y : y - 1
        return "\(start)-\(String(start + 1).suffix(2))"
    }
}
