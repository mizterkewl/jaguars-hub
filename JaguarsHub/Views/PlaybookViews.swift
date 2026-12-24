import SwiftUI
import UniformTypeIdentifiers

/// Court coordinates match the web playbook: a 500 × 470 half court, basket at the top.
enum Court {
    static let size = CGSize(width: 500, height: 470)
    static let offense = ["o1", "o2", "o3", "o4", "o5"]
    static let defense = ["x1", "x2", "x3", "x4", "x5"]
    static let start: [String: [Double]] = ["o1": [250, 330], "o2": [430, 250], "o3": [70, 250], "o4": [345, 120], "o5": [155, 120],
                                             "x1": [250, 290], "x2": [395, 225], "x3": [105, 225], "x4": [320, 95], "x5": [180, 95]]
    static let colors: [String: Color] = ["cut": .white, "pass": .jagGold, "dribble": Color(red: 0.31, green: 0.95, blue: 1), "screen": .jagPink]
    static let tools: [(String, String, String)] = [("move", "Move", "hand.draw"), ("cut", "Cut", "arrow.up.right"), ("pass", "Pass", "arrow.right.to.line"),
                                                    ("dribble", "Dribble", "scribble"), ("screen", "Screen", "t.square"), ("ball", "Ball", "basketball")]

    static func blankStep() -> JSON {
        ["pos": .object(start.mapValues { .array($0.map { .number($0) }) }), "ball": "o1", "arrows": [], "note": ""]
    }
    static func point(_ step: JSON, _ who: String) -> CGPoint {
        let a = step["pos"]?[who]?.array ?? []
        let d = start[who] ?? [250, 235]
        return CGPoint(x: a.count > 0 ? a[0].double ?? d[0] : d[0], y: a.count > 1 ? a[1].double ?? d[1] : d[1])
    }
}

struct CourtView: View {
    let step: JSON
    var showDefense = true
    var draft: (CGPoint, CGPoint, String)? = nil

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width / Court.size.width, g.size.height / Court.size.height)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: s, y: s)
                    drawCourt(&ctx)
                    for a in step["arrows"]?.array ?? [] { drawArrow(&ctx, a) }
                    if let (p1, p2, t) = draft {
                        drawArrow(&ctx, ["type": .string(t), "x1": .number(p1.x), "y1": .number(p1.y), "x2": .number(p2.x), "y2": .number(p2.y)])
                    }
                }
                ForEach(Court.offense + (showDefense ? Court.defense : []), id: \.self) { who in
                    let p = Court.point(step, who)
                    PlayerToken(who: who, hasBall: step["ball"]?.str == who)
                        .position(x: p.x * s, y: p.y * s)
                }
            }
            .frame(width: Court.size.width * s, height: Court.size.height * s)
            .animation(.easeInOut(duration: 0.6), value: step)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(Court.size.width / Court.size.height, contentMode: .fit)
    }

    func drawCourt(_ ctx: inout GraphicsContext) {
        let wood = Color(red: 0.16, green: 0.11, blue: 0.08)
        ctx.fill(Path(CGRect(origin: .zero, size: Court.size)), with: .color(wood))
        let line = GraphicsContext.Shading.color(.white.opacity(0.75))
        var p = Path()
        p.addRect(CGRect(x: 4, y: 4, width: 492, height: 462))
        p.addRect(CGRect(x: 190, y: 4, width: 120, height: 186))                          // lane
        p.addEllipse(in: CGRect(x: 190, y: 130, width: 120, height: 120))                  // free-throw circle
        p.move(to: CGPoint(x: 34, y: 4)); p.addLine(to: CGPoint(x: 34, y: 90))             // corner threes
        p.move(to: CGPoint(x: 466, y: 4)); p.addLine(to: CGPoint(x: 466, y: 90))
        p.addArc(center: CGPoint(x: 250, y: 48), radius: 237, startAngle: .degrees(170), endAngle: .degrees(10), clockwise: true)
        p.addArc(center: CGPoint(x: 250, y: 466), radius: 60, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        ctx.stroke(p, with: line, lineWidth: 2)
        var rim = Path(); rim.move(to: CGPoint(x: 220, y: 30)); rim.addLine(to: CGPoint(x: 280, y: 30))
        ctx.stroke(rim, with: line, lineWidth: 3)
        ctx.stroke(Path(ellipseIn: CGRect(x: 241, y: 33, width: 18, height: 18)), with: .color(.orange), lineWidth: 2.5)
    }

    func drawArrow(_ ctx: inout GraphicsContext, _ a: JSON) {
        let type = a["type"]?.str ?? "cut"
        let c = Court.colors[type] ?? .white
        let p1 = CGPoint(x: a["x1"]?.double ?? 0, y: a["y1"]?.double ?? 0), p2 = CGPoint(x: a["x2"]?.double ?? 0, y: a["y2"]?.double ?? 0)
        let dx = p2.x - p1.x, dy = p2.y - p1.y, L = max(hypot(dx, dy), 1), ux = dx / L, uy = dy / L, px = -uy, py = ux
        var path = Path()
        path.move(to: p1)
        if type == "dribble" {
            var t = 12.0, sgn = 1.0
            while t < L - 16 { path.addLine(to: CGPoint(x: p1.x + ux * t + px * 6 * sgn, y: p1.y + uy * t + py * 6 * sgn)); t += 12; sgn = -sgn }
        }
        path.addLine(to: p2)
        let style = StrokeStyle(lineWidth: 3, lineCap: .round, dash: type == "pass" ? [8, 6] : [])
        ctx.stroke(path, with: .color(c), style: style)
        if type == "screen" {
            var bar = Path(); bar.move(to: CGPoint(x: p2.x + px * 12, y: p2.y + py * 12)); bar.addLine(to: CGPoint(x: p2.x - px * 12, y: p2.y - py * 12))
            ctx.stroke(bar, with: .color(c), lineWidth: 3)
        } else {
            var head = Path()
            head.move(to: p2)
            head.addLine(to: CGPoint(x: p2.x - ux * 12 + px * 6, y: p2.y - uy * 12 + py * 6))
            head.addLine(to: CGPoint(x: p2.x - ux * 12 - px * 6, y: p2.y - uy * 12 - py * 6))
            head.closeSubpath()
            ctx.fill(head, with: .color(c))
        }
    }
}

