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

    var body: some View {
        List {
            if viewModel.conversations.isEmpty {
                Text(Strings.emptyState)
                    .foregroundStyle(.secondary)
            }

            ForEach(viewModel.conversations) { conversation in
                NavigationLink(value: conversation) {
                    HStack(spacing: 12) {
                        Image(systemName: conversation.isGroup ? "person.3.fill" : "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 36)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(conversation.otherUserName(myUID: viewModel.myUID))
                                .font(.headline)
                                .lineLimit(1)
                            if !conversation.lastMessage.isEmpty {
                                Text(conversation.lastMessage)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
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
}
