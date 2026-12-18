//
//  BlockedUsers.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import Combine

@MainActor
final class BlockedUsers: ObservableObject {
    static let shared = BlockedUsers()

    @Published private(set) var ids: Set<String>
    private let key = "blockedUserIDs"

    private init() {
        ids = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    func isBlocked(_ uid: String) -> Bool {
        ids.contains(uid)
    }

    func block(_ uid: String) {
        ids.insert(uid)
        save()
    }

    func unblockAll() {
        ids.removeAll()
        save()
    }

    private func save() {
        UserDefaults.standard.set(Array(ids), forKey: key)
    }
}
