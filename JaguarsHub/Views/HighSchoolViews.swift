import SwiftUI

/// High school season stats, kept per player in `hsstats/<player key>`:
/// { msg, links: [url], checked: ms, seasons: { "2026-27": { team, gp, pts, reb, ast, fgm, tpm, ftm, fta, src, url, updated } } }.
/// `hsstats/_log` holds the last automatic check: { ran: ms, summary }.
struct HighSchoolStatsView: View {
    @Environment(\.isCompact) private var compact
    @EnvironmentObject var hub: HubStore
    @State private var editing: SeasonEdit?
    @State private var editingNote: NoteEdit?
    @State private var showInactive = false

    struct SeasonEdit: Identifiable {
        let pid: String
        var season: String
        var data: JSON
        let isNew: Bool
        var id: String { pid + "/" + season }
    }

    /// A note being edited: a player's `msg`, or the `summary` of the latest stats check.
    struct NoteEdit: Identifiable {
        let path, key, stampKey, title: String
        var text: String
        var id: String { path }
    }

    var players: [Doc] { hub.players.filter { showInactive || $0["active"].bool } }
    var log: Doc? { hub.doc("hsstats/_log") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // iPhone: the detailed sync log is left out to keep the page easy to read
                if !compact, let log, hub.role.isCoach || !log["summary"].str.isEmpty { checkCard(log) }
                leaders
                LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 300 : 420)), spacing: 14)], spacing: 14) {
                    ForEach(players) { playerCard($0) }
                }
            }
            .pagePadding()
            .fitScreenWidth()
        }
        .jagPage("High School Stats", currentSeason)
        .toolbar {
            ToolbarItem {
                Toggle("Show inactive", isOn: $showInactive).checkboxToggle().font(.jagBody(12))
            }
        }
        .sheet(item: $editing) { e in SeasonEditor(edit: e) { save($0) } }
        .sheet(item: $editingNote) { e in NoteEditor(edit: e) { saveNote($0) } }
    }

    // MARK: Data

    var currentSeason: String {
        let c = Calendar.current, d = Date()
        let y = c.component(.year, from: d), start = c.component(.month, from: d) >= 8 ? y : y - 1
        return "\(start)-\(String(start + 1).suffix(2))"
    }

    func record(_ pid: String) -> Doc? { hub.doc("hsstats/" + pid) }

    func seasons(_ pid: String) -> [(String, JSON)] {
        (record(pid)?["seasons"].object ?? [:]).sorted { $0.key > $1.key }
    }

    func save(_ e: SeasonEdit) { Self.save(e, hub: hub) }

    static func save(_ e: SeasonEdit, hub: HubStore) {
        hub.update("hsstats/" + e.pid) { d in
            var s = d["seasons"]?.object ?? [:]
            var line = e.data
            line["src"] = line["src"]?.str.isEmpty == false ? line["src"] : .string("manual")
            line["updated"] = .n(Int(Date().timeIntervalSince1970 * 1000))
            s[e.season] = line
            d["seasons"] = .object(s)
        }
    }

    /// Saves the note and marks it as checked now, so its date matches what it says.
    func saveNote(_ e: NoteEdit) {
        hub.update(e.path) { d in
            d[e.key] = .string(e.text.trimmingCharacters(in: .whitespacesAndNewlines))
            d[e.stampKey] = .now
        }
    }

    // MARK: Pieces

    func checkCard(_ log: Doc) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: "Latest stats check")
                Spacer()
                if let ran = Dates.ms(log.data["ran"]) {
                    Text(ran.formatted(date: .abbreviated, time: .shortened)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                noteButton("Edit stats check", NoteEdit(path: log.path, key: "summary", stampKey: "ran",
                                                        title: "Latest stats check", text: log["summary"].str))
            }
            ForEach(log["summary"].str.split(separator: "\n").map(String.init), id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(color(for: line)).frame(width: 7, height: 7).neon(color(for: line), radius: 5)
                    Text(line).font(.jagBody(13)).foregroundStyle(Color.jagInk)
                }
            }
        }
        .jagCard(accent: .jagCyan)
    }

    func color(for line: String) -> Color {
        let l = line.lowercased()
        if l.contains("updated") { return .jagGreen }
        if l.contains("not found") || l.contains("unknown") { return .jagGold }
        if l.contains("skipped") { return .jagMute }
        return .jagBlue
    }

    /// Season leaders across the team for the current school year.
    var leaders: some View {
        let rows: [(name: String, line: JSON)] = players.compactMap { p in
            guard let line = record(p.key)?["seasons"].object[currentSeason] else { return nil }
            return (p["name"].str, line)
        }
        func best(_ title: String, _ value: (JSON) -> Double, _ fmt: (Double) -> String, _ c: Color) -> some View {
            let top = rows.filter { $0.line["gp"]?.int ?? 0 > 0 }.max { value($0.line) < value($1.line) }
            return VStack(alignment: .leading, spacing: 6) {
                GlowStat(value: top.map { fmt(value($0.line)) } ?? "—", label: title, color: c)
                Text(top?.name ?? "No games yet").font(.jagBody(12.5, weight: .semibold)).foregroundStyle(Color.jagInk).lineLimit(1)
            }
            .jagCard(padding: 16, radius: 20, accent: c)
        }
        return TileRow(spacing: 12) {
            best("Points per game", { ppg($0) }, { String(format: "%.1f", $0) }, .jagPink)
            best("Total points", { $0["pts"]?.double ?? 0 }, { String(Int($0)) }, .jagBlue)
            best("Rebounds", { $0["reb"]?.double ?? 0 }, { String(Int($0)) }, .jagCyan)
            best("Assists", { $0["ast"]?.double ?? 0 }, { String(Int($0)) }, .jagGold)
            VStack(alignment: .leading, spacing: 6) {
                GlowStat(value: "\(rows.filter { $0.line["gp"]?.int ?? 0 > 0 }.count)/\(players.count)", label: "Playing HS ball", color: .jagGreen)
                Text("with games this season").font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
            }
            .jagCard(padding: 16, radius: 20, accent: .jagGreen)
        }
    }

    func ppg(_ l: JSON) -> Double {
        let gp = l["gp"]?.double ?? 0
        return gp > 0 ? (l["pts"]?.double ?? 0) / gp : 0
    }

    func playerCard(_ p: Doc) -> some View {
        let rec = record(p.key)
        let list = seasons(p.key)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Avatar(name: p["name"].str, photo: p["photo"].str, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p["name"].str).font(.jagBody(15, weight: .bold))
                    Text(p["school"].str.isEmpty ? "No school listed" : p["school"].str).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                }
                Spacer()
                Button {
                    editing = SeasonEdit(pid: p.key, season: currentSeason,
                                         data: rec?["seasons"].object[currentSeason] ?? .object([:]),
                                         isNew: rec?["seasons"].object[currentSeason] == nil)
                } label: { Label(list.isEmpty ? "Add Stats" : "Edit", systemImage: list.isEmpty ? "plus" : "pencil") }
                    .buttonStyle(.jag(.jagPink, prominent: false, compact: true)).coachOnly()
            }
            if list.isEmpty {
                Text("No high school stats yet.").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else {
                ForEach(list, id: \.0) { season, line in seasonRow(p.key, season, line) }
            }
            let msg = rec?["msg"].str ?? ""
            if hub.role.isCoach || !msg.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(msg.isEmpty ? "No note" : msg).font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    noteButton("Edit note for \(p["name"].str)", NoteEdit(path: "hsstats/" + p.key, key: "msg", stampKey: "checked",
                                                                          title: p["name"].str + " · Note", text: msg))
                }
            }
            let links = rec?["links"].array ?? []
            if !links.isEmpty || rec?.data["checked"] != nil {
                HStack(spacing: 8) {
                    ForEach(Array(links.prefix(3).enumerated()), id: \.offset) { _, l in
                        if let u = URL(string: l.str) {
                            Link(destination: u) { Tag(text: sourceName(u), color: .jagCyan) }
                        }
                    }
                    Spacer()
                    if let c = Dates.ms(rec?.data["checked"]) {
                        Text("Checked \(c.formatted(date: .abbreviated, time: .omitted))").font(.jagBody(11)).foregroundStyle(Color.jagMute)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard()
    }

    func noteButton(_ label: String, _ edit: NoteEdit) -> some View {
        Button { editingNote = edit } label: { Image(systemName: "pencil") }
            .buttonStyle(.plain).foregroundStyle(Color.jagMute).help(label).accessibilityLabel(label).coachOnly()
    }

    func sourceName(_ u: URL) -> String {
        let h = u.host ?? ""
        if h.contains("psal") { return "PSAL" }
        if h.contains("maxpreps") { return u.path.contains("schedule") ? "MaxPreps schedule" : "MaxPreps" }
        return h.replacingOccurrences(of: "www.", with: "")
    }

    func seasonRow(_ pid: String, _ season: String, _ l: JSON) -> some View {
        HSSeasonRow(season: season, l: l) { editing = SeasonEdit(pid: pid, season: season, data: l, isNew: false) }
    }
}

/// One high school season: totals, per-game scoring and the game log. Used on High School Stats and player pages.
struct HSSeasonRow: View {
    let season: String
    let l: JSON
    var onEdit: () -> Void = {}

    var body: some View {
        let gp = l["gp"]?.int ?? 0
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(season).font(.jagNumber(17)).foregroundStyle(Color.jagGold)
                Text(l["team"]?.str ?? "").font(.jagBody(13, weight: .semibold))
                Spacer()
                if let src = l["src"]?.str, !src.isEmpty { Tag(text: src.uppercased(), color: src == "manual" ? .jagMute : .jagBlue) }
                Button { onEdit() } label: { Image(systemName: "pencil") }
                    .buttonStyle(.plain).foregroundStyle(Color.jagMute).help("Edit \(season)").coachOnly()
            }
            HStack(spacing: 0) {
                stat("GP", "\(gp)")
                stat("PPG", gp > 0 ? String(format: "%.1f", ppg(l)) : "—", .jagPink)
                stat("RPG", perGame(l, "reb"), .jagCyan)
                stat("APG", perGame(l, "ast"), .jagGold)
                stat("PTS", val(l, "pts"))
                stat("REB", val(l, "reb"))
                stat("AST", val(l, "ast"))
                if l["stl"] != nil { stat("STL", val(l, "stl")) }
                if l["blk"] != nil { stat("BLK", val(l, "blk")) }
                stat("FGM", val(l, "fgm"))
                stat("3PM", val(l, "tpm"))
                stat("FT", l["ftm"] == nil && l["fta"] == nil ? "—" : "\(l["ftm"]?.int ?? 0)-\(l["fta"]?.int ?? 0)")
            }
            let games = (l["games"]?.array ?? []).sorted { ($0["date"]?.str ?? "") > ($1["date"]?.str ?? "") }
            if !games.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Kicker(text: "Game log")
                    ForEach(Array(games.enumerated()), id: \.offset) { _, g in
                        HStack(spacing: 8) {
                            Text(Dates.short(g["date"]?.str ?? "")).font(.jagBody(12, weight: .semibold)).frame(width: 52, alignment: .leading)
                            Text("vs " + (g["opp"]?.str ?? "")).font(.jagBody(12)).lineLimit(1)
                            Spacer()
                            Text(gameLine(g)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                        }
                    }
                }.padding(.top, 2)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }

    func ppg(_ l: JSON) -> Double {
        let gp = l["gp"]?.double ?? 0
        return gp > 0 ? (l["pts"]?.double ?? 0) / gp : 0
    }

    /// A per-game average, or a dash when there are no games or that stat was never recorded.
    func perGame(_ l: JSON, _ key: String) -> String {
        let gp = l["gp"]?.double ?? 0
        guard gp > 0, let total = l[key]?.double else { return "—" }
        return String(format: "%.1f", total / gp)
    }

    /// A total, or a dash when that stat was never recorded.
    func val(_ l: JSON, _ key: String) -> String { l[key].map { String($0.int) } ?? "—" }

    func gameLine(_ g: JSON) -> String {
        [("pts", "PTS"), ("reb", "REB"), ("ast", "AST"), ("stl", "STL"), ("blk", "BLK")]
            .compactMap { k, label in g[k].map { "\($0.int) \(label)" } }.joined(separator: " · ")
    }

    func stat(_ label: String, _ value: String, _ c: Color = .jagInk) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.jagNumber(20)).foregroundStyle(c)
            Text(label).font(.jagKicker(8.5)).tracking(1).foregroundStyle(Color.jagMute)
        }
        .lineLimit(1).minimumScaleFactor(0.6)   // up to 12 columns share an iPhone's width
        .padding(.horizontal, 1)
        .frame(maxWidth: .infinity)
    }
}

