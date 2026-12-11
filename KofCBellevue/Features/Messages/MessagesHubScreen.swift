//
//  MessagesHubScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI

struct MessagesHubScreen: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case chat = "Messages"
        case email = "Email"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .chat

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $mode) {
                ForEach(Mode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            switch mode {
            case .chat:
                ConversationListScreen()
            case .email:
                MessagesScreen()
            }
        }
    }
}
