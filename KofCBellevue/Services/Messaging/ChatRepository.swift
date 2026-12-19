//
//  ChatRepository.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

enum ChatError: LocalizedError {
    case notSignedIn
    case userNotFound
    case cannotChatWithSelf
    case noRecipients
    case tooManyRecipients
    
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "You are not signed in."
        case .userNotFound: return "No member found with that email. They must sign in to the app once first."
        case .cannotChatWithSelf: return "You cannot start a chat with yourself."
        case .noRecipients: return "Select at least one member."
        case .tooManyRecipients: return "A group can have at most 50 people."
        }
    }
}


final class ChatRepository {
    private let db = Firestore.firestore()
    
    var myUID: String? { Auth.auth().currentUser?.uid }
    var myEmail: String? { Auth.auth().currentUser?.email?.lowercased() }
    
    // MARK: Profile
    
    func saveMyProfile() async throws {
        guard let user = Auth.auth().currentUser,
              let rawEmail = user.email else { throw ChatError.notSignedIn }

        let ref = db.collection("members").document(rawEmail.lowercased())
        let snap = try await ref.getDocument()
        guard snap.data()?["active"] as? Bool == true else { return }

        try await ref.updateData([
            "authUID": user.uid,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }
    
    func findProfile(email: String) async throws -> ChatProfile? {
        let cleaned = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let doc = try await db.collection("members").document(cleaned).getDocument()
        guard let data = doc.data() else { return nil }
        return Self.memberProfile(id: doc.documentID, data: data)
    }
    
    func loadMembers() async throws -> [ChatProfile] {
        guard let uid = myUID else { throw ChatError.notSignedIn }
        let snapshot = try await db.collection("members").getDocuments()
        return snapshot.documents
            .compactMap { Self.memberProfile(id: $0.documentID, data: $0.data()) }
            .filter { $0.id != uid }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
    
    func loadGroups() async throws -> [ChatGroup] {
        let snapshot = try await db.collection("chatGroups").getDocuments()
        return snapshot.documents.compactMap { doc in
            let data = doc.data()
            guard let name = data["name"] as? String else { return nil }
            let emails = (data["memberEmails"] as? [String] ?? []).map { $0.lowercased() }
            return ChatGroup(id: doc.documentID, name: name, memberEmails: emails)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    
    // MARK: Conversations
    
    func startConversation(with others: [ChatProfile], title: String?) async throws -> Conversation {
        guard let user = Auth.auth().currentUser else { throw ChatError.notSignedIn }
        
        var seen = Set<String>()
        let unique = others.filter { $0.id != user.uid && seen.insert($0.id).inserted }
        guard !unique.isEmpty else { throw ChatError.noRecipients }
        
        if unique.count == 1 {
            return try await startConversation(with: unique[0])
        }
        guard unique.count + 1 <= 50 else { throw ChatError.tooManyRecipients }
        
        var names: [String: String] = [user.uid: Self.myName(user)]
        for member in unique { names[member.id] = member.displayName }
        
        let ids = ([user.uid] + unique.map { $0.id }).sorted()
        let cleanTitle = String((title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
        let ref = db.collection("conversations").document()
        
        try await ref.setData([
            "participantIDs": ids,
            "participantNames": names,
            "lastMessage": "",
            "updatedAt": FieldValue.serverTimestamp(),
            "isGroup": true,
            "title": cleanTitle,
            "createdBy": user.uid
        ])
        
        return Conversation(
            id: ref.documentID,
            participantIDs: ids,
            participantNames: names,
            lastMessage: "",
            updatedAt: Date(),
            isGroup: true,
            title: cleanTitle.isEmpty ? nil : cleanTitle
        )
    }
    
    func startConversation(with other: ChatProfile) async throws -> Conversation {
        guard let user = Auth.auth().currentUser else { throw ChatError.notSignedIn }
        guard other.id != user.uid else { throw ChatError.cannotChatWithSelf }
        
        let ids = [user.uid, other.id].sorted()
        let conversationID = ids[0] + "_" + ids[1]
        let ref = db.collection("conversations").document(conversationID)
        
        let existing = try await ref.getDocument()
        if existing.exists, let conversation = Self.makeConversation(existing) {
            return conversation
        }
        
        let names: [String: String] = [
            user.uid: Self.myName(user),
            other.id: other.displayName
        ]
        
        try await ref.setData([
            "participantIDs": ids,
            "participantNames": names,
            "lastMessage": "",
            "updatedAt": FieldValue.serverTimestamp()
        ])
        
        return Conversation(
            id: conversationID,
            participantIDs: ids,
            participantNames: names,
            lastMessage: "",
            updatedAt: Date()
        )
    }
    
    func listenConversations(
        onChange: @escaping ([Conversation]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration? {
        guard let uid = myUID else { return nil }
        
        return db.collection("conversations")
            .whereField("participantIDs", arrayContains: uid)
            .addSnapshotListener { snapshot, error in
                if let error = error {
                    onError(error)
                    return
                }
                let items = (snapshot?.documents ?? [])
                    .compactMap { Self.makeConversation($0) }
                    .sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
                onChange(items)
            }
    }
    
    // MARK: Messages
    
    func listenMessages(
        conversationID: String,
        onChange: @escaping ([ChatMessage]) -> Void,
        onError: @escaping (Error) -> Void
    ) -> ListenerRegistration {
        db.collection("conversations").document(conversationID)
            .collection("messages")
            .order(by: "sentAt")
            .addSnapshotListener { snapshot, error in
                if let error = error {
                    onError(error)
                    return
                }
                let items: [ChatMessage] = (snapshot?.documents ?? []).compactMap { doc in
                    let data = doc.data(with: .estimate)
                    guard let senderID = data["senderID"] as? String,
                          let text = data["text"] as? String else { return nil }
                    let date = (data["sentAt"] as? Timestamp)?.dateValue() ?? Date()
                    return ChatMessage(id: doc.documentID, senderID: senderID, text: text, sentAt: date)
                }
                onChange(items)
            }
    }
    
    func sendMessage(text: String, conversationID: String) async throws {
        guard let uid = myUID else { throw ChatError.notSignedIn }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        let conversationRef = db.collection("conversations").document(conversationID)
        let messageRef = conversationRef.collection("messages").document()
        
        let batch = db.batch()
        batch.setData([
            "senderID": uid,
            "text": trimmed,
            "sentAt": FieldValue.serverTimestamp()
        ], forDocument: messageRef)
        
        batch.updateData([
            "lastMessage": String(trimmed.prefix(200)),
            "updatedAt": FieldValue.serverTimestamp()
        ], forDocument: conversationRef)
        
        try await batch.commit()
    }
    
    // MARK: Helpers
    
    private static func myName(_ user: User) -> String {
        if let displayName = user.displayName, !displayName.isEmpty {
            return displayName
        }
        return (user.email ?? "Member").lowercased()
    }
    
    private static func makeProfile(_ doc: QueryDocumentSnapshot) -> ChatProfile {
        let data = doc.data()
        let email = data["email"] as? String ?? ""
        return ChatProfile(
            id: doc.documentID,
            email: email,
            displayName: data["displayName"] as? String ?? email
        )
    }
    
    private static func memberProfile(id: String, data: [String: Any]) -> ChatProfile? {
        guard data["active"] as? Bool ?? true,
              let uid = data["authUID"] as? String, !uid.isEmpty else { return nil }
        let email = id.lowercased()
        let name = data["name"] as? String ?? email
        return ChatProfile(id: uid, email: email, displayName: name)
    }
    
    
    private static func makeConversation(_ doc: DocumentSnapshot) -> Conversation? {
        let data = doc.data(with: .estimate) ?? [:]
        guard let ids = data["participantIDs"] as? [String] else { return nil }
        let title = data["title"] as? String
        return Conversation(
            id: doc.documentID,
            participantIDs: ids,
            participantNames: data["participantNames"] as? [String: String] ?? [:],
            lastMessage: data["lastMessage"] as? String ?? "",
            updatedAt: (data["updatedAt"] as? Timestamp)?.dateValue(),
            isGroup: data["isGroup"] as? Bool ?? false,
            title: (title?.isEmpty == false) ? title : nil
        )
    }
}