struct PlayerToken: View {
    let who: String
    let hasBall: Bool
    var body: some View {
        let off = who.hasPrefix("o")
        ZStack {
            if off {
                Circle().fill(Color.jagPink).frame(width: 30, height: 30)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                Text(String(who.dropFirst())).font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
            } else {
                Text("X" + String(who.dropFirst())).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.jagBlue)
                    .frame(width: 30, height: 30)
            }
            if hasBall { Circle().fill(.orange).frame(width: 12, height: 12).offset(x: 14, y: -14) }
        }
    }
}

// MARK: Playbook list and viewer

struct PlaybookView: View {
    @EnvironmentObject var hub: HubStore
    @State private var filter = "All"
    @State private var selection: String?
    @State private var editing: (id: String, data: JSON)?
    @State private var search = ""

    var plays: [(id: String, data: JSON)] {
        hub.plays.map { (id: $0.key, data: $0.value) }
            .filter { filter == "All" || $0.data["cat"]?.str == filter }
            .filter { search.isEmpty || ($0.data["title"]?.str ?? "").localizedCaseInsensitiveContains(search) }
            .sorted { (($0.data["cat"]?.str ?? ""), ($0.data["title"]?.str ?? "")) < (($1.data["cat"]?.str ?? ""), ($1.data["title"]?.str ?? "")) }
    }

