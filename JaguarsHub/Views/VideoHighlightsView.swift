import SwiftUI

/// Video highlights for the Roster page and player pages.
/// Stored in the "videos" collection: { title, pid, asset (an uploaded video) or link (YouTube, Hudl…), date, desc }.
struct VideoHighlightsSection: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    @Environment(\.openURL) private var openURL
    /// Only this player's videos (player pages); nil shows the whole team.
    var pid: String? = nil
    @State private var playing: Doc?
    @State private var editing: Doc?
    @State private var adding = false
    @State private var deleting: Doc?
    @State private var player = "All"

    var all: [Doc] {
        (hub.list("videos") + hub.list("gallery").filter { $0["kind"].str == "video" })
            .filter { pid == nil || $0["pid"].str == pid }
            .sorted { ($0["date"].str, $0["created"].int) > ($1["date"].str, $1["created"].int) }
    }

    var videos: [Doc] { all.filter { player == "All" || $0["pid"].str == player } }

    /// Players who have at least one video, for the filter chips.
    var tagged: [Doc] {
        let ids = Set(all.map { $0["pid"].str })
        return hub.players.filter { ids.contains($0.key) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "play.rectangle.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.jagPink)
                    .neon(.jagPink, radius: 6)
                Text("VIDEO HIGHLIGHTS").font(.jagDisplay(compact ? 15 : 17)).foregroundStyle(Color.jagTitle).neon(.jagPink, radius: 8)
                if !all.isEmpty { Text("\(all.count)").font(.jagBody(12, weight: .bold)).foregroundStyle(Color.jagMute) }
                Spacer()
                Button { adding = true } label: { Label(compact ? "Add" : "Add Highlight", systemImage: "plus") }
                    .buttonStyle(.jag(.jagPink, prominent: true, compact: true)).coachOnly()
            }
            if pid == nil && tagged.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("All", photo: nil, on: player == "All") { player = "All" }
                        ForEach(tagged) { p in
                            chip(String(p["name"].str.split(separator: " ").first ?? ""), photo: p, on: player == p.key) { player = p.key }
                        }
                    }
                }
            }
            if videos.isEmpty && !hub.role.isCoach {
                Text("No videos yet.").font(.jagBody(13)).foregroundStyle(Color.jagMute)
            } else if videos.isEmpty {
                emptyCard
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: compact ? 12 : 16) {
                        ForEach(videos) { v in
                            Button { open(v) } label: { VideoCard(v: v, showPlayer: pid == nil) }
                                .buttonStyle(RosterCardPress())
                                .overlay(alignment: .topTrailing) {
                                    Button { deleting = v } label: {
                                        Image(systemName: "trash.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                            .frame(width: 30, height: 30)
                                            .background(Color.black.opacity(0.6), in: Circle())
                                            .overlay(Circle().stroke(Color.white.opacity(0.25)))
                                    }
                                    .buttonStyle(.plain).padding(8)
                                    .help("Delete this video").coachOnly()
                                    .accessibilityLabel("Delete \(VideoLinks.title(v))")
                                }
                                .contextMenu {
                                    Button("Edit…") { editing = v }.coachOnly()
                                    if !v["link"].str.isEmpty, let u = URL(string: v["link"].str) { Link("Open Link", destination: u) }
                                    Divider()
                                    Button("Delete", role: .destructive) { deleting = v }.coachOnly()
                                }
                        }
                    }
                    .padding(.vertical, 10).padding(.horizontal, 2)
                }
                Text((Platform.isMac ? "Click a video to play it" : "Tap a video to play it")
                     + (hub.role.isCoach ? (Platform.isMac ? " · right-click to edit" : " · press and hold to edit") + " · trash button to delete" : ""))
                    .font(.jagBody(11.5)).foregroundStyle(Color.jagMute)
            }
        }
        .padding(compact ? 14 : 18)
        .background(LinearGradient(colors: [Color.jagPink.opacity(0.10), Color.jagBlue.opacity(0.05), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22))
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.jagPink.opacity(0.3)))
        .sheet(item: $playing) { v in VideoPlayerSheet(v: v, onDelete: hub.role.isCoach ? { remove(v) } : nil) }
        .sheet(isPresented: $adding) { VideoEditor(doc: nil, pid: pid) }
        .sheet(item: $editing) { VideoEditor(doc: $0, pid: pid) }
        .confirmationDialog("Delete this video?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Video", role: .destructive) { if let d = deleting { remove(d) } }
        } message: {
            Text(deleting?.collection == "gallery" ? "It will also be removed from the Gallery. This can't be undone." : "This can't be undone.")
        }
    }

    /// Deletes the record and, for uploaded clips, the video file.
    func remove(_ d: Doc) {
        hub.delete(d.path)
        let a = d["asset"].str
        if !a.isEmpty { Task { await MediaStore.shared.remove(a) } }
    }

    func open(_ v: Doc) {
        if !v["asset"].str.isEmpty { playing = v }
        else if let u = URL(string: v["link"].str) { openURL(u) }
    }

    var emptyCard: some View {
        Button { adding = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "video.badge.plus").font(.system(size: 26)).foregroundStyle(Color.jagPink)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Add the first highlight").font(.jagBody(15, weight: .bold)).foregroundStyle(Color.jagTitle)
                    Text("Upload a clip or paste a YouTube, Hudl or Instagram link, and tag the player.")
                        .font(.jagBody(12.5)).foregroundStyle(Color.jagMute).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.jagPink.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
            .contentShape(Rectangle())
        }
        .buttonStyle(RosterCardPress())
    }

    func chip(_ title: String, photo: Doc?, on: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            HStack(spacing: 6) {
                if let photo { Avatar(name: photo["name"].str, photo: photo["photo"].str, size: 20) }
                Text(title).font(.jagBody(12.5, weight: .semibold))
            }
            .padding(.leading, photo == nil ? 12 : 5).padding(.trailing, 12).padding(.vertical, 5)
            .foregroundStyle(on ? Color.white : Color.jagInk)
            .background(on ? Color.jagPink.opacity(0.85) : Theme.wash(0.06), in: Capsule())
            .overlay(Capsule().stroke(on ? Color.clear : Theme.line))
            .glow(color: on ? Color.jagPink.opacity(0.6) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
    }
}

