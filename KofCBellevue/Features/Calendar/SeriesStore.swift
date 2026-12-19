//
//  SeriesStore.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/13/26.
//

import SwiftUI
import Combine
import FirebaseFirestore

@MainActor
final class SeriesStore: ObservableObject {
    @Published private(set) var series: [EventSeries] = []
    @Published var errorMessage: String?
    private var listener: ListenerRegistration?

    private var collection: CollectionReference {
        Firestore.firestore().collection("eventSeries")
    }

    func start() {
        ReminderScheduler.shared.start()
        guard listener == nil else { return }
        listener = collection.addSnapshotListener { [weak self] snapshot, error in
            let items = snapshot?.documents.compactMap { EventSeries(id: $0.documentID, data: $0.data()) }
            let message = error?.localizedDescription
            Task { @MainActor in
                guard let self else { return }
                if let message {
                    self.errorMessage = "Could not load recurring events: \(message)"
                    // The listener is dead after an error, so clear it to allow a restart.
                    self.listener?.remove()
                    self.listener = nil
                    return
                }
                self.errorMessage = nil
                guard let items else { return }
                self.series = items.sorted { $0.title < $1.title }
                ReminderScheduler.shared.updateSeries(self.series)
            }
        }
    }

    func stop() { listener?.remove(); listener = nil }

    func reset() {
        stop()
        series = []
        ReminderScheduler.shared.updateSeries([])
    }

    func save(_ s: EventSeries) async throws {
        try await collection.document(s.id).setData(s.data)
    }

    func delete(_ s: EventSeries) async throws {
        try await collection.document(s.id).delete()
    }

    func occurrences(from: Date, to: Date) -> [SeriesOccurrence] {
        series.flatMap { $0.occurrences(from: from, to: to) }.sorted { $0.start < $1.start }
    }
}