/// Edits one stats note. A text editor, so Return starts a new line (the stats check has one line per player).
struct NoteEditor: View {
    @State var edit: HighSchoolStatsView.NoteEdit
    let onSave: (HighSchoolStatsView.NoteEdit) -> Void

    var body: some View {
        EditorSheet(title: edit.title, onSave: { onSave(edit) }) {
            SwiftUI.Section("Everyone who opens the app can read this") {
                TextEditor(text: $edit.text).scrollContentBackground(.hidden).frame(minHeight: 180)
                    .accessibilityLabel("Note")
            }
        }
    }
}

struct SeasonEditor: View {
    @State var edit: HighSchoolStatsView.SeasonEdit
    let onSave: (HighSchoolStatsView.SeasonEdit) -> Void
    @EnvironmentObject var hub: HubStore

    var body: some View {
        EditorSheet(title: "\(hub.playerName(edit.pid)) · High School", canSave: !edit.season.isEmpty, onSave: { onSave(edit) }) {
            SwiftUI.Section("Season") {
                TextField("School year (e.g. 2026-27)", text: $edit.season).disabled(!edit.isNew)
                TextField("Team (e.g. Columbus Varsity)", text: field($edit.data, "team"))
                TextField("Stats page link", text: field($edit.data, "url"))
            }
            SwiftUI.Section("Totals") {
                num("Games played", "gp")
                num("Points", "pts")
                num("Rebounds", "reb")
                num("Assists", "ast")
                num("Steals", "stl")
                num("Blocks", "blk")
                num("Field goals made", "fgm")
                num("3-pointers made", "tpm")
                num("Free throws made", "ftm")
                num("Free throws attempted", "fta")
            }
        }
    }

    func num(_ label: String, _ key: String) -> some View {
        TextField(label, text: Binding(
            get: { edit.data[key].map { String($0.int) } ?? "" },
            set: { edit.data[key] = .n(Int($0.filter(\.isNumber)) ?? 0) }))
    }
}
