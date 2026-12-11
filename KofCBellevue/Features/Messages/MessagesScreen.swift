//
//  MessagesScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI

struct MessagesScreen: View {

    // MARK: - Text used on this screen (edit here)
    private enum Strings {
        static let screenTitle = "Email"
        static let newEmailButton = "New Email"

        static let emptyTitle = "No emails yet"
        static let emptySubtitle = "Your saved outgoing emails will appear here."

        static let alertTitle = "Email history"
        static let okButton = "OK"
    }

    var database = DatabaseRecipientRepository()

    @StateObject private var history = ConversationStore()
    @State private var showNewMessage = false

    var body: some View {
        Group {
            if history.conversations.isEmpty {
                emptyState
            } else {
                conversationList
            }
        }
        .navigationTitle(Strings.screenTitle)
        .contentMargins(.bottom, 80, for: .scrollContent)
        .floatingActionButton(Strings.newEmailButton) {
            showNewMessage = true
        }
        .sheet(isPresented: $showNewMessage) {
            NavigationStack {
                ComposeMessageScreen(database: database)
            }
            .environmentObject(history)
        }
        .alert(
            Strings.alertTitle,
            isPresented: Binding(
                get: { history.errorText != nil },
                set: { presented in
                    if !presented {
                        history.errorText = nil
                    }
                }
            )
        ) {
            Button(Strings.okButton, role: .cancel) {
                history.errorText = nil
            }
        } message: {
            Text(history.errorText ?? "")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "envelope")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)

            Text(Strings.emptyTitle)
                .font(.headline)

            Text(Strings.emptySubtitle)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(
            Color(uiColor: .systemGroupedBackground)
        )
    }

    private var conversationList: some View {
        List(history.sortedConversations) { conversation in
            NavigationLink {
                ConversationDetailScreen(
                    conversationID: conversation.id
                )
                .environmentObject(history)
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(
                        systemName:
                            conversation.id.hasPrefix("group:")
                            ? "person.3.fill"
                            : "person.crop.circle.fill"
                    )
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                    .frame(width: 42)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(conversation.title)
                                .font(.headline)
                                .lineLimit(1)

                            Spacer()

                            if let last = conversation.lastMessage {
                                Text(
                                    last.createdAt,
                                    format: .dateTime
                                        .month(.abbreviated)
                                        .day()
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }

                        Text(
                            conversation.lastMessage?.body ?? ""
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .listStyle(.plain)
    }
}
