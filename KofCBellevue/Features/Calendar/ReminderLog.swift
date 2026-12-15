//
//  ReminderLog.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/14/26.
//

import Foundation
import Combine

struct ReminderRecord: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let fire: Date
}

@MainActor
final class ReminderLog: ObservableObject {
    static let shared = ReminderLog()

    @Published private(set) var items: [ReminderRecord] = []
    @Published private(set) var lastSeen: Date

    private let key = "koc.reminderLog"
    private let seenKey = "koc.reminderLog.lastSeen"

    private init() {
        lastSeen = UserDefaults.standard.object(forKey: seenKey) as? Date ?? Date()
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ReminderRecord].self, from: data) {
            items = saved
        }
    }

    var delivered: [ReminderRecord] {
        items.filter { $0.fire <= Date() }.sorted { $0.fire > $1.fire }
    }

    var unreadCount: Int { delivered.filter { $0.fire > lastSeen }.count }

    func replaceUpcoming(with upcoming: [ReminderRecord]) {
        let now = Date()
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        items = items.filter { $0.fire <= now && $0.fire > cutoff } + upcoming
        save()
    }

    func markSeen() {
        lastSeen = Date()
        UserDefaults.standard.set(lastSeen, forKey: seenKey)
        objectWillChange.send()
    }

    func clearDelivered() {
        items = items.filter { $0.fire > Date() }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
