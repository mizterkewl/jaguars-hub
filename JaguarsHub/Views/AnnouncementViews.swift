import SwiftUI

/// Team announcements shown on Home. Stored in `announcements/<id>`:
/// { title, body, priority: "normal" | "important", pinned, date, expires, link, created }.
struct AnnouncementsSection: View {
    @EnvironmentObject var hub: HubStore
    @EnvironmentObject var nav: Navigator
    @Environment(\.isCompact) private var compact
    @State private var editing: Doc?
    @State private var creating = false
    @State private var deleting: Doc?
    @State private var showAll = false

    var all: [Doc] {
        hub.list("announcements").sorted {
            ($0["pinned"].bool ? 1 : 0, $0["created"].int) > ($1["pinned"].bool ? 1 : 0, $1["created"].int)
        }
    }
    func expired(_ d: Doc) -> Bool { !d["expires"].str.isEmpty && d["expires"].str < Dates.today }
    var current: [Doc] { all.filter { !expired($0) } }
    var shown: [Doc] { showAll ? all : current }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "megaphone.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.jagGold).neon(.jagGold, radius: 8)
                Text("ANNOUNCEMENTS").font(.jagDisplay(compact ? 15 : 18)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Color.jagInk).neon(.jagGold, radius: 8)
                if !current.isEmpty { Tag(text: "\(current.count) active", color: .jagGold) }
                Spacer()
                if all.count != current.count {
                    Button(showAll ? "Hide Expired" : "Show Expired (\(all.count - current.count))") { showAll.toggle() }
                        .buttonStyle(.jag(.jagGold, prominent: false, compact: true))
                }
                Button { creating = true } label: {
                    if compact { Image(systemName: "plus") } else { Label("New Announcement", systemImage: "plus") }
                }
                    .buttonStyle(.jag(.jagGold, compact: true))
                    .accessibilityLabel("New Announcement").coachOnly()
            }
            if shown.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "megaphone").foregroundStyle(Color.jagMute)
                    Text(hub.role.isCoach ? "No announcements yet. Post one to put it front and center for the team." : "No announcements yet.")
                        .font(.jagBody(13.5)).foregroundStyle(Color.jagMute)
                }
                .padding(.vertical, 6)
            } else {
                ForEach(shown) { row($0) }
            }
        }
        .padding(compact ? 14 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.jagGold.opacity(0.12), Color.jagPink.opacity(0.08), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
        .background(Color(hex: 0x11131C), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.jagGold.opacity(0.45)))
        .snowCap(radius: 24, color: .jagGold, icicles: compact ? 7 : 12, seed: 21)
        .shadow(color: .jagGold.opacity(0.18), radius: 22)
        .sheet(isPresented: $creating) { AnnouncementEditor(doc: nil) }
        .sheet(item: $editing) { AnnouncementEditor(doc: $0) }
        .confirmationDialog("Delete this announcement?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let d = deleting { hub.delete(d.path) }; deleting = nil }
        } message: { Text("This can't be undone.") }
    }

    func row(_ d: Doc) -> some View {
        let important = d["priority"].str == "important"
        let accent: Color = important ? .jagPink : .jagGold
        return HStack(alignment: .top, spacing: compact ? 10 : 14) {
            RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 4).neon(accent, radius: 6)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    if d["pinned"].bool { Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Color.jagGold) }
                    if important { Tag(text: "Important", color: .jagPink) }
                    if expired(d) { Tag(text: "Expired", color: .jagMute) }
                    Text(d["title"].str).font(.jagBody(16, weight: .bold)).foregroundStyle(Color.jagInk)
                }
                let photos = NewsView.photos(d)
                if !photos.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(photos, id: \.self) { id in
                            MediaImage(id: id).frame(minWidth: 0, maxWidth: compact ? .infinity : 150).frame(height: compact ? 120 : 110)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                if !d["body"].str.isEmpty {
                    Text(d["body"].str).font(.jagBody(13.5)).foregroundStyle(Color.jagInk.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                HStack(spacing: 12) {
                    Text(Dates.pretty(d["date"].str)).font(.jagBody(11.5)).foregroundStyle(Color.jagMute)
                    if !d["expires"].str.isEmpty && !expired(d) {
                        Text("Shows until \(Dates.short(d["expires"].str))").font(.jagBody(11.5)).foregroundStyle(Color.jagMute)
                    }
                    if let u = URL(string: d["link"].str), !d["link"].str.isEmpty {
                        Link(destination: u) { Label("Open link", systemImage: "link").font(.jagBody(11.5, weight: .semibold)) }
                            .foregroundStyle(Color.jagCyan)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { nav.openNews(d.path) }
            .help("Open on the News page")
            Spacer(minLength: compact ? 0 : 8)
            if compact {
                Menu {
                    Button("Open on News page", systemImage: "arrow.up.right.square") { nav.openNews(d.path) }
                    Button(d["pinned"].bool ? "Unpin" : "Pin to the top", systemImage: d["pinned"].bool ? "pin.slash" : "pin") {
                        hub.update(d.path) { $0["pinned"] = .bool(!d["pinned"].bool) }
                    }.coachOnly()
                    Button("Edit", systemImage: "pencil") { editing = d }.coachOnly()
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = d }.coachOnly()
                } label: { Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(Color.jagMute) }
            } else {
            HStack(spacing: 4) {
                Button { nav.openNews(d.path) } label: { Image(systemName: "arrow.up.right.square") }.help("Open on the News page")
                Button { hub.update(d.path) { $0["pinned"] = .bool(!d["pinned"].bool) } } label: {
                    Image(systemName: d["pinned"].bool ? "pin.slash" : "pin")
                }.help(d["pinned"].bool ? "Unpin" : "Pin to the top").coachOnly()
                Button { editing = d } label: { Image(systemName: "pencil") }.help("Edit").coachOnly()
                Button { deleting = d } label: { Image(systemName: "trash") }.help("Delete").coachOnly()
            }
            .buttonStyle(.plain).foregroundStyle(Color.jagMute).font(.system(size: 13))
            }
        }
        .padding(compact ? 12 : 14)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.line))
        .opacity(expired(d) ? 0.55 : 1)
    }
}

