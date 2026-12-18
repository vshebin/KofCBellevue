//
//  HomeScreen.swift
//  KofCBellevue
//
//  Created by Shebin on 11/6/26.
//

import SwiftUI

struct HomeMessagePreview: Identifiable, Equatable {
    let id: String
    let title: String
    let lastMessage: String
    let isGroup: Bool
    let isUnread: Bool
}

struct HomeScreen: View {
    @EnvironmentObject private var bannerModel: BannerManagementViewModel
    @EnvironmentObject private var seriesStore: SeriesStore
    @ObservedObject var chatModel: ConversationListViewModel
    @ObservedObject private var tracker = UnreadTracker.shared
    @State private var selectedConversation: Conversation?
    @StateObject private var permission = EventPermission()
    @StateObject private var minutesModel = MinutesViewModel()
    
    var openMessages: () -> Void
    
    private var previews: [HomeMessagePreview] {
        chatModel.conversations.prefix(1).map { conversation in
            HomeMessagePreview(
                id: conversation.id,
                title: conversation.otherUserName(myUID: chatModel.myUID),
                lastMessage: conversation.lastMessage,
                isGroup: conversation.isGroup,
                isUnread: false
            )
        }
    }
    
    private var unreadCount: Int {
        chatModel.conversations.filter { tracker.isUnread($0) }.count
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Your council, connected.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                
                HomeBannerCarousel(
                    banners: bannerModel.visibleBanners,
                    interval: 5
                )
                
                messagesSection
                
                CalendarSection(canEdit: permission.canEdit)
                
                NavigationLink {
                    SeriesListScreen()
                } label: {
                    Label("Recurring Events", systemImage: "repeat")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        )
                }
                
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .onAppear {
            permission.load()
            bannerModel.start()
            seriesStore.start()
            minutesModel.start()
        }
        .onChange(of: minutesModel.latest, initial: true) { _, latest in
            guard let latest else {
                bannerModel.setLatestMinutesBanner(nil)
                return
            }
            bannerModel.setLatestMinutesBanner(
                BannerContent(
                    slot: .minutes,
                    title: latest.title,
                    subtitle: "Published \(latest.publishedAt.formatted(date: .abbreviated, time: .omitted))",
                    imageDescription: "Published meeting minutes",
                    isPublished: true,
                    isEnabled: true
                )
            )
        }

        .navigationDestination(item: $selectedConversation) { conversation in
            ChatScreen(conversation: conversation)
        }
        .onAppear { seriesStore.start() }
    }
    
    // MARK: - Messages
    
    private var messagesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Messages")
                    .font(.title2.bold())
                
                if unreadCount > 0 {
                    Text("\(unreadCount)")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.red))
                }
                
                Spacer()
                Button("View all", action: openMessages)
            }
            
            if previews.isEmpty {
                EmptyPanel(
                    symbol: "bubble.left.and.bubble.right",
                    title: "No new messages",
                    subtitle: "Updates from your council will appear here."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(previews.enumerated()), id: \.element.id) { index, item in
                        Button {
                            selectedConversation = chatModel.conversations.first {
                                $0.id == item.id
                            }
                        } label: {
                            row(item)
                        }
                        .buttonStyle(.plain)
                        
                        if index < previews.count - 1 {
                            Divider().padding(.leading, 60)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
            }
        }
    }
    
    private func row(_ item: HomeMessagePreview) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.isGroup ? "person.3.fill" : "person.crop.circle.fill")
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 36)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.headline)
                    .lineLimit(1)
                if !item.lastMessage.isEmpty {
                    Text(item.lastMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            if item.isUnread {
                Circle().fill(Color.accentColor).frame(width: 10, height: 10)
            }
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}