    var body: some View {
        HSplitView {
            List(selection: $selection) {
                ForEach(Playbook.categories.filter { c in plays.contains { $0.data["cat"]?.str == c } } + (plays.contains { !Playbook.categories.contains($0.data["cat"]?.str ?? "") } ? ["Other"] : []), id: \.self) { cat in
                    SwiftUI.Section(cat) {
                        ForEach(plays.filter { ($0.data["cat"]?.str ?? "Other") == cat || (cat == "Other" && !Playbook.categories.contains($0.data["cat"]?.str ?? "")) }, id: \.id) { p in
                            Label(p.data["title"]?.str ?? "Untitled", systemImage: p.data["kind"]?.str == "media" ? "film" : "pencil.and.scribble").tag(p.id)
                        }
                    }
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Search plays")
            .macFrame(minWidth: 220, idealWidth: 250, maxWidth: 340)
            Group {
                if let s = selection, let p = hub.plays[s] {
                    PlayDetail(id: s, play: p) { editing = (s, p) }.id(s)
                } else if hub.plays.isEmpty {
                    EmptyState(icon: "pencil.and.scribble", title: "No plays yet",
                               message: hub.role.isCoach ? "Draw a play or add a video with the + menu." : "Coach Steve hasn't shared any plays yet.")
                } else {
                    EmptyState(icon: "pencil.and.scribble", title: "Pick a play", message: "Choose a play from the list.")
                }
            }
            .macFrame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
        }
        .jagPage("Playbook")
        .toolbar {
            Picker("Category", selection: $filter) {
                Text("All").tag("All"); ForEach(Playbook.categories, id: \.self) { Text($0).tag($0) }
            }
            if hub.role.isCoach {
                Menu {
                    Button("Draw a Play") { editing = ("p" + IDs.record().prefix(10), ["title": "", "cat": "Offense", "notes": "", "kind": "diagram", "def": false, "steps": [Court.blankStep()]]) }
                    Button("Video or Photo Play") { editing = ("p" + IDs.record().prefix(10), ["title": "", "cat": "Offense", "notes": "", "kind": "media", "files": []]) }
                } label: { Label("New Play", systemImage: "plus") }
            }
        }
        .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let e = editing { PlayEditor(id: e.id, draft: e.data) { selection = $0 } }
        }
        .onAppear { if selection == nil { selection = plays.first?.id } }
    }
}

struct PlayDetail: View {
    @EnvironmentObject var hub: HubStore
    let id: String
    let play: JSON
    let edit: () -> Void
    @State private var step = 0
    @State private var playing = false
    @State private var deleting = false

    var steps: [JSON] { play["steps"]?.array ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(play["title"]?.str ?? "Untitled").font(.jagDisplay(24))
                        Tag(text: play["cat"]?.str ?? "")
                    }
                    Spacer()
                    if hub.role.isCoach {
                        Button("Edit", action: edit)
                        Button("Delete", role: .destructive) { deleting = true }
                    }
                }
                if play["kind"]?.str == "media" {
                    ForEach(Playbook.files(of: play), id: \.self) { f in
                        MediaPlayerView(id: f["id"]?.str ?? "").frame(minHeight: 360).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                } else if !steps.isEmpty {
                    CourtView(step: steps[min(step, steps.count - 1)], showDefense: play["def"]?.bool ?? false)
                        .frame(maxHeight: 520).clipShape(RoundedRectangle(cornerRadius: 10))
                    HStack {
                        Button { step = max(0, step - 1) } label: { Image(systemName: "backward.fill") }.disabled(step == 0)
                        Button { playing ? (playing = false) : runPlay() } label: { Image(systemName: playing ? "pause.fill" : "play.fill") }
                        Button { step = min(steps.count - 1, step + 1) } label: { Image(systemName: "forward.fill") }.disabled(step >= steps.count - 1)
                        Text("Step \(min(step, steps.count - 1) + 1) of \(steps.count)").monospacedDigit().foregroundStyle(Color.jagMute)
                        Spacer()
                        legend
                    }
                    let note = steps[min(step, steps.count - 1)]["note"]?.str ?? ""
                    if !note.isEmpty { Text(note).padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.jagPink.opacity(0.1), in: RoundedRectangle(cornerRadius: 8)) }
                }
                if !(play["notes"]?.str ?? "").isEmpty {
                    Card(title: "Coach's notes", icon: "text.alignleft") { Text(play["notes"]?.str ?? "").textSelection(.enabled) }
                }
            }
            .padding(20)
            .fitScreenWidth()
        }
        .confirmDelete("this play", isPresented: $deleting) {
            Task { do { try await hub.deletePlay(id) } catch { hub.errorText = error.localizedDescription } }
        }
    }

    var legend: some View {
        HStack(spacing: 10) {
            ForEach(["cut", "pass", "dribble", "screen"], id: \.self) { t in
                HStack(spacing: 4) { Capsule().fill(Court.colors[t]!).frame(width: 16, height: 3); Text(t.capitalized).font(.jagBody(12)) }
            }
        }.foregroundStyle(Color.jagMute)
    }

    func runPlay() {
        playing = true; step = 0
        Task {
            while playing && step < steps.count - 1 {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                if playing { step += 1 }
            }
            playing = false
        }
    }
}

