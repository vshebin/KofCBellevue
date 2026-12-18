//
//  MinutesStore.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/12/26.
//

import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

struct MinutesAttachment: Identifiable, Hashable {
    let id: String      // storage path
    let name: String
    let size: Int
}

struct PickedPDF: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
}

struct PublishedMinutes: Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let publishedAt: Date
    var attachments: [MinutesAttachment] = []
}

@MainActor
final class MinutesPermission: ObservableObject {
    @Published var canEdit = false

    func load() async {
        guard let email = Auth.auth().currentUser?.email?.lowercased() else { return }
        let snap = try? await Firestore.firestore().collection("members").document(email).getDocument()
        let roles = (snap?.data()?["roles"] as? [String] ?? []).map { $0.lowercased() }
        canEdit = roles.contains("admin") || roles.contains("communications")
    }
}

@MainActor
final class MinutesViewModel: ObservableObject {
    @Published var minutes: [PublishedMinutes] = []
    @Published var isLoading = true
    @Published var errorMessage: String?

    var latest: PublishedMinutes? { minutes.first }

    private var listener: ListenerRegistration?

    func start() {
        guard listener == nil else { return }
        listener = Firestore.firestore().collection("minutes")
            .order(by: "publishedAt", descending: true)
            .limit(to: 50)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self else { return }
                    self.isLoading = false
                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }
                    self.errorMessage = nil
                    self.minutes = (snapshot?.documents ?? []).compactMap { doc in
                        let data = doc.data()
                        guard let title = data["title"] as? String,
                              let body = data["body"] as? String,
                              let date = (data["publishedAt"] as? Timestamp)?.dateValue()
                        else { return nil }
                        let raw = data["attachments"] as? [[String: Any]] ?? []
                        let files = raw.compactMap { d -> MinutesAttachment? in
                            guard let name = d["name"] as? String,
                                  let path = d["path"] as? String else { return nil }
                            return MinutesAttachment(id: path, name: name, size: d["size"] as? Int ?? 0)
                        }
                        return PublishedMinutes(id: doc.documentID, title: title, body: body,
                                                publishedAt: date, attachments: files)
                    }
                }
            }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    // MARK: Publish and attach

    static let maxPDFBytes = 10 * 1024 * 1024

    static func publish(title: String, body: String, pdfs: [PickedPDF] = []) async throws {
        let ref = Firestore.firestore().collection("minutes").document()
        let files = try await upload(pdfs, minutesID: ref.documentID)
        let data: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "body": body.trimmingCharacters(in: .whitespacesAndNewlines),
            "publishedAt": Timestamp(date: Date()),
            "publishedBy": Auth.auth().currentUser?.uid ?? "",
            "attachments": files
        ]
        try await ref.setData(data)
    }

    static func addAttachments(_ pdfs: [PickedPDF], to minutesID: String) async throws {
        let files = try await upload(pdfs, minutesID: minutesID)
        try await Firestore.firestore().collection("minutes").document(minutesID)
            .updateData(["attachments": FieldValue.arrayUnion(files)])
    }

    private static func upload(_ pdfs: [PickedPDF], minutesID: String) async throws -> [[String: Any]] {
        var result: [[String: Any]] = []
        for pdf in pdfs {
            let path = "minutes/\(minutesID)/\(UUID().uuidString).pdf"
            let metadata = StorageMetadata()
            metadata.contentType = "application/pdf"
            _ = try await Storage.storage().reference(withPath: path)
                .putDataAsync(pdf.data, metadata: metadata)
            result.append(["name": pdf.name, "path": path, "size": pdf.data.count])
        }
        return result
    }

    static func download(_ file: MinutesAttachment) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = file.name.lowercased().hasSuffix(".pdf") ? file.name : file.name + ".pdf"
        let local = folder.appendingPathComponent(name)
        _ = try await Storage.storage().reference(withPath: file.id).writeAsync(toFile: local)
        return local
    }

    /// Reads files chosen in the file picker. Returns the PDFs and the names that were skipped.
    static func readPDFs(_ urls: [URL]) -> (files: [PickedPDF], skipped: [String]) {
        var files: [PickedPDF] = []
        var skipped: [String] = []
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), data.count <= maxPDFBytes {
                files.append(PickedPDF(name: url.lastPathComponent, data: data))
            } else {
                skipped.append(url.lastPathComponent)
            }
        }
        return (files, skipped)
    }
    
    static func delete(id: String) async throws {
        try await Firestore.firestore().collection("minutes").document(id).delete()
    }
}
