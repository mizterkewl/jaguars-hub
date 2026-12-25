import SwiftUI
import AVKit

struct EmptyState: View {
    let icon: String, title: String, message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 38, weight: .light)).foregroundStyle(Color.jagPink).neon(.jagPink, radius: 14)
            Text(title.uppercased()).font(.jagDisplay(18)).foregroundStyle(Color.jagInk)
            Text(message).font(.jagBody(14)).foregroundStyle(Color.jagMute).multilineTextAlignment(.center).frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
}

/// Shows a photo (or a video's first frame) from the team media store.
struct MediaImage: View {
    let id: String
    var contentMode: ContentMode = .fill
    @State private var image: PlatformImage?
    @State private var failed = false
    @State private var isVideo = false

    var body: some View {
        ZStack {
            if let image {
                Image(platformImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "photo").font(.title).foregroundStyle(.tertiary)
            } else {
                ProgressView().controlSize(.small)
            }
            if isVideo {
                Image(systemName: "play.circle.fill").font(.system(size: 30)).foregroundStyle(.white).shadow(radius: 4)
            }
        }
        .task(id: id) { await load() }
    }

    func load() async {
        image = nil; failed = false
        guard !id.isEmpty, let url = await MediaStore.shared.file(id) else { failed = true; return }
        let type = MediaStore.shared.mimeType(id)
        if MediaKind.isVideo(type), let video = MediaStore.shared.videoAsset(id) {
            isVideo = true
            let gen = AVAssetImageGenerator(asset: video)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 800, height: 800)
            if let cg = try? gen.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) {
                image = Platform.image(cg: cg)
            } else { failed = true }
        } else if let data = await Task.detached(operation: { try? Data(contentsOf: url) }).value, let img = Platform.image(data) {
            image = img
        } else { failed = true }
    }
}

/// The system player view (AVPlayerView / AVPlayerViewController). Used instead of SwiftUI's VideoPlayer,
/// which crashes on macOS 27.4 when it is first shown.
#if os(macOS)
struct NativeVideoPlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.controlsStyle = .floating
        v.showsFullScreenToggleButton = true
        v.player = player
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) { if v.player !== player { v.player = player } }
}
#else
struct NativeVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let c = AVPlayerViewController()
        c.player = player
        return c
    }
    func updateUIViewController(_ c: AVPlayerViewController, context: Context) { if c.player !== player { c.player = player } }
}
#endif

struct MediaPlayerView: View {
    let id: String
    @State private var player: AVPlayer?
    @State private var isVideo: Bool?
    var body: some View {
        Group {
            if isVideo == true, let player {
                NativeVideoPlayer(player: player).onAppear { player.play() }.onDisappear { player.pause() }
            } else if isVideo == false {
                MediaImage(id: id, contentMode: .fit)
            } else {
                ProgressView()
            }
        }
        .task(id: id) {
            _ = await MediaStore.shared.file(id)
            if MediaKind.isVideo(MediaStore.shared.mimeType(id)), let video = MediaStore.shared.videoAsset(id) {
                player = AVPlayer(playerItem: AVPlayerItem(asset: video)); isVideo = true
            } else { isVideo = false }
        }
    }
}

struct Avatar: View {
    let name: String
    var photo: String = ""
    var size: CGFloat = 36
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color.jagPink.opacity(0.35), Color(hex: 0x0B0D14)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if !photo.isEmpty {
                MediaImage(id: photo).clipShape(Circle())
            } else {
                Text(initials).font(.jagDisplay(size * 0.34)).foregroundStyle(Color.jagInk)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(Color.jagPink, lineWidth: size > 60 ? 3 : 1.5))
        .shadow(color: .jagPink.opacity(size > 60 ? 0.6 : 0.3), radius: size > 60 ? 14 : 5)
    }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}

struct Tag: View {
    let text: String
    var color: Color = .jagBlue
    var body: some View {
        Text(text).font(.jagBody(11.5, weight: .bold))
            .padding(.horizontal, 9).padding(.vertical, 2)
            .overlay(Capsule().stroke(color, lineWidth: 1))
            .foregroundStyle(color)
            .fixedSize()
    }
}

struct Card<Content: View>: View {
    let title: String
    var icon: String = ""
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if !icon.isEmpty { Image(systemName: icon).foregroundStyle(Color.jagCyan).font(.system(size: 12, weight: .bold)) }
                Kicker(text: title)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard()
    }
}

