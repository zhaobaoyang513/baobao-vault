import Foundation
import UIKit
import AVFoundation

struct VaultItem: Identifiable {
    let id: String
    let url: URL
    let isVideo: Bool
    let date: Date
    var thumbnail: UIImage?
}

struct Album: Identifiable {
    let id: String
    let name: String
    let count: Int
    var cover: UIImage?
}

final class VaultStore: ObservableObject {
    @Published var items: [VaultItem] = []
    @Published var albums: [Album] = []
    @Published var currentAlbum: String? = nil

    private var baseDir: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
        return d
    }

    private func dir(for album: String?) -> URL {
        guard let album, !album.isEmpty else { return baseDir }
        let d = baseDir.appendingPathComponent(album, isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
        return d
    }

    private func mediaFiles(in directory: URL) -> [URL] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey])) ?? []
        return files.filter { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir { return false }
            let ext = url.pathExtension.lowercased()
            return ["mp4", "mov", "m4v", "jpg", "jpeg", "png", "heic", "heif", "gif", "webp"].contains(ext)
        }
    }

    private func makeItem(_ url: URL) -> VaultItem {
        let ext = url.pathExtension.lowercased()
        let isVideo = ["mp4", "mov", "m4v"].contains(ext)
        let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        var thumb: UIImage?
        if isVideo {
            let asset = AVURLAsset(url: url)
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 400, height: 400)
            if let cg = try? gen.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) {
                thumb = UIImage(cgImage: cg)
            }
        } else if let img = UIImage(contentsOfFile: url.path) {
            thumb = img.preparingThumbnail(of: CGSize(width: 400, height: 400)) ?? img
        }
        return VaultItem(id: url.path, url: url, isVideo: isVideo, date: date, thumbnail: thumb)
    }

    func reloadAlbums() {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(at: baseDir, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        var result: [Album] = []
        let rootFiles = mediaFiles(in: baseDir)
        result.append(Album(id: "", name: "未分类", count: rootFiles.count,
                            cover: rootFiles.sorted { $0.lastPathComponent > $1.lastPathComponent }.first.map { makeItem($0).thumbnail } ?? nil))
        for url in entries {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            let files = mediaFiles(in: url)
            let cover = files.sorted { $0.lastPathComponent > $1.lastPathComponent }.first.map { makeItem($0).thumbnail } ?? nil
            result.append(Album(id: url.lastPathComponent, name: url.lastPathComponent, count: files.count, cover: cover))
        }
        albums = result
    }

    func openAlbum(_ album: String?) {
        currentAlbum = album
        reload()
    }

    func reload() {
        items = mediaFiles(in: dir(for: currentAlbum)).map(makeItem).sorted { $0.date > $1.date }
        reloadAlbums()
    }

    func createAlbum(name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        guard !clean.isEmpty else { return }
        _ = dir(for: clean)
        reloadAlbums()
    }

    func deleteAlbum(_ album: Album) {
        guard !album.id.isEmpty else { return }
        try? FileManager.default.removeItem(at: dir(for: album.id))
        if currentAlbum == album.id { currentAlbum = nil }
        reload()
    }

    func save(data: Data, ext: String) {
        let name = "\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).\(ext)"
        let dest = dir(for: currentAlbum).appendingPathComponent(name)
        try? data.write(to: dest, options: [.completeFileProtection])
    }

    func move(_ item: VaultItem, to album: String?) {
        let dest = dir(for: album).appendingPathComponent(item.url.lastPathComponent)
        try? FileManager.default.moveItem(at: item.url, to: dest)
        reload()
    }

    func delete(_ item: VaultItem) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }
}
