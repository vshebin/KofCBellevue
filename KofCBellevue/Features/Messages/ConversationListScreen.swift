//
//  ConversationListScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import SwiftUI

struct ConversationListScreen: View {

    // MARK: - Text used on this screen (edit here)
    private enum Strings {
        static let screenTitle = "Messages"
        static let emptyState = "No conversations yet. Tap the button below to start one."
        static let newMessageButton = "New Message"
        static let errorTitle = "Error"
        static let okButton = "OK"
    }

    @StateObject private var viewModel = ConversationListViewModel()
    @State private var showNewMessage = false
    @State private var pendingConversation: Conversation?
    @ObservedObject private var tracker = UnreadTracker.shared

    var body: some View {
        List {
            if viewModel.conversations.isEmpty {
                Text(Strings.emptyState)
                    .foregroundStyle(.secondary)
            }

            ForEach(sortedConversations) { conversation in
                let unread = tracker.isUnread(conversation)
                NavigationLink(value: conversation) {
                    HStack(spacing: 12) {
                        Image(systemName: conversation.isGroup ? "person.3.fill" : "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundStyle(unread ? Color.accentColor : .secondary)
                            .frame(width: 36)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(conversation.otherUserName(myUID: viewModel.myUID))
                                .font(.headline)
                                .fontWeight(unread ? .bold : .regular)
                                .foregroundStyle(unread ? Color.accentColor : .primary)
                                .lineLimit(1)
                            if !conversation.lastMessage.isEmpty {
                                Text(conversation.lastMessage)
                                    .font(.subheadline)
                                    .fontWeight(unread ? .semibold : .regular)
                                    .foregroundStyle(unread ? .primary : .secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        if unread {
                            Circle().fill(Color.accentColor).frame(width: 10, height: 10)
                        }
                    }
                }
                .listRowBackground(unread ? Color.accentColor.opacity(0.10)
                                          : Color(.secondarySystemGroupedBackground))
            }

            Color.clear
                .frame(height: 70)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .navigationTitle(Strings.screenTitle)
        .navigationDestination(for: Conversation.self) { conversation in
            ChatScreen(conversation: conversation)
        }
        .navigationDestination(item: $viewModel.openedConversation) { conversation in
            ChatScreen(conversation: conversation)
        }
        .floatingActionButton(Strings.newMessageButton) {
            showNewMessage = true
        }
        .fullScreenCover(isPresented: $showNewMessage, onDismiss: {
            if let conversation = pendingConversation {
                viewModel.openedConversation = conversation
                pendingConversation = nil
            }
        }) {
            NavigationStack {
                NewMessageScreen { pendingConversation = $0 }
            }
        }
        .alert(Strings.errorTitle, isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button(Strings.okButton, role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    private var sortedConversations: [Conversation] {
        viewModel.conversations.sorted { a, b in
            let ua = tracker.isUnread(a), ub = tracker.isUnread(b)
            if ua != ub { return ua }
            return (a.updatedAt ?? .distantPast) > (b.updatedAt ?? .distantPast)
        }
    }

}
