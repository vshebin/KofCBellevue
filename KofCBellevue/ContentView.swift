import SwiftUI

// UI prototype only: no authentication, server, or persistent messages.
struct ContentView: View {
    @AppStorage("appearance") private var appearance = "System"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var bannerModel: BannerManagementViewModel
    @State private var tab = 0
    @State private var showMenu = false
    @State private var showNotifications = false
    @State private var minutesRoute: MinutesRoute?
    @State private var showBanners = false
    @StateObject private var chatModel = ConversationListViewModel()
    @ObservedObject private var tracker = UnreadTracker.shared
    
    private let accent = Color(red: 0.14, green: 0.28, blue: 0.47)
    
    private var unreadConversations: [Conversation] {
        chatModel.conversations.filter { tracker.isUnread($0) }
    }
    
    private var unreadCount: Int {
        unreadConversations.count
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                mainTabs
                    .allowsHitTesting(!showMenu)
                    .accessibilityHidden(showMenu)
                
                if showMenu {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { setMenu(false) }
                        .accessibilityLabel("Close menu")
                        .accessibilityAddTraits(.isButton)
                        .transition(.opacity)
                    
                    drawer
                        .frame(width: min(320, geometry.size.width * 0.86))
                        .frame(maxHeight: .infinity)
                        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
                        .shadow(color: .black.opacity(0.18), radius: 16, x: 5)
                        .transition(.move(edge: .leading))
                        .gesture(
                            DragGesture(minimumDistance: 25)
                                .onEnded { value in
                                    if value.translation.width < -60 &&
                                        abs(value.translation.width) > abs(value.translation.height) {
                                        setMenu(false)
                                    }
                                }
                        )
                        .accessibilityAction(.escape) { setMenu(false) }
                }
            }
        }
        .tint(accent)
        .preferredColorScheme(appearance == "System" ? nil : (appearance == "Dark" ? .dark : .light))
        .sheet(isPresented: $showNotifications) {
            NavigationStack {
                Group {
                    if unreadConversations.isEmpty {
                        EmptyPanel(
                            symbol: "bell",
                            title: "You're all caught up",
                            subtitle: "New church notifications will appear here."
                        )
                        .padding()
                    } else {
                        List(unreadConversations) { conversation in
                            Button {
                                showNotifications = false
                                tab = 1
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(conversation.otherUserName(myUID: chatModel.myUID))
                                        .font(.headline)
                                    if !conversation.lastMessage.isEmpty {
                                        Text(conversation.lastMessage)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .navigationTitle("Notifications")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showNotifications = false }
                    }
                }
            }
        }
        .sheet(item: $minutesRoute) { route in
            NavigationStack {
                MinutesPlaceholderScreen(route: route)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                minutesRoute = nil
                            }
                        }
                    }
            }
        }
        .sheet(isPresented: $showBanners) {
            NavigationStack {
                ManageBannersScreen()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showBanners = false }
                        }
                    }
            }
            .environmentObject(bannerModel)
        }
    }
    
    private var mainTabs: some View {
        TabView(selection: $tab) {
            NavigationStack {
                HomeScreen(chatModel: chatModel, openMessages: { tab = 1 })
                    .navigationTitle("KofC Bellevue")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button { setMenu(true) } label: {
                                Image(systemName: "line.3.horizontal")
                            }
                            .accessibilityLabel("Open menu")
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button { showNotifications = true } label: {
                                Image(systemName: "bell")
                                    .overlay(alignment: .topTrailing) {
                                        if unreadCount > 0 {
                                            Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                                                .font(.caption2.bold())
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .frame(minWidth: 18, minHeight: 18)
                                                .background(Capsule().fill(Color.red))
                                                .offset(x: 12, y: -10)
                                        }
                                    }
                            }
                            .accessibilityLabel("Notifications")
                        }
                    }
            }
            .tabItem { Label("Home", systemImage: "house.fill") }
            .tag(0)
            
            NavigationStack { MessagesHubScreen() }
                .tabItem { Label("Messages", systemImage: "bubble.left.and.bubble.right.fill") }
                .badge(unreadCount)
                .tag(1)
            
            NavigationStack { MemberContactsScreen() }
                .tabItem { Label("Contacts", systemImage: "person.2.fill") }
                .tag(2)
            
            NavigationStack { ProfileScreen() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle.fill") }
                .tag(3)
        }
        .task {
            try? await ChatRepository().saveMyProfile()
        }
        .onAppear { chatModel.start() }
        .onDisappear { chatModel.stop() }
    }
    
    private var selectedMenuDestination: SideMenuDestination {
        tab == 1 ? .messages : .home
    }
    
    private func handleMenuSelection(_ destination: SideMenuDestination) {
        print("Menu selected:", destination)
        setMenu(false)
        
        switch destination {
        case .home:
            tab = 0
        case .messages:
            tab = 1
        case .latestMinutes:
            minutesRoute = .latest
        case .minutesHistory:
            minutesRoute = .history
        case .publishMinutes:
            minutesRoute = .publish
        case .manageBanners:
            showBanners = true
        }
    }
    
    private var drawer: some View {
        SideMenuView(
            selectedDestination: selectedMenuDestination,
            accent: accent,
            onSelect: handleMenuSelection,
            onClose: {
                setMenu(false)
            }
        )
    }
    
    private func setMenu(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            showMenu = visible
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(BannerManagementViewModel(repository: LocalBannerRepository()))
        .environmentObject(AuthSession())
        .environmentObject(SeriesStore())
}
