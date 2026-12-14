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

struct PublishedMinutes: Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let publishedAt: Date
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
                        return PublishedMinutes(id: doc.documentID, title: title, body: body, publishedAt: date)
                    }
                }
            }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    static func publish(title: String, body: String) async throws {
        let data: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "body": body.trimmingCharacters(in: .whitespacesAndNewlines),
            "publishedAt": Timestamp(date: Date()),
            "publishedBy": Auth.auth().currentUser?.uid ?? ""
        ]
        try await Firestore.firestore().collection("minutes").addDocument(data: data)
    }
}