/// One video: 16:9 thumbnail with a play button, duration-free title strip and the tagged player.
struct VideoCard: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.isCompact) private var compact
    let v: Doc
    var showPlayer = true
    @State private var hover = false

    var width: CGFloat { compact ? 240 : 300 }

    var body: some View {
        let p = hub.doc("players/" + v["pid"].str)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                thumbnail.frame(width: width, height: width * 9 / 16).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                Image(systemName: v["asset"].str.isEmpty ? "arrow.up.right.circle.fill" : "play.circle.fill")
                    .font(.system(size: hover ? 50 : 42)).foregroundStyle(.white, Color.jagPink.opacity(0.9))
                    .neon(.jagPink, radius: hover ? 14 : 8)
                if let source {
                    Text(source.uppercased()).font(.jagKicker(8.5)).tracking(1).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.black.opacity(0.6), in: Capsule())
                        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .frame(width: width, height: width * 9 / 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(VideoLinks.title(v)).font(.jagBody(14, weight: .bold)).foregroundStyle(Color.jagTitle).lineLimit(1)
                HStack(spacing: 6) {
                    if showPlayer, let p {
                        Avatar(name: p["name"].str, photo: p["photo"].str, size: 20)
                        Text(p["name"].str).font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagInk).lineLimit(1)
                    } else if showPlayer {
                        Text("Team").font(.jagBody(12, weight: .semibold)).foregroundStyle(Color.jagInk)
                    }
                    Spacer(minLength: 4)
                    if !v["date"].str.isEmpty { Text(Dates.short(v["date"].str)).font(.jagBody(11.5)).foregroundStyle(Color.jagMute) }
                }
            }
            .padding(10)
            .frame(width: width, alignment: .leading)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(hover ? Color.jagPink : Theme.line, lineWidth: hover ? 1.5 : 1))
        .glow(color: hover ? Color.jagPink.opacity(0.45) : .black.opacity(0.25), radius: hover ? 16 : 5, y: hover ? 6 : 2)
        .offset(y: hover ? -3 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { hover = h } }
    }

    @ViewBuilder var thumbnail: some View {
        if !v["asset"].str.isEmpty {
            MediaImage(id: v["asset"].str)
        } else if let yt = VideoLinks.youTubeID(v["link"].str), let u = URL(string: "https://img.youtube.com/vi/\(yt)/hqdefault.jpg") {
            AsyncImage(url: u) { img in img.resizable().aspectRatio(contentMode: .fill) } placeholder: { placeholder }
        } else {
            placeholder
        }
    }

    var placeholder: some View {
        LinearGradient(colors: [Color.jagPink.opacity(0.45), Color.jagBlue.opacity(0.35), Color(hex: 0x0B0D14)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay(Image(systemName: "basketball.fill").font(.system(size: 60)).foregroundStyle(.white.opacity(0.08)).rotationEffect(.degrees(-15)))
    }

    var source: String? {
        if !v["asset"].str.isEmpty { return nil }
        return VideoLinks.sourceName(v["link"].str)
    }
}

enum VideoLinks {
    /// Highlights have a title; Gallery videos have a caption.
    static func title(_ v: Doc) -> String {
        let t = v.collection == "gallery" ? v["caption"].str : v["title"].str
        return t.isEmpty ? (v.collection == "gallery" ? "Jaguars video" : "Highlight") : t
    }

    static func youTubeID(_ link: String) -> String? {
        guard let u = URL(string: link), let host = u.host?.lowercased() else { return nil }
        if host.contains("youtu.be") { return u.pathComponents.dropFirst().first }
        guard host.contains("youtube.com") else { return nil }
        if let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value { return v }
        let parts = u.pathComponents
        if let i = parts.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }), i + 1 < parts.count { return parts[i + 1] }
        return nil
    }

    static func sourceName(_ link: String) -> String? {
        guard let host = URL(string: link)?.host?.lowercased() else { return nil }
        if host.contains("youtu") { return "YouTube" }
        if host.contains("hudl") { return "Hudl" }
        if host.contains("instagram") { return "Instagram" }
        if host.contains("tiktok") { return "TikTok" }
        if host.contains("maxpreps") { return "MaxPreps" }
        return host.replacingOccurrences(of: "www.", with: "")
    }
}

