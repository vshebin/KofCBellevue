//
//  ChatScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import SwiftUI

struct ChatScreen: View {
    @StateObject private var viewModel: ChatViewModel
    @ObservedObject private var blocked = BlockedUsers.shared
    @Environment(\.dismiss) private var dismiss

    @State private var reportTarget: ChatMessage?
    @State private var blockTarget: ChatMessage?
    @State private var hiddenMessageIDs = Set<String>()
    @State private var reportNotice: String?

    private static let reportReasons = [
        "Spam",
        "Harassment or bullying",
        "Inappropriate or offensive content",
        "Other"
    ]

    init(conversation: Conversation) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(conversation: conversation))
    }

    private var visibleMessages: [ChatMessage] {
        viewModel.messages.filter {
            !blocked.isBlocked($0.senderID) && !hiddenMessageIDs.contains($0.id)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(visibleMessages) { message in
                            bubble(for: message)
                                .id(message.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages) { _, newValue in
                    if let last = visibleMessages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                    markSeen()
                }
            }

            Divider()

            HStack(spacing: 8) {
                TextField("Message", text: $viewModel.draft, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)

                Button {
                    viewModel.send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                }
                .disabled(viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()
        }
        .navigationTitle(viewModel.conversation.otherUserName(myUID: viewModel.myUID))
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
        .alert("Report sent", isPresented: Binding(
            get: { reportNotice != nil },
            set: { if !$0 { reportNotice = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(reportNotice ?? "")
        }
        .confirmationDialog(
            "Why are you reporting this message?",
            isPresented: Binding(
                get: { reportTarget != nil },
                set: { if !$0 { reportTarget = nil } }
            ),
            titleVisibility: .visible,
            presenting: reportTarget
        ) { message in
            ForEach(Self.reportReasons, id: \.self) { reason in
                Button(reason) { submitReport(message, reason: reason) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Block this user?",
            isPresented: Binding(
                get: { blockTarget != nil },
                set: { if !$0 { blockTarget = nil } }
            ),
            presenting: blockTarget
        ) { message in
            Button("Block", role: .destructive) {
                blocked.block(message.senderID)
                if !viewModel.conversation.isGroup { dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("You will no longer see messages from this member.")
        }
        .onAppear {
            viewModel.start()
            markSeen()
        }
        .onDisappear {
            markSeen()
            viewModel.stop()
        }
    }

    private func submitReport(_ message: ChatMessage, reason: String) {
        hiddenMessageIDs.insert(message.id)
        Task {
            do {
                try await ReportService.submit(
                    conversationID: viewModel.conversation.id,
                    reportedUserID: message.senderID,
                    messageID: message.id,
                    messageText: message.text,
                    reason: reason
                )
                reportNotice = "Thank you. Your report will be reviewed within 24 hours."
            } catch {
                hiddenMessageIDs.remove(message.id)
                viewModel.errorMessage = error.localizedDescription
            }
        }
    }

    private func markSeen() {
        let latest = viewModel.messages.last?.text ?? viewModel.conversation.lastMessage
        UnreadTracker.shared.markSeen(
            conversationID: viewModel.conversation.id,
            lastMessage: latest
        )
    }

    private func bubble(for message: ChatMessage) -> some View {
        let isMine = message.senderID == viewModel.myUID
        return HStack {
            if isMine { Spacer(minLength: 40) }
            Text(message.text)
                .padding(10)
                .background(isMine ? Color.blue : Color(.systemGray5))
                .foregroundStyle(isMine ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .contextMenu {
                    if !isMine {
                        Button(role: .destructive) {
                            reportTarget = message
                        } label: {
                            Label("Report message", systemImage: "exclamationmark.bubble")
                        }
                        Button(role: .destructive) {
                            blockTarget = message
                        } label: {
                            Label("Block user", systemImage: "hand.raised")
                        }
                    }
                }
            if !isMine { Spacer(minLength: 40) }
        }
    }
}
