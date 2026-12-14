//
//  BannerManagementViewModel.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/11/26.
//

import SwiftUI
import Combine
import UIKit
import FirebaseFirestore

enum BannerSyncError: LocalizedError {
    case imageRequired
    case imageTooLarge

    var errorDescription: String? {
        switch self {
        case .imageRequired: return "Choose an image before saving this banner."
        case .imageTooLarge: return "This image is too large to share. Choose a smaller image."
        }
    }
}

@MainActor
final class BannerManagementViewModel: ObservableObject {
    @Published private(set) var banners: [BannerContent] = []
    @Published var errorMessage: String?
    @Published private(set) var latestMinutesBanner: BannerContent?
    let imageStore = BannerImageStore()
    private let repository: any BannerRepository
    private var listener: ListenerRegistration?

    private var collection: CollectionReference {
        Firestore.firestore().collection("banners")
    }

    init(repository: any BannerRepository) {
        self.repository = repository
        do { banners = try repository.load().filter { $0.slot.isEditable } }
        catch { errorMessage = "Could not load saved banners: \(error.localizedDescription)" }
    }

    // MARK: Reading

    func start() {
        guard listener == nil else { return }
        listener = collection.addSnapshotListener { [weak self] snapshot, error in
            Task { @MainActor in self?.handle(snapshot, error) }
        }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    private func handle(_ snapshot: QuerySnapshot?, _ error: Error?) {
        if let error {
            errorMessage = "Could not load banners: \(error.localizedDescription)"
            return
        }
        guard let snapshot else { return }
        if snapshot.isEmpty && snapshot.metadata.isFromCache { return }

        var next: [BannerContent] = []
        for doc in snapshot.documents {
            guard let id = Int(doc.documentID),
                  let slot = BannerSlot(rawValue: id),
                  slot.isEditable else { continue }
            let d = doc.data()
            func text(_ key: String) -> String? {
                (d[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
            }

            var c = BannerContent(slot: slot)
            c.title = (d["title"] as? String) ?? ""
            c.subtitle = (d["subtitle"] as? String) ?? ""
            c.imageDescription = (d["imageDescription"] as? String) ?? ""
            c.isPublished = (d["isPublished"] as? Bool) ?? false
            c.isEnabled = (d["isEnabled"] as? Bool) ?? true
            c.linkButtonTitle = text("linkButtonTitle")
            c.linkURL = text("linkURL")
            c.imageFit = text("imageFit")
            c.textAbove = d["textAbove"] as? Bool
            c.imageRevision = (d["imageRevision"] as? NSNumber)?.intValue

            let old = banners.first { $0.slot == slot }
            if let bytes = d["imageData"] as? Data {
                if let old,
                   old.imageRevision == c.imageRevision,
                   imageStore.image(named: old.imageFilename) != nil {
                    c.imageFilename = old.imageFilename
                } else if let name = try? imageStore.save(bytes) {
                    c.imageFilename = name
                    imageStore.remove(old?.imageFilename)
                }
            }
            next.append(c)
        }

        for old in banners where !next.contains(where: { $0.slot == old.slot }) {
            imageStore.remove(old.imageFilename)
        }
        banners = next
        try? repository.save(next)
    }

    // MARK: Home

    func content(for slot: BannerSlot) -> BannerContent {
        banners.first { $0.slot == slot } ?? BannerContent(slot: slot)
    }

    var visibleBanners: [BannerContent] {
        let welcome = BannerContent(slot: .welcome, title: "Welcome, brothers",
                                    subtitle: "Stay connected with your Bellevue community.",
                                    imageDescription: "Council church", isPublished: true)
        var result = [welcome]
        result += banners.filter {
            $0.slot.isEditable && $0.isPublished && $0.isEnabled
                && imageStore.image(named: $0.imageFilename) != nil
        }.sorted { $0.slot.rawValue < $1.slot.rawValue }
        if let minutes = latestMinutesBanner, minutes.isPublished, minutes.isEnabled {
            result.append(minutes)
        }
        return result
    }

    func setLatestMinutesBanner(_ banner: BannerContent?) {
        guard banner == nil || banner?.slot == .minutes else { return }
        latestMinutesBanner = banner
    }

    // MARK: Writing

    func save(_ content: BannerContent, imageData: Data?, publish: Bool) async throws {
        guard content.slot.isEditable else { return }

        var payload: [String: Any] = [
            "slot": content.slot.rawValue,
            "title": content.title,
            "subtitle": content.subtitle,
            "imageDescription": content.imageDescription,
            "isPublished": publish,
            "isEnabled": content.isEnabled,
            "linkButtonTitle": content.linkButtonTitle ?? "",
            "linkURL": content.linkURL ?? "",
            "imageFit": content.imageFit ?? "",
            "textAbove": content.textAbove ?? false,
            "updatedAt": FieldValue.serverTimestamp()
        ]

        if let imageData {
            payload["imageData"] = try Self.compressedJPEG(from: imageData)
            payload["imageRevision"] = Int(Date().timeIntervalSince1970 * 1000)
        } else if imageStore.image(named: content.imageFilename) == nil {
            throw BannerSyncError.imageRequired
        }

        try await collection.document(String(content.slot.rawValue))
            .setData(payload, merge: true)
    }

    func remove(_ slot: BannerSlot) async throws {
        guard slot.isEditable else { return }
        try await collection.document(String(slot.rawValue)).delete()
    }

    // MARK: Image compression

    private static func compressedJPEG(from data: Data) throws -> Data {
        guard let image = UIImage(data: data) else { throw BannerStoreError.invalidImage }
        for maxSide in [1600.0, 1300.0, 1000.0, 700.0] {
            let scaled = image.scaled(toMaxSide: CGFloat(maxSide))
            var quality: CGFloat = 0.85
            while quality >= 0.4 {
                if let jpeg = scaled.jpegData(compressionQuality: quality),
                   jpeg.count <= 700_000 { return jpeg }
                quality -= 0.15
            }
        }
        throw BannerSyncError.imageTooLarge
    }
}

private extension UIImage {
    func scaled(toMaxSide maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let ratio = maxSide / longest
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