struct VideoPlayerSheet: View {
    @EnvironmentObject var hub: HubStore
    @Environment(\.dismiss) private var dismiss
    let v: Doc
    var onDelete: (() -> Void)? = nil
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            MediaPlayerView(id: v["asset"].str).macFrame(minWidth: 800, minHeight: 450).background(.black)
            HStack(spacing: 10) {
                if let p = hub.doc("players/" + v["pid"].str) { Avatar(name: p["name"].str, photo: p["photo"].str, size: 30) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(VideoLinks.title(v)).font(.jagBody(15, weight: .bold))
                    let sub = [hub.playerName(v["pid"].str), Dates.pretty(v["date"].str), v["desc"].str].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !sub.isEmpty { Text(sub).font(.jagBody(12)).foregroundStyle(Color.jagMute).lineLimit(2) }
                }
                Spacer()
                if onDelete != nil {
                    Button(role: .destructive) { confirming = true } label: { Label("Delete", systemImage: "trash") }
                        .buttonStyle(.jag(.jagPink, prominent: false, compact: true))
                }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag(.jagPink, prominent: true, compact: true))
            }
            .padding(12)
        }
        .background(Theme.sheet.ignoresSafeArea())
        .confirmationDialog("Delete this video?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete Video", role: .destructive) { dismiss(); onDelete?() }
        } message: {
            Text(v.collection == "gallery" ? "It will also be removed from the Gallery. This can't be undone." : "This can't be undone.")
        }
    }
}

struct VideoEditor: View {
    @EnvironmentObject var hub: HubStore
    let doc: Doc?
    var pid: String? = nil
    @State private var d: JSON = [:]
    @State private var source = "Upload"
    @State private var picking = false
    @State private var uploading = false

