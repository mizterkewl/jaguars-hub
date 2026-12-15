import SwiftUI
import UniformTypeIdentifiers

// MARK: Gallery

struct GalleryView: View {
    @EnvironmentObject var hub: HubStore
    @State private var viewing: Doc?
    @State private var picking = false
    @State private var uploading = 0
    @State private var selecting = false
    @State private var selected = Set<String>()
    @State private var confirmBulk = false
    @State private var filter = "All"
    @State private var dropping = false

    var items: [Doc] {
        (hub.list("gallery") + hub.list("highlights"))
            .filter { filter == "All" || (filter == "Highlights" ? $0.collection == "highlights" : $0["kind"].str == (filter == "Videos" ? "video" : "image")) }
            .sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
    }

    var body: some View {
        ScrollView {
            if items.isEmpty { EmptyState(icon: "photo.on.rectangle", title: "No photos yet", message: "Add photos and videos with + or drag them here.").frame(height: 400) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                ForEach(items) { g in
                    MediaImage(id: g["asset"].str)
                        .frame(minWidth: 170, maxWidth: .infinity, minHeight: 150, maxHeight: 150)
                        .clipped()
                        .overlay(alignment: .bottomLeading) {
                            let cap = g["caption"].str.isEmpty ? g["title"].str : g["caption"].str
                            if !cap.isEmpty {
                                Text(cap).font(.caption).lineLimit(1).padding(6).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.black.opacity(0.55)).foregroundStyle(.white)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if selecting {
                                Image(systemName: selected.contains(g.path) ? "checkmark.circle.fill" : "circle")
                                    .font(.title2).foregroundStyle(Color.jagPink, .white).padding(6)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selecting { if selected.contains(g.path) { selected.remove(g.path) } else { selected.insert(g.path) } }
                            else { viewing = g }
                        }
                        .contextMenu { Button("Delete", role: .destructive) { remove([g]) } }
                }
            }
            .padding(12)
        }
        .overlay { if dropping { RoundedRectangle(cornerRadius: 12).stroke(Color.jagPink, lineWidth: 3).padding(4) } }
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            Task {
                var urls: [URL] = []
                for p in providers {
                    if let u = try? await p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                       let url = URL(dataRepresentation: u, relativeTo: nil) { urls.append(url) }
                }
                await upload(urls)
            }
            return true
        }
        .navigationTitle("Gallery")
        .navigationSubtitle(uploading > 0 ? "Uploading \(uploading)…" : "\(hub.list("gallery").count) items")
        .toolbar {
            ToolbarItemGroup {
                Picker("Show", selection: $filter) { ForEach(["All", "Photos", "Videos", "Highlights"], id: \.self) { Text($0) } }
                if selecting {
                    Button("Delete \(selected.count)") { confirmBulk = true }.disabled(selected.isEmpty)
                    Button("Done") { selecting = false; selected = [] }
                } else {
                    Button("Select") { selecting = true }
                }
                Button { picking = true } label: { Label("Add Photos", systemImage: "plus") }.keyboardShortcut("n")
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image, .movie], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { Task { await upload(urls) } }
        }
        .sheet(item: $viewing) { g in
            MediaDetail(doc: g, items: items) { viewing = nil }
        }
        .confirmDelete("\(selected.count) item\(selected.count == 1 ? "" : "s")", isPresented: $confirmBulk) {
            remove(items.filter { selected.contains($0.path) }); selected = []; selecting = false
        }
    }

    func upload(_ urls: [URL]) async {
        uploading += urls.count
        for url in urls {
            defer { uploading -= 1 }
            let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { continue }
            if data.count > 100 * 1024 * 1024 { hub.errorText = "\(url.lastPathComponent) is over 100 MB."; continue }
            let type = MediaKind.type(for: url)
            do {
                let id = try await MediaStore.shared.add(data, type: type)
                hub.add("gallery", ["asset": .string(id), "caption": "", "ctx": "Jaguars", "date": .string(Dates.today),
                                    "kind": .string(MediaKind.isVideo(type) ? "video" : "image"), "pid": ""])
            } catch { hub.errorText = "\(url.lastPathComponent) didn't upload. Check the connection and try again." }
        }
    }

