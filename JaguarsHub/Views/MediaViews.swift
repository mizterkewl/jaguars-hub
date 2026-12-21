import SwiftUI
import UniformTypeIdentifiers

// MARK: Gallery

struct GalleryView: View {
    @Environment(\.isCompact) private var compact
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
            .filter {
                switch filter {
                case "All": true
                case "Highlights": $0.collection == "highlights"
                case "Untagged": $0.collection == "gallery" && $0["pid"].str.isEmpty
                default: $0["kind"].str == (filter == "Videos" ? "video" : "image")
                }
            }
            .sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
    }

    var body: some View {
        ScrollView {
            if items.isEmpty { EmptyState(icon: "photo.on.rectangle", title: "No photos yet", message: "Add photos and videos with + or drag them here.").frame(height: 400) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 110 : 170)), spacing: 8)], spacing: 8) {
                ForEach(items) { g in
                    MediaImage(id: g["asset"].str)
                        .frame(minWidth: compact ? 0 : 170, maxWidth: .infinity, minHeight: compact ? 120 : 150, maxHeight: compact ? 120 : 150)
                        .clipped()
                        .overlay(alignment: .bottomLeading) {
                            let cap = g["caption"].str.isEmpty ? g["title"].str : g["caption"].str
                            if !cap.isEmpty && !compact {
                                Text(cap).font(.jagBody(12)).lineLimit(1).padding(6).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.black.opacity(0.55)).foregroundStyle(.white)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            let name = hub.playerName(g["pid"].str)
                            if !name.isEmpty {
                                Label(name, systemImage: "tag.fill").labelStyle(.titleAndIcon)
                                    .font(.jagBody(10.5, weight: .semibold)).lineLimit(1)
                                    .padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(Color.jagBlue.opacity(0.85), in: Capsule())
                                    .foregroundStyle(.white).padding(6)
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
                        .contextMenu { Button("Delete", role: .destructive) { remove([g]) }.coachOnly() }
                }
            }
            .padding(compact ? 8 : 12)
            .fitScreenWidth()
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
        .jagPage("Gallery", uploading > 0 ? "Uploading \(uploading)…" : "\(hub.list("gallery").count) items")
        .toolbar {
            ToolbarItemGroup {
                Picker("Show", selection: $filter) {
                    ForEach(["All", "Photos", "Videos", "Highlights"] + (hub.role.isCoach ? ["Untagged"] : []), id: \.self) { Text($0) }
                }
                if selecting && hub.role.isCoach {
                    Button(selected.count == items.count && !items.isEmpty ? "Select None" : "Select All") {
                        selected = selected.count == items.count ? [] : Set(items.map(\.path))
                    }
                    Menu {
                        ForEach(hub.players.filter { $0["active"].bool }) { p in
                            Button(p["name"].str) { tag(p.key) }
                        }
                        Divider()
                        Button("Remove Tag") { tag("") }
                    } label: { Label("Tag \(selected.count)", systemImage: "tag").labelStyle(.titleAndIcon) }
                    .disabled(selected.isEmpty)
                    .help("Tag every selected photo with one player")
                    Button("Delete \(selected.count)") { confirmBulk = true }.disabled(selected.isEmpty)
                    Button("Done") { selecting = false; selected = [] }
                } else if hub.role.isCoach {
                    Button("Select") { selecting = true }
                }
                Button { picking = true } label: { Label("Add Photos", systemImage: "plus") }.keyboardShortcut("n").coachOnly()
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

    /// Tags every selected Gallery item with one player ("" removes the tag), then leaves select mode.
    func tag(_ pid: String) {
        for d in items where selected.contains(d.path) && d.collection == "gallery" && d["pid"].str != pid {
            hub.update(d.path) { $0["pid"] = .string(pid) }
        }
        selected = []; selecting = false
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
            MediaPlayerView(id: doc["asset"].str).macFrame(minWidth: 720, minHeight: 480).background(.black)
            HStack {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }.keyboardShortcut(.leftArrow, modifiers: [])
                Button { step(1) } label: { Image(systemName: "chevron.right") }.keyboardShortcut(.rightArrow, modifiers: [])
                if doc.collection == "gallery" && !hub.role.isCoach {
                    Text(doc["caption"].str).font(.jagBody(14))
                    Spacer()
                    let name = hub.playerName(doc["pid"].str)
                    if !name.isEmpty { Label(name, systemImage: "tag.fill").foregroundStyle(Color.jagBlue) }
                } else if doc.collection == "gallery" {
                    TextField("Caption", text: $caption).textFieldStyle(.roundedBorder)
                        .onSubmit { hub.update(doc.path) { $0["caption"] = .string(caption) } }
                    Picker("", selection: Binding(get: { hub.docs[doc.path]?["pid"]?.str ?? "" }, set: { v in hub.update(doc.path) { $0["pid"] = .string(v) } })) {
                        Text("No player tagged").tag("")
                        ForEach(hub.players) { Text($0["name"].str).tag($0.key) }
                    }.frame(width: 190)
                } else {
                    Text(doc["title"].str).font(.jagBody(15, weight: .semibold))
                    Spacer()
                }
                Text(Dates.pretty(doc["date"].str)).foregroundStyle(Color.jagMute)
                Button("Done") { if hub.role.isCoach { hub.update(doc.path) { if doc.collection == "gallery" { $0["caption"] = .string(caption) } } }; close() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
            if doc.collection == "gallery" && hub.role.isCoach { quickTags }
        }
        .onAppear { caption = doc["caption"].str }
    }

    /// One tap tags this photo with a player and moves to the next one.
    var quickTags: some View {
        let current = hub.docs[doc.path]?["pid"]?.str ?? ""
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("Tag & next:").font(.jagBody(12)).foregroundStyle(Color.jagMute)
                ForEach(hub.players.filter { $0["active"].bool }) { p in
                    let on = p.key == current
                    Button {
                        hub.update(doc.path) { $0["pid"] = .string(p.key) }
                        step(1)
                    } label: {
                        HStack(spacing: 5) {
                            Avatar(name: p["name"].str, photo: p["photo"].str, size: 22)
                            Text(p["name"].str.split(separator: " ").first.map(String.init) ?? p["name"].str)
                                .font(.jagBody(12, weight: on ? .bold : .medium))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(on ? Color.jagBlue : Color.white.opacity(0.06), in: Capsule())
                        .foregroundStyle(on ? Color.white : Color.jagInk)
                    }
                    .buttonStyle(.plain)
                    .help("Tag \(p["name"].str) and go to the next photo")
                }
                Button { step(1) } label: { Text("Skip").font(.jagBody(12)) }
                    .buttonStyle(.plain).foregroundStyle(Color.jagMute).padding(.horizontal, 6)
            }
            .padding(.horizontal, 12).padding(.bottom, 10)
        }
    }

    func step(_ by: Int) {
        guard let i = items.firstIndex(of: doc), !items.isEmpty else { return }
        if hub.role.isCoach && doc.collection == "gallery" && caption != doc["caption"].str { hub.update(doc.path) { $0["caption"] = .string(caption) } }
        doc = items[(i + by + items.count) % items.count]
        caption = doc["caption"].str
    }
}

// MARK: News

/// The team's news page: every news post and announcement, with the selected story shown in full.
struct NewsView: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @State private var editing: Doc?
    @State private var editingAnnouncement: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    @State private var viewingPhoto: PhotoView?
    static let cats = ["Jaguars", "Shout-out", "Tournament", "College", "Other"]
    struct PhotoView: Identifiable { let id: String; let title: String }

    /// A post's photos: the `photos` list when it has one, else the single `photo`.
    static func photos(_ n: Doc) -> [String] {
        let list = n["photos"].array.map(\.str).filter { !$0.isEmpty }
        return list.isEmpty ? (n["photo"].str.isEmpty ? [] : [n["photo"].str]) : list
    }

    /// News posts and announcements together: pinned first, then newest.
    static func stories(_ hub: HubStore) -> [Doc] {
        (hub.list("news") + hub.list("announcements")).sorted {
            ($0["pinned"].bool ? 1 : 0, $0["date"].str, $0["created"].int) > ($1["pinned"].bool ? 1 : 0, $1["date"].str, $1["created"].int)
        }
    }
    static func isAnnouncement(_ d: Doc) -> Bool { d.collection == "announcements" }
    static func category(_ d: Doc) -> String {
        if isAnnouncement(d) { return d["priority"].str == "important" ? "Important" : "Announcement" }
        return d["cat"].str.isEmpty ? "News" : d["cat"].str
    }
    static func color(_ d: Doc) -> Color {
        if isAnnouncement(d) { return d["priority"].str == "important" ? .jagPink : .jagGold }
        switch d["cat"].str { case "Shout-out": return .jagPink; case "Tournament": return .jagGold; case "College": return .jagGreen; default: return .jagCyan }
    }

    @Environment(\.isCompact) private var compact
    /// iPhone only: showing one story full screen instead of the list.
    @State private var reading = false

    var body: some View {
        let items = Self.stories(hub)
        let selected = items.first { $0.path == nav.newsArticle } ?? items.first
        Group {
            if compact {
                if reading, let selected {
                    VStack(alignment: .leading, spacing: 0) {
                        Button { reading = false } label: { Label("All stories", systemImage: "chevron.left") }
                            .buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                        article(selected, items)
                    }
                } else {
                    storyList(items, selected: nil)
                }
            } else {
                HStack(spacing: 0) {
                    storyList(items, selected: selected).frame(width: 330)
                    Divider()
                    if let selected { article(selected, items) } else { Spacer() }
                }
            }
        }
        .onAppear { if compact && nav.newsArticle != nil { reading = true } }
        .onChange(of: nav.newsArticle) { p in if compact && p != nil { reading = true } }
        .jagPage("News", "\(items.count) stories")
        .toolbar { Button { adding = true } label: { Label("New Post", systemImage: "plus") }.keyboardShortcut("n").coachOnly() }
        .sheet(isPresented: $adding) { SimplePostEditor(collection: "news", doc: nil, cats: Self.cats, bodyKey: "body", news: true) }
        .sheet(item: $editing) { SimplePostEditor(collection: "news", doc: $0, cats: Self.cats, bodyKey: "body", news: true) }
        .sheet(item: $editingAnnouncement) { AnnouncementEditor(doc: $0) }
        .sheet(item: $viewingPhoto) { v in
            VStack(spacing: 0) {
                MediaImage(id: v.id, contentMode: .fit).macFrame(minWidth: 640, minHeight: 640).background(.black)
                HStack {
                    Text(v.title).font(.jagBody(15, weight: .semibold))
                    Spacer()
                    Button("Done") { viewingPhoto = nil }.keyboardShortcut(.cancelAction)
                }.padding(12)
            }
        }
        .confirmDelete("this post", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            if let d = deleting { hub.delete(d.path) }
        }
    }

    func storyList(_ items: [Doc], selected: Doc?) -> some View {
        List(selection: Binding(get: { selected?.path }, set: { nav.newsArticle = $0; if compact && $0 != nil { reading = true } })) {
            if items.isEmpty { EmptyState(icon: "newspaper", title: "No news", message: "Post team news and shout-outs with +.") }
            ForEach(items) { n in row(n).tag(n.path).contextMenu { menu(n).coachOnly() } }
        }
    }

    func article(_ selected: Doc, _ items: [Doc]) -> some View {
        NewsArticleView(doc: selected, others: items.filter { $0.path != selected.path },
                        open: { nav.newsArticle = $0.path }, viewPhoto: { viewingPhoto = PhotoView(id: $0, title: selected["title"].str) },
                        edit: { if Self.isAnnouncement(selected) { editingAnnouncement = selected } else { editing = selected } })
            .id(selected.path)
    }

    func row(_ n: Doc) -> some View {
        HStack(spacing: 10) {
            if let first = Self.photos(n).first {
                MediaImage(id: first).frame(width: 46, height: 46).clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Image(systemName: Self.isAnnouncement(n) ? "megaphone.fill" : "newspaper.fill")
                    .foregroundStyle(Self.color(n)).frame(width: 46, height: 46)
                    .background(Self.color(n).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if n["pinned"].bool { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(Color.jagPink) }
                    Text(Self.category(n).uppercased()).font(.jagKicker(9)).tracking(1).foregroundStyle(Self.color(n))
                }
                Text(n["title"].str).font(.jagBody(13.5, weight: .semibold)).lineLimit(2)
                Text(Dates.pretty(n["date"].str)).font(.jagBody(11)).foregroundStyle(Color.jagMute)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder func menu(_ n: Doc) -> some View {
        Button("Edit…") { if Self.isAnnouncement(n) { editingAnnouncement = n } else { editing = n } }
        Button(n["pinned"].bool ? "Unpin" : "Pin") { hub.update(n.path) { $0["pinned"] = .bool(!n["pinned"].bool) } }
        Button("Delete", role: .destructive) { deleting = n }
    }
}

/// One story in full: photos, the whole text, its link and more stories to read next.
struct NewsArticleView: View {
    @Environment(\.isCompact) private var compact
    @EnvironmentObject var hub: HubStore
    let doc: Doc
    let others: [Doc]
    let open: (Doc) -> Void
    let viewPhoto: (String) -> Void
    let edit: () -> Void

    var body: some View {
        let photos = NewsView.photos(doc)
        let accent = NewsView.color(doc)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Tag(text: NewsView.category(doc), color: accent)
                    if doc["pinned"].bool { Tag(text: "Pinned", color: .jagPink) }
                    if !doc["expires"].str.isEmpty && doc["expires"].str < Dates.today { Tag(text: "Hidden (expired)", color: .secondary) }
                    Text(Dates.pretty(doc["date"].str)).font(.jagBody(13)).foregroundStyle(Color.jagMute)
                    Spacer()
                    Button { edit() } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(.jag(accent, prominent: false, compact: true)).coachOnly()
                }
                Text(doc["title"].str).font(.jagDisplay(26)).foregroundStyle(Color.jagInk).neon(accent, radius: 8)
                    .fixedSize(horizontal: false, vertical: true)
                if !photos.isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(photos, id: \.self) { id in
                            MediaImage(id: id, contentMode: .fit)
                                .frame(maxWidth: photos.count > 1 ? 360 : 560, maxHeight: 560)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent.opacity(0.5)))
                                .contentShape(Rectangle())
                                .onTapGesture { viewPhoto(id) }
                                .help("Click to view full size")
                        }
                    }
                }
                if !doc["body"].str.isEmpty {
                    Text(doc["body"].str).font(.jagBody(16)).foregroundStyle(Color.jagInk.opacity(0.9))
                        .lineSpacing(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .frame(maxWidth: 680, alignment: .leading)
                }
                HStack(spacing: 10) {
                    let pid = doc["pid"].str
                    if !pid.isEmpty, !hub.playerName(pid).isEmpty { Tag(text: hub.playerName(pid), color: .jagBlue) }
                    if let u = URL(string: doc["link"].str), !doc["link"].str.isEmpty {
                        let ig = (u.host ?? "").contains("instagram")
                        Link(destination: u) {
                            Label(ig ? "See it on Instagram" : "Open link", systemImage: ig ? "camera" : "link")
                        }
                        .buttonStyle(.jag(.jagCyan, compact: true))
                    }
                }
                if !others.isEmpty {
                    Divider().padding(.vertical, 6)
                    Kicker(text: "More news")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: (compact ? 150 : 200)), spacing: 12)], spacing: 12) {
                        ForEach(others.prefix(6)) { o in card(o) }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fitScreenWidth()
        }
    }

    func card(_ o: Doc) -> some View {
        Button { open(o) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let first = NewsView.photos(o).first {
                    MediaImage(id: first).frame(height: 120).frame(maxWidth: .infinity).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Text(NewsView.category(o).uppercased()).font(.jagKicker(9)).tracking(1).foregroundStyle(NewsView.color(o))
                Text(o["title"].str).font(.jagBody(13.5, weight: .semibold)).foregroundStyle(Color.jagInk).lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(Dates.pretty(o["date"].str)).font(.jagBody(11)).foregroundStyle(Color.jagMute)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .jagCard(padding: 12, radius: 16, accent: NewsView.color(o))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Store & Orders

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
                        Text(r["pname"].str).font(.jagBody(15, weight: .semibold))
                        Tag(text: r["rel"].str.isEmpty ? "Parent" : r["rel"].str, color: .secondary)
                        Spacer()
                        Text([r["email"].str, r["phone"].str].filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(Color.jagMute).textSelection(.enabled)
                    }
                    if r["media"].bool { Label("OK to post photos and video", systemImage: "camera").font(.jagBody(12)).foregroundStyle(Color.jagMute) }
                    ForEach(Array(r["kids"].array.enumerated()), id: \.offset) { i, k in
                        HStack {
                            Avatar(name: "\(k["first"]?.str ?? "") \(k["last"]?.str ?? "")", size: 28)
                            VStack(alignment: .leading) {
                                Text("\(k["first"]?.str ?? "") \(k["last"]?.str ?? "")").font(.jagBody(14, weight: .medium))
                                Text(kidLine(k)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                            }
                            Spacer()
                            switch k["status"]?.str ?? "pending" {
                            case "approved": Tag(text: "On roster", color: .green)
                            case "declined": Tag(text: "Not approved", color: .secondary)
                            default:
                                Button("Decline") { setKid(r, i, status: "declined", pid: "") }.coachOnly()
                                Button("Add to Roster") { approve(r, i, k) }.buttonStyle(.jagProminent).coachOnly()
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .jagPage("Registrations")
        .toolbar { Toggle("Show reviewed", isOn: $showDone).checkboxToggle() }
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