/// A sheet frame with Cancel / Save buttons.
struct EditorSheet<Content: View>: View {
    let title: String
    var saveTitle = "Save"
    var canSave = true
    let onSave: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(spacing: 0) {
            Text(title.uppercased()).font(.jagDisplay(18)).foregroundStyle(Color.jagInk).neon(.jagPink, radius: 8).padding(.top, 20)
            Form { content }.formStyle(.grouped).scrollContentBackground(.hidden).font(.jagBody(13.5))
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.jag)
                Button(saveTitle) { onSave(); dismiss() }.keyboardShortcut(.defaultAction).disabled(!canSave)
                    .buttonStyle(.jagProminent).opacity(canSave ? 1 : 0.45)
            }
            .padding(16)
        }
        .macFrame(minWidth: 480, minHeight: 380)
        .background(JagBackground())
        .preferredColorScheme(.dark)
    }
}

extension View {
    /// A confirmation step before deleting something.
    func confirmDelete(_ what: String, isPresented: Binding<Bool>, action: @escaping () -> Void) -> some View {
        confirmationDialog("Delete \(what)?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: action)
        } message: { Text("This can't be undone.") }
    }
}

/// Binds a text field to one string field of a JSON record.
func field(_ json: Binding<JSON>, _ key: String) -> Binding<String> {
    Binding(get: { json.wrappedValue[key]?.str ?? "" }, set: { json.wrappedValue[key] = .string($0) })
}

func dateField(_ json: Binding<JSON>, _ key: String) -> Binding<Date> {
    Binding(get: { Dates.day(json.wrappedValue[key]?.str ?? "") ?? Date() },
            set: { json.wrappedValue[key] = .string(Dates.iso.string(from: $0)) })
}

func boolField(_ json: Binding<JSON>, _ key: String) -> Binding<Bool> {
    Binding(get: { json.wrappedValue[key]?.bool ?? false }, set: { json.wrappedValue[key] = .bool($0) })
}

/// "HH:mm" time stored as a string.
func timeField(_ json: Binding<JSON>, _ key: String) -> Binding<Date> {
    Binding(get: {
        let p = (json.wrappedValue[key]?.str ?? "").split(separator: ":").compactMap { Int($0) }
        return Calendar.current.date(bySettingHour: p.first ?? 18, minute: p.count > 1 ? p[1] : 0, second: 0, of: Date()) ?? Date()
    }, set: {
        let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
        json.wrappedValue[key] = .string(String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0))
    })
}

// MARK: Stats leaders

/// One leaderboard: a stat category with its players, best first.
struct StatBoard: Identifiable {
    struct Entry: Identifiable { let id: String; let name: String; let detail: String; let value: Double }
    let title: String, unit: String, color: Color
    var entries: [Entry]
    var id: String { title }
}

/// Top-3 leaderboards side by side, used on Season Stats and on Home.
struct StatsLeaders: View {
    @Environment(\.isCompact) private var compact
    let boards: [StatBoard]
    var minWidth: CGFloat = 200

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 280 : minWidth), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(boards) { board($0) }
        }
    }

    func board(_ b: StatBoard) -> some View {
        let top = b.entries.sorted { $0.value > $1.value }.prefix(3)
        return VStack(alignment: .leading, spacing: 10) {
            Kicker(text: b.title, color: b.color)
            if top.isEmpty {
                Text("No games yet").font(.jagBody(12.5)).foregroundStyle(Color.jagMute)
            }
            ForEach(Array(top.enumerated()), id: \.element.id) { i, r in
                HStack(spacing: 10) {
                    Text("\(i + 1)").font(.jagNumber(16)).foregroundStyle(i == 0 ? b.color : Color.jagMute).frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name.isEmpty ? "Former player" : r.name).font(.jagBody(13.5, weight: i == 0 ? .bold : .medium)).lineLimit(1)
                        if !r.detail.isEmpty { Text(r.detail).font(.jagBody(11)).foregroundStyle(Color.jagMute).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                    Text(String(format: "%.1f", r.value)).font(.jagNumber(i == 0 ? 24 : 18)).foregroundStyle(i == 0 ? b.color : Color.jagInk)
                        .shadow(color: i == 0 ? b.color.opacity(0.7) : .clear, radius: 8)
                    Text(b.unit).font(.jagKicker(8)).foregroundStyle(Color.jagMute)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .jagCard(padding: 14, radius: 18, accent: b.color)
    }
}

/// Shows its content only to the coach. Visitors and players can browse the public sections but not change them.
struct CoachOnly: ViewModifier {
    @EnvironmentObject var hub: HubStore
    @ViewBuilder func body(content: Content) -> some View {
        if hub.role.isCoach { content }
    }
}

extension View {
    func coachOnly() -> some View { modifier(CoachOnly()) }
}