struct AnnouncementEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    @State private var d: JSON = [:]
    @State private var expires = true

    var body: some View {
        EditorSheet(title: doc == nil ? "New Announcement" : "Edit Announcement", saveTitle: doc == nil ? "Post" : "Save",
                    canSave: !(d["title"]?.str ?? "").trimmingCharacters(in: .whitespaces).isEmpty,
                    onSave: save) {
            TextField("Headline", text: field($d, "title"))
            TextField("Message", text: field($d, "body"), axis: .vertical).lineLimit(3...10)
            Picker("Priority", selection: field($d, "priority")) {
                Text("Normal").tag("normal")
                Text("Important").tag("important")
            }
            .pickerStyle(.segmented)
            Toggle("Pin to the top", isOn: boolField($d, "pinned"))
            DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
            Toggle("Hide automatically", isOn: $expires)
            if expires { DatePicker("Hide after", selection: dateField($d, "expires"), displayedComponents: .date) }
            TextField("Link (optional)", text: field($d, "link"))
        }
        .onAppear {
            d = doc?.data ?? ["title": "", "body": "", "priority": "normal", "pinned": false, "date": .string(Dates.today),
                              "expires": .string(Dates.iso.string(from: Date().addingTimeInterval(86400 * 14))), "link": ""]
            expires = !(d["expires"]?.str ?? "").isEmpty
        }
    }

    func save() {
        var out = d
        if !expires { out["expires"] = "" }
        if let doc { hub.save(doc.path, out) } else {
            out["created"] = .n(Int(Date().timeIntervalSince1970 * 1000))
            _ = hub.add("announcements", out)
        }
    }
}
