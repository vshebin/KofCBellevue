//
//  UnreadTracker.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import Combine

@MainActor
final class UnreadTracker: ObservableObject {
    static let shared = UnreadTracker()

    @Published private(set) var seen: [String: String]
    private let key = "seenLastMessages"

    private init() {
        seen = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    func isUnread(_ conversation: Conversation) -> Bool {
        guard !conversation.lastMessage.isEmpty else { return false }
        return seen[conversation.id] != conversation.lastMessage
    }

    func markSeen(_ conversation: Conversation) {
        seen[conversation.id] = conversation.lastMessage
        UserDefaults.standard.set(seen, forKey: key)
    }

    func markSeen(conversationID: String, lastMessage: String) {
        guard !lastMessage.isEmpty else { return }
        seen[conversationID] = lastMessage
        UserDefaults.standard.set(seen, forKey: key)
    }
}