    func remove(_ docs: [Doc]) {
        for d in docs {
            hub.delete(d.path)
            let a = d["asset"].str
            if !a.isEmpty { Task { await MediaStore.shared.remove(a) } }
        }
    }
}

struct MediaDetail: View {
    @EnvironmentObject var hub: HubStore
    @State var doc: Doc
    let items: [Doc]
    let close: () -> Void
    @State private var caption = ""

    var body: some View {
        VStack(spacing: 0) {
            MediaPlayerView(id: doc["asset"].str).frame(minWidth: 720, minHeight: 480).background(.black)
            HStack {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut(.leftArrow, modifiers: [])
                Button { step(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut(.rightArrow, modifiers: [])
                if doc.collection == "gallery" {
                    TextField("Caption", text: $caption).textFieldStyle(.roundedBorder)
                        .onSubmit { hub.update(doc.path) { $0["caption"] = .string(caption) } }
                    Picker("", selection: Binding(get: { hub.docs[doc.path]?["pid"]?.str ?? "" }, set: { v in hub.update(doc.path) { $0["pid"] = .string(v) } })) {
                        Text("No player tagged").tag("")
                        ForEach(hub.players) { Text($0["name"].str).tag($0.key) }
                    }.frame(width: 190)
                } else {
                    Text(doc["title"].str).font(.headline)
                    Spacer()
                }
                Text(Dates.pretty(doc["date"].str)).foregroundStyle(.secondary)
                Button("Done") { hub.update(doc.path) { if doc.collection == "gallery" { $0["caption"] = .string(caption) } }; close() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .onAppear { caption = doc["caption"].str }
    }

    func step(_ by: Int) {
        guard let i = items.firstIndex(of: doc), !items.isEmpty else { return }
        if doc.collection == "gallery" && caption != doc["caption"].str { hub.update(doc.path) { $0["caption"] = .string(caption) } }
        doc = items[(i + by + items.count) % items.count]
        caption = doc["caption"].str
    }
}

// MARK: News

struct NewsView: View {
    @EnvironmentObject var hub: HubStore
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    static let cats = ["Jaguars", "Shout-out", "Tournament", "College", "Other"]

    var body: some View {
        let items = hub.list("news").sorted { ($0["pinned"].bool ? 1 : 0, $0["date"].str) > ($1["pinned"].bool ? 1 : 0, $1["date"].str) }
        List {
            if items.isEmpty { EmptyState(icon: "newspaper", title: "No news", message: "Post team news and shout-outs with +.") }
            ForEach(items) { n in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        if n["pinned"].bool { Image(systemName: "pin.fill").foregroundStyle(Color.jagPink) }
                        Text(n["title"].str).font(.headline)
                        Tag(text: n["cat"].str)
                        if !n["expires"].str.isEmpty && n["expires"].str < Dates.today { Tag(text: "Hidden (expired)", color: .secondary) }
                        Spacer()
                        Text(Dates.pretty(n["date"].str)).foregroundStyle(.secondary).font(.callout)
                    }
                    if !n["body"].str.isEmpty { Text(n["body"].str).foregroundStyle(.secondary) }
                    if let u = URL(string: n["link"].str), !n["link"].str.isEmpty { Link(n["link"].str, destination: u).font(.caption) }
                }
                .padding(.vertical, 6)
                .contextMenu {
                    Button("Edit…") { editing = n }
                    Button(n["pinned"].bool ? "Unpin" : "Pin") { hub.update(n.path) { $0["pinned"] = .bool(!n["pinned"].bool) } }
                    Button("Delete", role: .destructive) { deleting = n }
                }
            }
        }
        .navigationTitle("News")
        .toolbar { Button { adding = true } label: { Label("New Post", systemImage: "plus") }.keyboardShortcut("n") }
        .sheet(isPresented: $adding) { SimplePostEditor(collection: "news", doc: nil, cats: Self.cats, bodyKey: "body", news: true) }
        .sheet(item: $editing) { SimplePostEditor(collection: "news", doc: $0, cats: Self.cats, bodyKey: "body", news: true) }
        .confirmDelete("this post", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }
}

// MARK: Store & Orders

struct OrdersView: View {
    @EnvironmentObject var hub: HubStore
    @State private var filter = "Open"
    static let statuses = ["New", "Ordered", "Ready for pickup", "Delivered", "Cancelled"]
    static let catalog: [(String, Int)] = [("Reversible Uniform", 45), ("Short Sleeve Shooting Hoodie", 18), ("Long Sleeve Shooting Hoodie", 20)]

    struct Row: Identifiable { let uid: String; let o: JSON; var id: String { uid + "/" + (o["id"]?.str ?? "") } }

    var rows: [Row] {
        hub.list("orders").flatMap { d in d["list"].array.map { Row(uid: d.key, o: $0) } }
            .filter {
                let s = $0.o["status"]?.str ?? "New"
                return filter == "All" || (filter == "Open" ? !["Delivered", "Cancelled"].contains(s) : s == filter)
            }
            .sorted { ($0.o["created"]?.int ?? 0) > ($1.o["created"]?.int ?? 0) }
    }

    var body: some View {
        let rs = rows
        Table(rs) {
            TableColumn("Date") { r in Text(Dates.ms(r.o["created"]).map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "") }.width(90)
            TableColumn("Player") { r in Text(r.o["player"]?.str ?? "") }
            TableColumn("Parent") { r in
                VStack(alignment: .leading) {
                    Text(r.o["parent"]?.str ?? "")
                    Text([r.o["email"]?.str ?? "", r.o["phone"]?.str ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }
            }
            TableColumn("Item") { r in
                VStack(alignment: .leading) {
                    Text("\(r.o["qty"]?.int ?? 1)× \(r.o["item"]?.str ?? "")")
                    Text(detail(r.o)).font(.caption).foregroundStyle(.secondary)
                }
            }
            TableColumn("Price") { r in Text(r.o["price"]?.double.map { "$" + String(Int($0) * (r.o["qty"]?.int ?? 1)) } ?? "–") }.width(60)
            TableColumn("Status") { r in
                Picker("", selection: Binding(get: { r.o["status"]?.str ?? "New" }, set: { setStatus(r, $0) })) {
                    ForEach(Self.statuses, id: \.self) { Text($0).tag($0) }
                }.labelsHidden()
            }.width(150)
        }
        .overlay { if rs.isEmpty { EmptyState(icon: "bag", title: filter == "Open" ? "No open requests" : "No requests", message: "Order requests from families land here.") } }
        .navigationTitle("Store & Orders")
        .toolbar {
            Picker("Show", selection: $filter) { ForEach(["Open", "All"] + Self.statuses, id: \.self) { Text($0) } }
            Button { copyOpen() } label: { Label("Copy Open Orders", systemImage: "doc.on.doc") }
        }
    }

    func detail(_ o: JSON) -> String {
        [("Size", o["size"]?.str ?? ""), ("Shoe", o["shoe"]?.str ?? ""), ("#", o["number"]?.str ?? ""), ("Back", o["back"]?.str ?? ""), ("", o["notes"]?.str ?? "")]
            .filter { !$0.1.isEmpty && $0.1 != "Not needed" }.map { $0.0.isEmpty ? $0.1 : "\($0.0) \($0.1)" }.joined(separator: " · ")
    }

    func setStatus(_ r: Row, _ s: String) {
        hub.update("orders/" + r.uid) { d in
            d["list"] = .array((d["list"]?.array ?? []).map { o in
                var o = o; if o["id"]?.str == r.o["id"]?.str { o["status"] = .string(s) }; return o
            })
        }
    }

    func copyOpen() {
        let open = hub.list("orders").flatMap { $0["list"].array }.filter { !["Delivered", "Cancelled"].contains($0["status"]?.str ?? "") }
        let text = open.map { o in
            ["\(o["qty"]?.int ?? 1)× \(o["item"]?.str ?? "")", "Player: \(o["player"]?.str ?? "")", "Parent: \(o["parent"]?.str ?? "") \(o["phone"]?.str ?? "") \(o["email"]?.str ?? "")", detail(o)]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n----\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text.isEmpty ? "No open orders" : text, forType: .string)
    }
}

// MARK: Registrations

struct RegistrationsView: View {
    @EnvironmentObject var hub: HubStore
    @State private var showDone = false

    var regs: [Doc] { hub.list("registrations").sorted { ($0["updated"].int, $0["created"].int) > ($1["updated"].int, $1["created"].int) } }

    var body: some View {
        let list = regs.filter { showDone || $0["kids"].array.contains { ($0["status"]?.str ?? "pending") == "pending" } }
        List {
            if list.isEmpty { EmptyState(icon: "list.clipboard", title: showDone ? "No registrations" : "All caught up", message: "Family sign-ups waiting for review show up here.") }
            ForEach(list) { r in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(r["pname"].str).font(.headline)
                        Tag(text: r["rel"].str.isEmpty ? "Parent" : r["rel"].str, color: .secondary)
                        Spacer()
                        Text([r["email"].str, r["phone"].str].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    if r["media"].bool { Label("OK to post photos and video", systemImage: "camera").font(.caption).foregroundStyle(.secondary) }
                    ForEach(Array(r["kids"].array.enumerated()), id: \.offset) { i, k in
                        HStack {
                            Avatar(name: "\(k["first"]?.str ?? "") \(k["last"]?.str ?? "")", size: 28)
                            VStack(alignment: .leading) {
                                Text("\(k["first"]?.str ?? "") \(k["last"]?.str ?? "")").fontWeight(.medium)
                                Text(kidLine(k)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            switch k["status"]?.str ?? "pending" {
                            case "approved": Tag(text: "On roster", color: .green)
                            case "declined": Tag(text: "Not approved", color: .secondary)
                            default:
                                Button("Decline") { setKid(r, i, status: "declined", pid: "") }
                                Button("Add to Roster") { approve(r, i, k) }.buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .navigationTitle("Registrations")
        .toolbar { Toggle("Show reviewed", isOn: $showDone).toggleStyle(.checkbox) }
    }

    func kidLine(_ k: JSON) -> String {
        let grad = k["grad"]?.str ?? ""
        let parts: [String] = [k["school"]?.str ?? "", grad.isEmpty ? "" : "Class of \(grad)", k["pos"]?.str ?? "", k["ht"]?.str ?? "", k["team"]?.str ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func setKid(_ r: Doc, _ i: Int, status: String, pid: String) {
        hub.update(r.path) { d in
            var kids = d["kids"]?.array ?? []
            guard i < kids.count else { return }
            kids[i]["status"] = .string(status)
            if !pid.isEmpty { kids[i]["pid"] = .string(pid) }
            d["kids"] = .array(kids); d["updated"] = .now
        }
    }

    func approve(_ r: Doc, _ i: Int, _ k: JSON) {
        let name = "\(k["first"]?.str ?? "") \(k["last"]?.str ?? "")".trimmingCharacters(in: .whitespaces)
        let existing = hub.players.first { $0["name"].str.caseInsensitiveCompare(name) == .orderedSame }
        let pid = existing?.key ?? hub.add("players", ["name": .string(name), "num": "", "pos": k["pos"] ?? "", "ht": k["ht"] ?? "", "wt": "",
                                                        "team": k["team"] ?? "", "grad": k["grad"] ?? "", "school": k["school"] ?? "",
                                                        "lvl": k["lvl"] ?? "High school", "photo": "", "active": true])
        setKid(r, i, status: "approved", pid: pid)
    }
}
