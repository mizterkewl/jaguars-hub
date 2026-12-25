import AVFoundation
import Foundation
import UniformTypeIdentifiers

/// Photos and videos: cached on this Mac, fetched from the Supabase "hub-media" bucket when missing.
actor MediaStore {
    static let shared = MediaStore()
    /// The previous app's public fallback for media that never reached Supabase.
    private let legacyRemote = "https://902b4d52-ca15-4d39-847a-ab96f89555e0.frame.claudeusercontent.com/_blob/"
    private var inflight: [String: Task<URL?, Never>] = [:]

    static func validID(_ s: String) -> Bool {
        !s.isEmpty && s.count <= 80 && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    nonisolated func localURL(_ id: String) -> URL { AppPaths.media.appendingPathComponent(id) }
    nonisolated func mimeType(_ id: String) -> String {
        (try? String(contentsOf: AppPaths.media.appendingPathComponent(id + ".type"), encoding: .utf8)) ?? ""
    }
    nonisolated func cachedURL(_ id: String) -> URL? {
        FileManager.default.fileExists(atPath: localURL(id).path) ? localURL(id) : nil
    }

    /// The saved video, ready to play. Files are saved without an extension, so AVFoundation is told the type.
    nonisolated func videoAsset(_ id: String) -> AVURLAsset? {
        guard let src = cachedURL(id) else { return nil }
        if #available(macOS 14, iOS 17, *) {
            return AVURLAsset(url: src, options: [AVURLAssetOverrideMIMETypeKey: mimeType(id)])
        }
        // macOS 13 can't be told the type: give it a link that has an extension. Replace one left pointing
        // somewhere else, because a broken link can't be opened or written over.
        let fm = FileManager.default
        let ext = UTType(mimeType: mimeType(id))?.preferredFilenameExtension ?? "mp4"
        let link = fm.temporaryDirectory.appendingPathComponent(id + "." + ext)
        if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != src.path {
            try? fm.removeItem(at: link)
            try? fm.createSymbolicLink(at: link, withDestinationURL: src)
        }
        return AVURLAsset(url: link)
    }

    func file(_ id: String) async -> URL? {
        guard Self.validID(id) else { return nil }
        if let u = cachedURL(id) { return u }
        if let t = inflight[id] { return await t.value }
        let t = Task<URL?, Never> { await self.fetch(id) }
        inflight[id] = t
        let r = await t.value
        inflight[id] = nil
        return r
    }

    private func save(_ id: String, _ d: Data, _ type: String) -> URL {
        try? d.write(to: localURL(id), options: .atomic)
        try? type.write(to: AppPaths.media.appendingPathComponent(id + ".type"), atomically: true, encoding: .utf8)
        return localURL(id)
    }

    private func fetch(_ id: String) async -> URL? {
        if let (d, t) = try? await Supabase.shared.download(id), !d.isEmpty { return save(id, d, t) }
        if let u = URL(string: legacyRemote + id),
           let (d, r) = try? await URLSession.shared.data(from: u),
           let h = r as? HTTPURLResponse, h.statusCode == 200, !d.isEmpty {
            return save(id, d, h.mimeType ?? "application/octet-stream")
        }
        return nil
    }

    /// Saves locally and uploads. Returns the new media id.
    func add(_ data: Data, type: String, prefix: String = "") async throws -> String {
        try await put(IDs.media(prefix: prefix), data, type: type)
    }

    /// Saves locally and uploads under a fixed id. Returns the id.
    @discardableResult
    func put(_ id: String, _ data: Data, type: String) async throws -> String {
        _ = save(id, data, type)
        try await Supabase.shared.upload(id, data: data, type: type)
        return id
    }

    func remove(_ id: String) async {
        guard Self.validID(id) else { return }
        try? FileManager.default.removeItem(at: localURL(id))
        try? FileManager.default.removeItem(at: AppPaths.media.appendingPathComponent(id + ".type"))
        await Supabase.shared.removeObject(id)
    }

    /// One-time import of the previous app's photos so nothing is lost when it is removed.
    nonisolated static func importLegacy() {
        let fm = FileManager.default
        let marker = AppPaths.dir.appendingPathComponent(".imported-legacy")
        guard !fm.fileExists(atPath: marker.path) else { return }
        let old = AppPaths.legacy.appendingPathComponent("photos")
        if let items = try? fm.contentsOfDirectory(atPath: old.path) {
            for name in items where !fm.fileExists(atPath: AppPaths.media.appendingPathComponent(name).path) {
                try? fm.copyItem(at: old.appendingPathComponent(name), to: AppPaths.media.appendingPathComponent(name))
            }
        }
        fm.createFile(atPath: marker.path, contents: Data())
    }
}

enum MediaKind {
    static func type(for url: URL) -> String {
        UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }
    static func isVideo(_ type: String) -> Bool { type.hasPrefix("video") }
}
