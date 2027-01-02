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
    @State private var at: String?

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
                let items = shown, ids = items.map(\.path)
                HomeDeck(ids: ids, at: $at) { id in
                    if let d = items.first(where: { $0.path == id }) { board(d) }
                }
                if items.count > 1 {
                    DeckRail(ids: ids, at: $at, name: { id in items.first { $0.path == id }?["title"].str ?? "" }) { id, on in
                        if let d = items.first(where: { $0.path == id }) { chip(d, on: on) }
                    }
                }
            }
        }
        .padding(compact ? 14 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.jagGold.opacity(0.12), Color.jagPink.opacity(0.08), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.jagGold.opacity(0.45)))
        .glow(color: .jagGold.opacity(0.18), radius: 22)
        .sheet(isPresented: $creating) { AnnouncementEditor(doc: nil) }
        .sheet(item: $editing) { AnnouncementEditor(doc: $0) }
        .confirmationDialog("Delete this announcement?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let d = deleting { hub.delete(d.path) }; deleting = nil }
        } message: { Text("This can't be undone.") }
    }

    /// One announcement on a marquee, with a row of light bulbs around it.
    func board(_ d: Doc) -> some View {
        let important = d["priority"].str == "important"
        let accent: Color = important ? .jagPink : .jagGold
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if d["pinned"].bool { Image(systemName: "pin.fill").font(.system(size: 12)).foregroundStyle(Color.jagGold).accessibilityLabel("Pinned") }
                Kicker(text: important ? "Important" : "Announcement", color: accent)
                if expired(d) { Tag(text: "Expired", color: .jagMute) }
                Spacer(minLength: 4)
                Text(Dates.pretty(d["date"].str)).font(.jagBody(12)).foregroundStyle(Color.jagMute)
                coachMenu(d).coachOnly()
            }
            Text(d["title"].str.uppercased()).font(.jagDisplay(compact ? 22 : 30)).foregroundStyle(Color.jagTitle).neon(accent, radius: 14)
                .minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            if !d["body"].str.isEmpty {
                Text(d["body"].str).font(.jagBody(compact ? 14.5 : 16)).foregroundStyle(Color.jagInk.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            let photos = NewsView.photos(d)
            if !photos.isEmpty {
                HStack(spacing: 8) {
                    ForEach(photos, id: \.self) { id in
                        MediaImage(id: id).frame(minWidth: 0, maxWidth: compact ? .infinity : 180).frame(height: compact ? 120 : 130)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            Spacer(minLength: 0)
            FlowRow(spacing: 10) {
                Button { nav.openNews(d.path) } label: { Label("Read on News", systemImage: "arrow.right") }
                    .buttonStyle(.jag(accent, prominent: false, compact: true))
                if let u = URL(string: d["link"].str), !d["link"].str.isEmpty {
                    Link(destination: u) { Label("Open Link", systemImage: "link") }.buttonStyle(.jag(.jagCyan, prominent: false, compact: true))
                }
                if !d["expires"].str.isEmpty && !expired(d) {
                    Text("Shows until \(Dates.short(d["expires"].str))").font(.jagBody(12)).foregroundStyle(Color.jagMute).padding(.vertical, 6)
                }
            }
        }
        .padding(compact ? 22 : 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            Image(systemName: "megaphone.fill").font(.system(size: compact ? 110 : 150)).foregroundStyle(accent.opacity(0.07))
                .rotationEffect(.degrees(-12)).offset(x: 16, y: 20).accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [accent.opacity(0.16), .clear], startPoint: .top, endPoint: .bottom))
        .background(Theme.tile)
        .clipShape(shape)
        .overlay(shape.stroke(accent.opacity(0.35)))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous).inset(by: 9)
                .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 15]))
                .glow(color: accent, radius: 4).allowsHitTesting(false)
        }
        .padding(1)
        .opacity(expired(d) ? 0.55 : 1)
    }

    func coachMenu(_ d: Doc) -> some View {
        Menu {
            Button(d["pinned"].bool ? "Unpin" : "Pin to the top", systemImage: d["pinned"].bool ? "pin.slash" : "pin") {
                hub.update(d.path) { $0["pinned"] = .bool(!d["pinned"].bool) }
            }
            Button("Edit", systemImage: "pencil") { editing = d }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = d }
        } label: {
            Label("Edit this announcement", systemImage: "ellipsis.circle").labelStyle(.iconOnly).font(.system(size: 18)).foregroundStyle(Color.jagMute)
        }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Edit this announcement")
    }

    /// The button for one announcement, when there are several.
    func chip(_ d: Doc, on: Bool) -> some View {
        let accent: Color = d["priority"].str == "important" ? .jagPink : .jagGold
        return Text(d["title"].str).font(.jagBody(13, weight: .bold)).lineLimit(1).frame(maxWidth: 200)
            .foregroundStyle(on ? Color.jagTitle : Color.jagMute)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(accent.opacity(on ? 0.25 : 0.06), in: Capsule())
            .overlay(Capsule().stroke(accent.opacity(on ? 0.9 : 0.25)))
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
