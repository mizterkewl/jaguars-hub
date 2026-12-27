import SwiftUI

/// A player's photo gallery: Gallery photos tagged with this player (the Gallery's "pid"), plus a quick tagging sheet.
struct PlayerPhotosSection: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    let pid: String
    @State private var viewing: Doc?
    @State private var tagging = false
    @State private var showAll = false

    var photos: [Doc] {
        hub.list("gallery")
            .filter { $0["pid"].str == pid && $0["kind"].str != "video" }
            .sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
    }

    var body: some View {
        let all = photos
        let limit = compact ? 6 : 12
        let shown = showAll ? all : Array(all.prefix(limit))
        HomeSection(title: "Photos", icon: "photo.stack.fill", color: .jagBlue) {
            Button { tagging = true } label: { Label(compact ? "Tag" : "Tag Photos", systemImage: "tag.fill") }
                .buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
                .coachOnly()
        } content: {
            if all.isEmpty && !hub.role.isCoach {
                Text("No photos of this player yet.").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else if all.isEmpty {
                Button { tagging = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 26)).foregroundStyle(Color.jagBlue)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("No tagged photos yet").font(.jagBody(15, weight: .bold)).foregroundStyle(Color.jagTitle)
                            Text("Pick this player's photos from the Gallery and they'll show up here.")
                                .font(.jagBody(12.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.jagBlue.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                    .contentShape(Rectangle())
                }
                .buttonStyle(RosterCardPress())
            } else {
                Text("\(all.count) photo\(all.count == 1 ? "" : "s")").font(.jagBody(12)).foregroundStyle(Color.jagMute)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 96 : 150), spacing: 8)], spacing: 8) {
                    ForEach(shown) { g in
                        Button { viewing = g } label: { PhotoTile(g: g) }
                            .buttonStyle(RosterCardPress())
                            .contextMenu {
                                Button("Untag from this player") { hub.update(g.path) { $0["pid"] = "" } }.coachOnly()
                            }
                    }
                }
                if all.count > limit {
                    Button { withAnimation(.snappy) { showAll.toggle() } } label: {
                        Label(showAll ? "Show fewer" : "Show all \(all.count) photos", systemImage: showAll ? "chevron.up" : "chevron.down")
                            .font(.jagBody(12.5, weight: .semibold))
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.jagBlue)
                }
            }
        }
        .sheet(item: $viewing) { g in MediaDetail(doc: g, items: all) { viewing = nil } }
        .sheet(isPresented: $tagging) { PhotoTagger(pid: pid) }
    }
}

/// Square photo that lifts and glows on hover.
struct PhotoTile: View {
    let g: Doc
    @State private var hover = false
    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { MediaImage(id: g["asset"].str).scaleEffect(hover ? 1.06 : 1) }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(hover ? Color.jagBlue : Theme.line, lineWidth: hover ? 1.5 : 1))
            .glow(color: hover ? Color.jagBlue.opacity(0.5) : .clear, radius: 10)
            .contentShape(Rectangle())
            .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
    }
}

/// Pick Gallery photos to tag with a player. Photos tagged with someone else aren't offered, so no tag gets taken away.
struct PhotoTagger: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isCompact) private var compact
    let pid: String
    @State private var picked = Set<String>()
    @State private var loaded = false

    var candidates: [Doc] {
        hub.list("gallery")
            .filter { $0["kind"].str != "video" && ($0["pid"].str.isEmpty || $0["pid"].str == pid) }
            .sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
    }

    /// Photos grouped by the day they were added.
    var days: [(String, [Doc])] {
        Dictionary(grouping: candidates) { $0["date"].str }.sorted { $0.key > $1.key }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Avatar(name: hub.playerName(pid), photo: hub.doc("players/" + pid)?["photo"].str ?? "", size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("TAG PHOTOS").font(.jagDisplay(15)).foregroundStyle(Color.jagTitle).neon(.jagBlue, radius: 6)
                    Text("Tap the photos \(hub.playerName(pid)) is in").font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(1)
                }
                Spacer()
            }
            .padding(16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(days, id: \.0) { day, items in
                        let paths = Set(items.map(\.path)), allOn = paths.isSubset(of: picked)
                        HStack {
                            Kicker(text: day.isEmpty ? "Undated" : Dates.pretty(day), color: .jagBlue)
                            Spacer()
                            Button(allOn ? "Clear day" : "Select day (\(items.count))") {
                                if allOn { picked.subtract(paths) } else { picked.formUnion(paths) }
                            }
                            .buttonStyle(.plain).font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagBlue)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 92 : 120), spacing: 6)], spacing: 6) {
                            ForEach(items) { g in
                                let on = picked.contains(g.path)
                                Button { if on { picked.remove(g.path) } else { picked.insert(g.path) } } label: {
                                    Color.clear.aspectRatio(1, contentMode: .fit)
                                        .overlay { MediaImage(id: g["asset"].str) }
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.jagBlue : .clear, lineWidth: 3))
                                        .overlay(alignment: .topTrailing) {
                                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                                .font(.title3).foregroundStyle(on ? Color.white : Color.white.opacity(0.85), on ? Color.jagBlue : .clear)
                                                .shadow(radius: 3).padding(5)
                                        }
                                        .opacity(on ? 1 : 0.85)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 16)
            }
            HStack {
                Text("\(picked.count) selected").font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag(.jagBlue, prominent: false, compact: true))
                Button("Save") { save(); dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.jag(.jagBlue, prominent: true, compact: true))
            }
            .padding(14)
        }
        .macFrame(minWidth: 720, minHeight: 620)
        .background(JagBackground())
        .onAppear {
            guard !loaded else { return }
            picked = Set(candidates.filter { $0["pid"].str == pid }.map(\.path)); loaded = true
        }
    }

    func save() {
        for g in candidates {
            let want = picked.contains(g.path), has = g["pid"].str == pid
            if want && !has { hub.update(g.path) { $0["pid"] = .string(pid) } }
            if !want && has { hub.update(g.path) { $0["pid"] = "" } }
        }
    }
}