    var isGallery: Bool { doc?.collection == "gallery" }

    var hasVideo: Bool { !(d["asset"]?.str ?? "").isEmpty || URL(string: d["link"]?.str ?? "")?.host != nil }

    var body: some View {
        EditorSheet(title: doc == nil ? "New Highlight" : "Edit Highlight", canSave: hasVideo && !uploading,
                    onSave: {
                        if let doc, doc.collection == "gallery" {
                            var g = doc.data
                            g["caption"] = d["title"] ?? ""; g["pid"] = d["pid"] ?? ""; g["date"] = d["date"] ?? g["date"] ?? ""
                            hub.save(doc.path, g); return
                        }
                        if source == "Link" { d["asset"] = "" } else { d["link"] = "" }
                        if (d["title"]?.str ?? "").isEmpty { d["title"] = .string(hub.playerName(d["pid"]?.str ?? "").isEmpty ? "Highlight" : "\(hub.playerName(d["pid"]?.str ?? "")) highlights") }
                        if let doc { hub.save(doc.path, d) } else { hub.add("videos", d) }
                    }) {
            if !isGallery {
                Picker("Video", selection: $source) { Text("Upload a clip").tag("Upload"); Text("Paste a link").tag("Link") }
                    .pickerStyle(.segmented)
            }
            if isGallery {
                HStack(spacing: 12) {
                    MediaImage(id: d["asset"]?.str ?? "").frame(width: 120, height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("From the Gallery").font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
                }
            } else if source == "Upload" {
                HStack {
                    if !(d["asset"]?.str ?? "").isEmpty {
                        MediaImage(id: d["asset"]?.str ?? "").frame(width: 120, height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    Button(uploading ? "Uploading…" : (d["asset"]?.str ?? "").isEmpty ? "Choose Video…" : "Replace Video…") { picking = true }
                        .disabled(uploading)
                    if uploading { ProgressView().controlSize(.small) }
                }
            } else {
                LabeledContent("Link") {
                    TextField("Link", text: field($d, "link"), prompt: Text("YouTube, Hudl, Instagram…")).labelsHidden()
                        .multilineTextAlignment(.trailing).autocorrectionDisabled()
                }
            }
            LabeledContent("Title") {
                TextField("Title", text: field($d, "title"), prompt: Text("e.g. 12 pts vs Columbus")).labelsHidden().multilineTextAlignment(.trailing)
            }
            Picker("Player", selection: field($d, "pid")) {
                Text("Whole team").tag("")
                ForEach(hub.players) { Text($0["name"].str).tag($0.key) }
            }
            DatePicker("Date", selection: dateField($d, "date"), displayedComponents: .date)
            if !isGallery {
                LabeledContent("Notes") {
                    TextField("Notes", text: field($d, "desc"), prompt: Text("Optional")).labelsHidden().multilineTextAlignment(.trailing)
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.movie]) { r in
            guard case .success(let url) = r else { return }
            uploading = true
            Task {
                defer { uploading = false }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { return }
                if data.count > 100 * 1024 * 1024 { hub.errorText = "\(url.lastPathComponent) is over 100 MB. Trim it, or upload it to YouTube and paste the link."; return }
                do { d["asset"] = .string(try await MediaStore.shared.add(data, type: MediaKind.type(for: url))) }
                catch { hub.errorText = "The video didn't upload. Check the connection and try again." }
            }
        }
        .onAppear {
            if let doc, doc.collection == "gallery" {
                d = ["title": .string(doc["caption"].str), "pid": .string(doc["pid"].str), "asset": .string(doc["asset"].str),
                     "date": .string(doc["date"].str), "desc": "", "link": ""]
                source = "Upload"; return
            }
            d = doc?.data ?? ["title": "", "pid": .string(pid ?? ""), "asset": "", "link": "", "date": .string(Dates.today), "desc": "", "ctx": "Jaguars"]
            source = (doc?["asset"].str ?? "").isEmpty && !(doc?["link"].str ?? "").isEmpty ? "Link" : "Upload"
        }
    }
}
