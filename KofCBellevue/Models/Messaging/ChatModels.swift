//
//  ChatModels.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation

struct ChatProfile: Identifiable, Hashable {
    let id: String
    let email: String
    let displayName: String
}

struct ChatGroup: Identifiable, Hashable {
    let id: String
    let name: String
    let memberEmails: [String]
}

struct Conversation: Identifiable, Hashable {
    let id: String
    let participantIDs: [String]
    let participantNames: [String: String]
    let lastMessage: String
    let updatedAt: Date?
    var isGroup: Bool = false
    var title: String? = nil

    func otherUserName(myUID: String) -> String {
        if isGroup {
            if let title, !title.isEmpty { return title }
            let others = participantIDs
                .filter { $0 != myUID }
                .compactMap { participantNames[$0] }
                .sorted()
            return others.joined(separator: ", ")
        }
        let otherID = participantIDs.first { $0 != myUID } ?? ""
        return participantNames[otherID] ?? "Member"
    }
}

struct ChatMessage: Identifiable, Hashable {
    let id: String
    let senderID: String
    let text: String
    let sentAt: Date
}
