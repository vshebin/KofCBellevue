//
//  ChatViewModel.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation
import Combine
import FirebaseFirestore

@MainActor
final class ConversationListViewModel: ObservableObject {
    @Published var conversations: [Conversation] = []
    @Published var errorMessage: String?
    @Published var isWorking = false
    @Published var openedConversation: Conversation?

    private let repository = ChatRepository()
    private var listener: ListenerRegistration?

    var myUID: String { repository.myUID ?? "" }

    func start() {
        Task {
            try? await repository.saveMyProfile()
        }
        guard listener == nil else { return }
        listener = repository.listenConversations(
            onChange: { [weak self] items in
                Task { @MainActor in
                    guard let self else { return }
                    let me = self.myUID
                    self.conversations = items.filter { conversation in
                        if conversation.isGroup { return true }
                        guard let other = conversation.participantIDs.first(where: { $0 != me }) else {
                            return true
                        }
                        return !BlockedUsers.shared.isBlocked(other)
                    }
                }
            },
            onError: { [weak self] error in
                Task { @MainActor in self?.errorMessage = error.localizedDescription }
            }
        )
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    func startChat(withEmail email: String) async {
        isWorking = true
        defer { isWorking = false }
        do {
            guard let profile = try await repository.findProfile(email: email) else {
                errorMessage = ChatError.userNotFound.localizedDescription
                return
            }
            openedConversation = try await repository.startConversation(with: profile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var draft = ""
    @Published var errorMessage: String?

    let conversation: Conversation
    private let repository = ChatRepository()
    private var listener: ListenerRegistration?

    var myUID: String { repository.myUID ?? "" }

    init(conversation: Conversation) {
        self.conversation = conversation
    }

    func start() {
        guard listener == nil else { return }
        listener = repository.listenMessages(
            conversationID: conversation.id,
            onChange: { [weak self] items in
                Task { @MainActor in self?.messages = items }
            },
            onError: { [weak self] error in
                Task { @MainActor in self?.errorMessage = error.localizedDescription }
            }
        )
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    func send() {
        let text = draft
        draft = ""
        Task {
            do {
                try await repository.sendMessage(text: text, conversationID: conversation.id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