// MARK: Editor (coach)

struct PlayEditor: View {
    @Environment(\.isCompact) private var compact
    @EnvironmentObject var hub: HubStore
    @Environment(\.dismiss) var dismiss
    let id: String
    @State var draft: JSON
    var saved: (String) -> Void
    @State private var step = 0
    @State private var tool = "move"
    @State private var dragWho: String?
    @State private var drawFrom: (CGPoint, String?)?
    @State private var drawTo: CGPoint?
    @State private var busy = false
    @State private var picking = false
    @State private var message = ""
    @State private var removedFiles: [String] = []

    var isMedia: Bool { draft["kind"]?.str == "media" }
    var steps: [JSON] { draft["steps"]?.array ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Play name", text: field($draft, "title")).textFieldStyle(.roundedBorder).font(.title3)
                Picker("", selection: field($draft, "cat")) { ForEach(Playbook.categories, id: \.self) { Text($0).tag($0) } }.frame(width: 150)
                if !isMedia { Toggle("Show defense", isOn: boolField($draft, "def")) }
            }
            .padding(14)
            Divider()
            if isMedia { mediaEditor } else { diagramEditor }
            Divider()
            HStack {
                TextField("Notes for players", text: field($draft, "notes"), axis: .vertical).lineLimit(1...3).textFieldStyle(.roundedBorder)
                Text(message).foregroundStyle(Color.jagGold).font(.jagBody(13))
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(busy ? "Saving…" : "Save Play") { save() }.keyboardShortcut(.defaultAction)
                    .disabled(busy || (draft["title"]?.str ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(14)
        }
        .macFrame(minWidth: 820, minHeight: 700)
    }

    var diagramEditor: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tool").font(.jagBody(11.5, weight: .bold)).foregroundStyle(Color.jagMute)
                ForEach(Court.tools, id: \.0) { t in
                    Button { tool = t.0 } label: {
                        Label(t.1, systemImage: t.2).frame(maxWidth: .infinity, alignment: .leading).padding(6)
                            .background(tool == t.0 ? Color.jagPink.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain)
                }
                Divider().padding(.vertical, 4)
                Button("Undo Last Line") { mutateStep { s in var a = s["arrows"]?.array ?? []; if !a.isEmpty { a.removeLast() }; s["arrows"] = .array(a) } }
                Button("Clear Lines") { mutateStep { $0["arrows"] = [] } }
                Spacer()
                Text("Move: drag a player.\nLines: drag from a player or anywhere.\nBall: click the player who has it.")
                    .font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
            .frame(width: 160).padding(12)
            VStack(spacing: 10) {
                GeometryReader { g in
                    let s = min(g.size.width / Court.size.width, g.size.height / Court.size.height)
                    let cw = Court.size.width * s, ch = Court.size.height * s
                    CourtView(step: current, showDefense: draft["def"]?.bool ?? false,
                              draft: drawFrom.flatMap { f in drawTo.map { (f.0, $0, tool) } })
                        .frame(width: cw, height: ch)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                            onDrag(start: CGPoint(x: v.startLocation.x / s, y: v.startLocation.y / s), now: CGPoint(x: v.location.x / s, y: v.location.y / s))
                        }.onEnded { v in
                            onEnd(start: CGPoint(x: v.startLocation.x / s, y: v.startLocation.y / s), end: CGPoint(x: v.location.x / s, y: v.location.y / s))
                        })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                HStack {
                    Picker("Step", selection: $step) { ForEach(steps.indices, id: \.self) { Text("Step \($0 + 1)").tag($0) } }.frame(width: 140)
                    Button("Add Step") { addStep() }
                    Button("Delete Step") {
                        var a = steps; guard a.count > 1 else { return }; a.remove(at: step); draft["steps"] = .array(a); step = max(0, step - 1)
                    }.disabled(steps.count < 2)
                    TextField("Note for this step", text: Binding(get: { current["note"]?.str ?? "" }, set: { v in mutateStep { $0["note"] = .string(v) } }))
                        .textFieldStyle(.roundedBorder)
                }
            }
            .padding(12)
        }
    }

    var mediaEditor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                let files = draft["files"]?.array ?? []
                if files.isEmpty { Text("Add a video or photos for this play.").foregroundStyle(Color.jagMute) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 150 : 200)))], spacing: 10) {
                    ForEach(Array(files.enumerated()), id: \.offset) { i, f in
                        MediaImage(id: f["id"]?.str ?? "").frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .topTrailing) {
                                Button { var a = files; let r = a.remove(at: i); removedFiles.append(r["id"]?.str ?? ""); draft["files"] = .array(a) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.title2)
                                }.buttonStyle(.plain).padding(6)
                            }
                    }
                }
                Button(busy ? "Uploading…" : "Add Video or Photos…") { picking = true }.disabled(busy)
            }
            .padding(16)
            .fitScreenWidth()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.movie, .image], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            busy = true
            Task {
                defer { busy = false }
                for url in urls {
                    let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    guard let d = try? Data(contentsOf: url) else { continue }
                    if d.count > 100 * 1024 * 1024 { message = "\(url.lastPathComponent) is over 100 MB."; continue }
                    let type = MediaKind.type(for: url)
                    do {
                        let fid = try await MediaStore.shared.add(d, type: type, prefix: "pb")
                        draft["files"] = .array((draft["files"]?.array ?? []) + [["id": .string(fid), "type": .string(type)]])
                    } catch { message = "Upload failed. Check the connection." }
                }
            }
        }
    }

    var current: JSON { steps.indices.contains(step) ? steps[step] : Court.blankStep() }

    func mutateStep(_ f: (inout JSON) -> Void) {
        var a = steps; guard a.indices.contains(step) else { return }
        f(&a[step]); draft["steps"] = .array(a)
    }

    func hit(_ p: CGPoint) -> String? {
        let who = Court.offense + ((draft["def"]?.bool ?? false) ? Court.defense : [])
        return who.map { ($0, hypot(Court.point(current, $0).x - p.x, Court.point(current, $0).y - p.y)) }
            .filter { $0.1 < 22 }.min { $0.1 < $1.1 }?.0
    }

    func clamp(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(p.x, 15), 485), y: min(max(p.y, 15), 455)) }

    func onDrag(start: CGPoint, now: CGPoint) {
        if tool == "move" {
            if dragWho == nil { dragWho = hit(start) ?? "" }
            if let w = dragWho, !w.isEmpty { let p = clamp(now); mutateStep { $0["pos"]?[w] = [.number(p.x.rounded()), .number(p.y.rounded())] } }
        } else if tool != "ball" {
            if drawFrom == nil { let w = hit(start); drawFrom = (w.map { Court.point(current, $0) } ?? start, w) }
            drawTo = clamp(now)
        }
    }

    func onEnd(start: CGPoint, end: CGPoint) {
        defer { dragWho = nil; drawFrom = nil; drawTo = nil }
        if tool == "ball" { if let w = hit(end), w.hasPrefix("o") { mutateStep { $0["ball"] = .string(w) } }; return }
        guard tool != "move", let (p1, who) = drawFrom else { return }
        let p2 = clamp(end)
        guard hypot(p2.x - p1.x, p2.y - p1.y) > 18 else { return }
        var a: JSON = ["type": .string(tool), "x1": .number(p1.x.rounded()), "y1": .number(p1.y.rounded()), "x2": .number(p2.x.rounded()), "y2": .number(p2.y.rounded())]
        if let who { a["who"] = .string(who) }
        mutateStep { s in s["arrows"] = .array((s["arrows"]?.array ?? []) + [a]) }
    }

    /// Next step starts where this one's cuts and dribbles end, and the ball follows the pass.
    func addStep() {
        var n = current
        var ball = n["ball"]?.str ?? "o1"
        for a in n["arrows"]?.array ?? [] {
            let end = CGPoint(x: a["x2"]?.double ?? 0, y: a["y2"]?.double ?? 0)
            if let w = a["who"]?.string, ["cut", "dribble", "screen"].contains(a["type"]?.str ?? "") {
                n["pos"]?[w] = [.number(end.x), .number(end.y)]
            }
        }
        for a in n["arrows"]?.array ?? [] where a["type"]?.str == "pass" {
            let end = CGPoint(x: a["x2"]?.double ?? 0, y: a["y2"]?.double ?? 0)
            if let target = Court.offense.min(by: { hypot(Court.point(n, $0).x - end.x, Court.point(n, $0).y - end.y) < hypot(Court.point(n, $1).x - end.x, Court.point(n, $1).y - end.y) }) {
                ball = target
            }
        }
        n["ball"] = .string(ball); n["arrows"] = []; n["note"] = ""
        var a = steps; a.insert(n, at: step + 1); draft["steps"] = .array(a); step += 1
    }

    func save() {
        busy = true
        var d = draft
        d["title"] = .string((d["title"]?.str ?? "").trimmingCharacters(in: .whitespaces))
        if d["created"] == nil { d["created"] = .now }
        d["updated"] = .now
        Task {
            defer { busy = false }
            do {
                try await hub.savePlay(id, d)
                for f in removedFiles where !f.isEmpty { await MediaStore.shared.remove(f) }
                saved(id); dismiss()
            } catch { message = error.localizedDescription }
        }
    }
}

