import SwiftUI
import Combine

struct ContentView: View {
    @AppStorage("appearance") private var appearance = "System"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var bannerModel: BannerManagementViewModel
    @EnvironmentObject private var session: AuthSession
    @State private var tab = 0
    @State private var showMenu = false
    @State private var showNotifications = false
    @State private var minutesRoute: MinutesRoute?
    @State private var showBanners = false
    @State private var showRoles = false
    @StateObject private var chatModel = ConversationListViewModel()
    @StateObject private var permission = EventPermission()
    @ObservedObject private var tracker = UnreadTracker.shared
    @ObservedObject private var reminderLog = ReminderLog.shared
    
    private let accent = Color(red: 0.14, green: 0.28, blue: 0.47)
    
    private var unreadConversations: [Conversation] {
        chatModel.conversations.filter { tracker.isUnread($0) }
    }
    
    private var unreadCount: Int {
        unreadConversations.count
    }
    
    private var bellCount: Int { unreadCount + reminderLog.unreadCount }
    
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
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in
            reminderLog.objectWillChange.send()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reminderLog.objectWillChange.send() }
        }
        .preferredColorScheme(appearance == "System" ? nil : (appearance == "Dark" ? .dark : .light))
        .sheet(isPresented: $showNotifications) {
            NavigationStack {
                Group {
                    if unreadConversations.isEmpty && reminderLog.delivered.isEmpty {
                        EmptyPanel(symbol: "bell", title: "You're all caught up",
                                   subtitle: "New church notifications will appear here.")
                        .padding()
                    } else {
                        List {
                            if !reminderLog.delivered.isEmpty {
                                Section("Reminders") {
                                    ForEach(reminderLog.delivered) { r in
                                        VStack(alignment: .leading, spacing: 4) {
                                            Label(r.title, systemImage: "calendar.badge.clock").font(.headline)
                                            Text(r.body).font(.subheadline).foregroundStyle(.secondary)
                                            Text(r.fire.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption).foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                            }
                            if !unreadConversations.isEmpty {
                                Section("Messages") {
                                    ForEach(unreadConversations) { conversation in
                                        Button {
                                            tracker.markSeen(conversation)
                                            showNotifications = false
                                            tab = 1
                                        } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(conversation.otherUserName(myUID: chatModel.myUID)).font(.headline)
                                                if !conversation.lastMessage.isEmpty {
                                                    Text(conversation.lastMessage).font(.subheadline)
                                                        .foregroundStyle(.secondary).lineLimit(2)
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Notifications")
                .onAppear { reminderLog.markSeen() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if !reminderLog.delivered.isEmpty {
                            Button("Clear reminders") { reminderLog.clearDelivered() }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showNotifications = false }
                    }
                }
            }
        }
        .sheet(item: $minutesRoute) { route in
            NavigationStack {
                switch route {
                case .latest:
                    PublishedMinutesScreen()
                case .history:
                    MinutesHistoryScreen()
                case .publish:
                    PublishMinutesScreen()
                }
            }
            .environmentObject(bannerModel)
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
        .sheet(isPresented: $showRoles) {
            NavigationStack {
                RoleManagementScreen()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showRoles = false }
                        }
                    }
            }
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
                                        if bellCount > 0 {
                                            Text(bellCount > 99 ? "99+" : "\(bellCount)")
                                                .font(.caption2.bold())
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .frame(minWidth: 18, minHeight: 18)
                                                .background(Capsule().fill(Color.red))
                                                .offset(x: 12, y: -10)
                                        }
                                    }
                            }
                            .accessibilityLabel(bellCount > 0 ? "Notifications, \(bellCount) new" : "Notifications")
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
                .tabItem {
                    if let image = session.profileTabImage {
                        Label { Text("Profile") } icon: { Image(uiImage: image) }
                    } else {
                        Label("Profile", systemImage: "person.crop.circle.fill")
                    }
                }
                .tag(3)
        }
        .task {
            try? await ChatRepository().saveMyProfile()
        }
        .onAppear { chatModel.start(); permission.load() }
        .onDisappear { chatModel.stop() }
    }
    
    private var selectedMenuDestination: SideMenuDestination {
        tab == 1 ? .messages : .home
    }
    
    private func handleMenuSelection(_ destination: SideMenuDestination) {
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
        case .manageRoles:
            showRoles = true
        }
    }
    
    private var drawer: some View {
        SideMenuView(
            selectedDestination: selectedMenuDestination,
            accent: accent,
            showAdmin: permission.isAdmin,
            onSelect: handleMenuSelection,
            onClose: { setMenu(false) }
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
