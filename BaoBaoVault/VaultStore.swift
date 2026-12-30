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

final class VaultStore: ObservableObject {
    @Published var items: [VaultItem] = []

    private var dir: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
        return d
    }

    func reload() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])) ?? []
        items = files.compactMap { url in
            let ext = url.pathExtension.lowercased()
            let isVideo = ["mp4", "mov", "m4v"].contains(ext)
            let isPhoto = ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp"].contains(ext)
            guard isVideo || isPhoto else { return nil }
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            var thumb: UIImage?
            if isPhoto {
                thumb = UIImage(contentsOfFile: url.path)
            } else {
                let asset = AVURLAsset(url: url)
                let gen = AVAssetImageGenerator(asset: asset)
                gen.appliesPreferredTrackTransform = true
                if let cg = try? gen.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) {
                    thumb = UIImage(cgImage: cg)
                }
            }
            return VaultItem(id: url.lastPathComponent, url: url, isVideo: isVideo, date: date, thumbnail: thumb)
        }.sorted { $0.date > $1.date }
    }

    func save(data: Data, ext: String) {
        let name = "\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).\(ext)"
        let dest = dir.appendingPathComponent(name)
        try? data.write(to: dest, options: [.completeFileProtection])
        reload()
    }

    func delete(_ item: VaultItem) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }
}