// MARK: Player accounts (coach)

struct AccountsView: View {
    @EnvironmentObject var hub: HubStore
    @State private var list: [HubStore.Signup]?
    @State private var failed = false
    @State private var removing: HubStore.Signup?
    @State private var reports: [HubStore.Report] = []

    var body: some View {
        List {
            if !reports.isEmpty {
                SwiftUI.Section("Reported messages (\(reports.count))") { ForEach(reports) { reportRow($0) } }
            }
            if let list {
                let pend = list.filter { $0.role == "pending" }, players = list.filter { $0.role == "player" }
                SwiftUI.Section("Waiting for approval") {
                    if pend.isEmpty { Text("No one is waiting for approval.").foregroundStyle(Color.jagMute) }
                    ForEach(pend) { u in row(u) { Button("Approve") { set(u, true) }.buttonStyle(.jagProminent) } }
                }
                SwiftUI.Section("Approved players (\(players.count))") {
                    ForEach(players) { u in row(u) { Button("Remove Access") { removing = u } } }
                }
                SwiftUI.Section {
                    Text("Players install this app, choose \"New player? Create an account\", then show up here. Approved players see the Playbook and Inbox.")
                        .font(.jagBody(13)).foregroundStyle(Color.jagMute)
                }
            } else if failed {
                EmptyState(icon: "wifi.exclamationmark", title: "Couldn't load sign-ups", message: "Check the connection and try again.")
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .jagPage("Player Accounts")
        .toolbar { Button { Task { await load() } } label: { Label("Refresh", systemImage: "arrow.clockwise") } }
        .task { await load() }
        .confirmationDialog("Remove \(removing?.name ?? "")'s access?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove Access", role: .destructive) { if let u = removing { set(u, false) } }
        } message: { Text("They won't see the Playbook or Inbox until you approve them again.") }
    }

    func reportRow(_ r: HubStore.Report) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(r.body).font(.jagBody(14))
            Text("From \(r.sender) · reported by \(r.reporter)" + (r.reason.isEmpty ? "" : ": \(r.reason)"))
                .font(.jagBody(12)).foregroundStyle(Color.jagMute)
            HStack {
                Button("Delete Message", role: .destructive) { resolve(r, delete: true) }.buttonStyle(.jagProminent)
                Button("Keep It") { resolve(r, delete: false) }.buttonStyle(.jag)
            }
        }
        .padding(.vertical, 4)
    }

    func resolve(_ r: HubStore.Report, delete: Bool) {
        Task {
            do { try await hub.resolveReport(r.id, deleteMessage: delete); await load() }
            catch { hub.errorText = error.localizedDescription }
        }
    }

    func row<B: View>(_ u: HubStore.Signup, @ViewBuilder _ button: () -> B) -> some View {
        HStack {
            Avatar(name: u.name, size: 30)
            VStack(alignment: .leading) {
                Text(u.name).font(.jagBody(14, weight: .medium))
                Text(u.email + (u.created.map { " · joined " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "")).font(.jagBody(12)).foregroundStyle(Color.jagMute)
            }
            Spacer()
            button()
        }
    }

    func load() async {
        do { list = try await hub.signups(); failed = false } catch { failed = true }
        reports = (try? await hub.reports()) ?? []
    }

    func set(_ u: HubStore.Signup, _ approve: Bool) {
        Task {
            do { try await hub.setPlayer(u.id, approve: approve); await load() }
            catch { hub.errorText = error.localizedDescription }
        }
    }
}
