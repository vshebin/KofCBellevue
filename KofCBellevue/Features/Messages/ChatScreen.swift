//
//  ChatScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import SwiftUI

struct ChatScreen: View {
    @StateObject private var viewModel: ChatViewModel
    
    init(conversation: Conversation) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(conversation: conversation))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.messages) { message in
                            bubble(for: message)
                                .id(message.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages) { _, newValue in
                    if let last = newValue.last {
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
        .onAppear {
            viewModel.start()
            markSeen()
        }
        .onDisappear {
            markSeen()
            viewModel.stop()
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
            if !isMine { Spacer(minLength: 40) }
        }
    }
}
