import SwiftUI
import AVKit

struct EmptyState: View {
    let icon: String, title: String, message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(.tertiary)
            Text(title).font(.title3.weight(.semibold))
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }
}

/// Shows a photo (or a video's first frame) from the team media store.
struct MediaImage: View {
    let id: String
    var contentMode: ContentMode = .fill
    @State private var image: NSImage?
    @State private var failed = false
    @State private var isVideo = false

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: contentMode)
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
        if MediaKind.isVideo(type), let play = MediaStore.shared.playableURL(id) {
            isVideo = true
            let gen = AVAssetImageGenerator(asset: AVURLAsset(url: play))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 800, height: 800)
            if let cg = try? gen.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) {
                image = NSImage(cgImage: cg, size: .zero)
            } else { failed = true }
        } else if let data = await Task.detached(operation: { try? Data(contentsOf: url) }).value, let img = NSImage(data: data) {
            image = img
        } else { failed = true }
    }
}

struct MediaPlayerView: View {
    let id: String
    @State private var player: AVPlayer?
    @State private var isVideo: Bool?
    var body: some View {
        Group {
            if isVideo == true, let player {
                VideoPlayer(player: player).onAppear { player.play() }.onDisappear { player.pause() }
            } else if isVideo == false {
                MediaImage(id: id, contentMode: .fit)
            } else {
                ProgressView()
            }
        }
        .task(id: id) {
            _ = await MediaStore.shared.file(id)
            if MediaKind.isVideo(MediaStore.shared.mimeType(id)), let u = MediaStore.shared.playableURL(id) {
                player = AVPlayer(url: u); isVideo = true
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
            Circle().fill(Color.jagPink.opacity(0.18))
            if !photo.isEmpty {
                MediaImage(id: photo).clipShape(Circle())
            } else {
                Text(initials).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(Color.jagPink)
            }
        }
        .frame(width: size, height: size)
    }
    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}

struct Tag: View {
    let text: String
    var color: Color = .jagBlue
    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}

struct Card<Content: View>: View {
    let title: String
    var icon: String = ""
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon.isEmpty ? "circle" : icon)
                .labelStyle(TitleAndIconLabelStyle())
                .font(.headline)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.06)))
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
            Text(title).font(.headline).padding(.top, 16)
            Form { content }.formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(saveTitle) { onSave(); dismiss() }.keyboardShortcut(.defaultAction).disabled(!canSave)
            }
            .padding(16)
        }
        .frame(minWidth: 460, minHeight: 360)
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
