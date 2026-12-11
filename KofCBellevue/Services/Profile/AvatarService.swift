//
//  AvatarService.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI
import UIKit
import PhotosUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

@MainActor
final class AvatarService {
    static let shared = AvatarService()

    private let cache = NSCache<NSString, UIImage>()
    private let storage = Storage.storage()
    private let db = Firestore.firestore()

    private func reference(for uid: String) -> StorageReference {
        storage.reference(withPath: "avatars/\(uid)/profile.jpg")
    }

    private var myEmailKey: String? {
        Auth.auth().currentUser?.email?.lowercased()
    }

    func image(for uid: String, version: Date?) async -> UIImage? {
        guard let version else { return nil }
        let key = "\(uid)-\(version.timeIntervalSince1970)" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        guard let data = try? await reference(for: uid).data(maxSize: 1_000_000),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    func myPhotoVersion() async -> Date? {
        guard let key = myEmailKey else { return nil }
        let snapshot = try? await db.collection("members").document(key).getDocument()
        return (snapshot?.data()?["photoUpdatedAt"] as? Timestamp)?.dateValue()
    }

    func upload(_ image: UIImage) async throws {
        guard let user = Auth.auth().currentUser,
              let key = myEmailKey,
              let jpeg = Self.resized(image, maxSide: 512).jpegData(compressionQuality: 0.8)
        else { throw ChatError.notSignedIn }

        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        _ = try await reference(for: user.uid).putDataAsync(jpeg, metadata: metadata)

        try await db.collection("members").document(key)
            .updateData(["photoUpdatedAt": FieldValue.serverTimestamp()])
    }

    func removeMyPhoto() async throws {
        guard let user = Auth.auth().currentUser, let key = myEmailKey else {
            throw ChatError.notSignedIn
        }
        try await reference(for: user.uid).delete()
        try await db.collection("members").document(key)
            .updateData(["photoUpdatedAt": FieldValue.delete()])
    }

    private static func resized(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let scale = maxSide / longest
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: newSize).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

struct AvatarView: View {
    let uid: String
    let name: String
    var version: Date? = nil
    var size: CGFloat = 40

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Circle().fill(Color.secondary.opacity(0.25))
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: version) {
            image = await AvatarService.shared.image(for: uid, version: version)
        }
        .accessibilityHidden(true)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first }.map(String.init).joined().uppercased()
    }
}

struct ProfilePhotoSection: View {

    private enum Strings {
        static let changePhoto = "Change photo"
        static let removePhoto = "Remove photo"
        static let errorTitle = "Photo error"
        static let okButton = "OK"
    }

    let uid: String
    let name: String

    @State private var version: Date?
    @State private var selection: PhotosPickerItem?
    @State private var isWorking = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 10) {
            AvatarView(uid: uid, name: name, version: version, size: 96)
                .overlay { if isWorking { ProgressView() } }

            PhotosPicker(selection: $selection, matching: .images) {
                Text(Strings.changePhoto)
            }

            if version != nil {
                Button(Strings.removePhoto, role: .destructive) {
                    Task { await remove() }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .task { version = await AvatarService.shared.myPhotoVersion() }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            Task { await upload(item) }
        }
        .alert(Strings.errorTitle, isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button(Strings.okButton, role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        isWorking = true
        defer { isWorking = false; selection = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            try await AvatarService.shared.upload(image)
            version = await AvatarService.shared.myPhotoVersion()
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func remove() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await AvatarService.shared.removeMyPhoto()
            version = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}
