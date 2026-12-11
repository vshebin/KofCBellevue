//
//  NewMessageScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI
import Combine

@MainActor
final class NewMessageViewModel: ObservableObject {
    @Published var members: [ChatProfile] = []
    @Published var selectedIDs: Set<String> = []
    @Published var groupName = ""
    @Published var messageText = ""
    @Published var isLoading = false
    @Published var isSending = false
    @Published var errorMessage: String?

    private let repository = ChatRepository()

    var allMemberIDs: Set<String> { Set(members.map { $0.id }) }

    var allSelected: Bool {
        !members.isEmpty && allMemberIDs.isSubset(of: selectedIDs)
    }

    var selectedMembers: [ChatProfile] {
        members.filter { selectedIDs.contains($0.id) }
    }

    var canSend: Bool {
        !selectedIDs.isEmpty
        && !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !isSending
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            members = try await repository.loadMembers()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggle(_ member: ChatProfile) {
        if selectedIDs.contains(member.id) {
            selectedIDs.remove(member.id)
        } else {
            selectedIDs.insert(member.id)
        }
    }

    func setAll(_ on: Bool) {
        if on {
            selectedIDs.formUnion(allMemberIDs)
        } else {
            selectedIDs.subtract(allMemberIDs)
        }
    }

    func createAndSend() async -> Conversation? {
        isSending = true
        defer { isSending = false }
        do {
            let conversation = try await repository.startConversation(
                with: selectedMembers,
                title: groupName
            )
            try await repository.sendMessage(
                text: messageText,
                conversationID: conversation.id
            )
            return conversation
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}

struct NewMessageScreen: View {

    // MARK: - Text used on this screen (edit here)
    private enum Strings {
        static let screenTitle = "New Message"
        static let cancelButton = "Cancel"
        static let sendButton = "Send"
        static let toLabel = "To"
        static let selectRecipients = "Select recipients"
        static let sendToAll = "Send to all members"
        static let sendToAllHelp = "All members selects everyone who has signed in to the app. Nothing is sent until you tap Send."
        static let groupNameSection = "Group name (optional)"
        static let groupNamePlaceholder = "e.g. Fish Fry Committee"
        static let messageSection = "Message"
        static let messagePlaceholder = "Write your message..."
        static let errorTitle = "Error"
        static let okButton = "OK"
    }

    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = NewMessageViewModel()

    var database = DatabaseRecipientRepository()
    let onCreated: (Conversation) -> Void

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    ChatRecipientPickerScreen(
                        viewModel: viewModel,
                        database: database
                    )
                } label: {
                    HStack {
                        Text(Strings.toLabel)
                        Spacer()
                        Text(recipientSummary)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Toggle(Strings.sendToAll, isOn: Binding(
                    get: { viewModel.allSelected },
                    set: { viewModel.setAll($0) }
                ))
                .disabled(viewModel.members.isEmpty)
            } footer: {
                Text(Strings.sendToAllHelp)
            }

            if viewModel.selectedIDs.count >= 2 {
                Section(Strings.groupNameSection) {
                    TextField(Strings.groupNamePlaceholder, text: $viewModel.groupName)
                }
            }

            Section(Strings.messageSection) {
                ZStack(alignment: .topLeading) {
                    if viewModel.messageText.isEmpty {
                        Text(Strings.messagePlaceholder)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                    }
                    TextEditor(text: $viewModel.messageText)
                        .frame(minHeight: 220)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Strings.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(Strings.cancelButton) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(Strings.sendButton) {
                    Task {
                        if let conversation = await viewModel.createAndSend() {
                            onCreated(conversation)
                            dismiss()
                        }
                    }
                }
                .disabled(!viewModel.canSend)
            }
        }
        .overlay {
            if viewModel.isSending { ProgressView() }
        }
        .alert(Strings.errorTitle, isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button(Strings.okButton, role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .task { await viewModel.load() }
    }

    private var recipientSummary: String {
        let chosen = viewModel.selectedMembers
        switch chosen.count {
        case 0: return Strings.selectRecipients
        case 1: return chosen[0].displayName
        case 2: return "\(chosen[0].displayName), \(chosen[1].displayName)"
        default: return "\(chosen.count) recipients"
        }
    }
}
