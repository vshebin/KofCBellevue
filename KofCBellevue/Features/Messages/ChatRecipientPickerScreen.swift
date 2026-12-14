//
//  ChatRecipientPickerScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI

struct ChatRecipientPickerScreen: View {
    
    private enum Strings {
        static let screenTitle = "Select Recipients"
        static let searchPrompt = "Search names, phones or emails"
        static let directorySection = "KofC Directory"
        static let contactsSection = "Contacts"
        static let loadingDirectory = "Loading directory…"
        static let loadingContacts = "Loading contacts…"
        static let noDirectory = "No directory members available."
        static let noContacts = "No contacts found."
        static let noMatches = "No matches."
        static let notOnAppLabel = "Member, not on the app yet"
        static let notMemberLabel = "Not in the KofC Bellevue directory"
        static let doneButton = "Done"
        static let blockedTitle = "Can't message yet"
        static let okButton = "OK"
    }
    
    private enum Status {
        case onApp(ChatProfile)
        case notOnApp
        case notMember
    }
    
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var viewModel: NewMessageViewModel
    @StateObject private var directoryModel: RecipientPickerViewModel
    
    private let database: DatabaseRecipientRepository
    private let phoneRepository = PhoneContactsRepository()
    private let myEmail = ChatRepository().myEmail
    
    @State private var phoneContacts: [KoCRecipient] = []
    @State private var isLoadingPhone = false
    @State private var phoneError: String?
    @State private var search = ""
    @State private var blockedMessage: String?
    
    init(viewModel: NewMessageViewModel, database: DatabaseRecipientRepository) {
        _viewModel = ObservedObject(wrappedValue: viewModel)
        self.database = database
        _directoryModel = StateObject(
            wrappedValue: RecipientPickerViewModel(database: database)
        )
    }
    
    var body: some View {
        VStack(spacing: 12) {
            ContactSearchField(text: $search, prompt: Strings.searchPrompt)
            
            directoryPanel
            phonePanel
        }
        .padding(.vertical, 8)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Strings.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("\(Strings.doneButton) (\(viewModel.selectedIDs.count))") {
                    dismiss()
                }
            }
        }
        .alert(Strings.blockedTitle, isPresented: Binding(
            get: { blockedMessage != nil },
            set: { if !$0 { blockedMessage = nil } }
        )) {
            Button(Strings.okButton, role: .cancel) {}
        } message: {
            Text(blockedMessage ?? "")
        }
        .task { await loadAll() }
    }
    
    // MARK: - Panels
    
    private var directoryPanel: some View {
        ContactPanel(title: Strings.directorySection) {
            if directoryModel.isLoading {
                ProgressView(Strings.loadingDirectory).padding()
            } else if let error = directoryModel.errorText {
                Text(error).font(.footnote).foregroundStyle(Color.red).padding()
            } else if directoryList.isEmpty {
                Text(searchQuery.isEmpty ? Strings.noDirectory : Strings.noMatches)
                    .foregroundStyle(Color.secondary).padding()
            } else {
                ForEach(directoryList) { recipient in
                    recipientRow(recipient, status: directoryStatus(for: recipient))
                }
            }
        }
    }
    
    private var phonePanel: some View {
        ContactPanel(title: Strings.contactsSection) {
            if isLoadingPhone {
                ProgressView(Strings.loadingContacts).padding()
            } else if let phoneError {
                Text(phoneError).font(.footnote).foregroundStyle(Color.secondary).padding()
            } else if phoneList.isEmpty {
                Text(searchQuery.isEmpty ? Strings.noContacts : Strings.noMatches)
                    .foregroundStyle(Color.secondary).padding()
            } else {
                ForEach(phoneList) { recipient in
                    recipientRow(recipient, status: phoneStatus(for: recipient))
                }
            }
        }
    }
    
    // MARK: - Rows
    
    private func recipientRow(_ recipient: KoCRecipient, status: Status) -> some View {
        let address = recipient.emailAddresses.first ?? recipient.phoneNumbers.first ?? ""
        
        switch status {
        case .onApp(let profile):
            return row(
                title: recipient.name,
                subtitle: address,
                warning: false,
                selected: viewModel.selectedIDs.contains(profile.id),
                blocked: false
            ) {
                viewModel.toggle(profile)
            }
        case .notOnApp:
            return row(
                title: recipient.name,
                subtitle: Strings.notOnAppLabel,
                warning: true,
                selected: false,
                blocked: true
            ) {
                blockedMessage = "\(recipient.name) is in the KofC Bellevue directory but hasn't signed in to the app yet. Ask them to install the app and sign in once."
            }
        case .notMember:
            return row(
                title: recipient.name,
                subtitle: Strings.notMemberLabel,
                warning: true,
                selected: false,
                blocked: true
            ) {
                blockedMessage = "\(recipient.name) isn't in the KofC Bellevue directory, so you can't message them here. Ask an officer to add them."
            }
        }
    }
    
    private func row(
        title: String,
        subtitle: String,
        warning: Bool,
        selected: Bool,
        blocked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ContactRow(
                title: title,
                subtitle: subtitle,
                warning: warning,
                dimmed: blocked
            ) {
                Image(systemName: blocked
                      ? "exclamationmark.circle"
                      : (selected ? "checkmark.circle.fill" : "circle"))
                .font(.title3)
                .foregroundStyle(
                    blocked ? Color.orange
                    : (selected ? Color.accentColor : Color.secondary)
                )
            }
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - Membership logic
    
    private func profile(forEmail email: String?) -> ChatProfile? {
        guard let email = email?.lowercased(), !email.isEmpty else { return nil }
        return viewModel.members.first { $0.email.lowercased() == email }
    }
    
    private func directoryStatus(for recipient: KoCRecipient) -> Status {
        if let profile = profile(forEmail: recipient.emailAddresses.first) {
            return .onApp(profile)
        }
        return .notOnApp
    }
    
    private func phoneStatus(for recipient: KoCRecipient) -> Status {
        let wanted = keys(for: recipient)
        guard let member = directoryModel.members.first(where: {
            !keys(for: $0).isDisjoint(with: wanted)
        }) else { return .notMember }
        
        if let profile = profile(forEmail: member.emailAddresses.first) {
            return .onApp(profile)
        }
        return .notOnApp
    }
    
    private func keys(for recipient: KoCRecipient) -> Set<String> {
        var result = Set(recipient.emailAddresses.map { "e:" + $0.lowercased() })
        for phone in recipient.phoneNumbers {
            let digits = phone.filter { $0.isNumber }
            let key = digits.count >= 10 ? String(digits.suffix(10)) : digits
            if !key.isEmpty { result.insert("p:" + key) }
        }
        return result
    }
    
    // MARK: - Lists
    
    private var searchQuery: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private var directoryList: [KoCRecipient] {
        filtered(directoryModel.members.filter {
            $0.emailAddresses.first?.lowercased() != myEmail
        })
    }
    
    private var phoneList: [KoCRecipient] {
        filtered(phoneContacts.filter { recipient in
            !recipient.emailAddresses.contains { $0.lowercased() == myEmail }
        })
    }
    
    private func filtered(_ recipients: [KoCRecipient]) -> [KoCRecipient] {
        let query = searchQuery
        guard !query.isEmpty else { return recipients }
        return recipients.filter { recipient in
            recipient.name.localizedCaseInsensitiveContains(query)
            || recipient.phoneNumbers.contains { $0.localizedCaseInsensitiveContains(query) }
            || recipient.emailAddresses.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    
    // MARK: - Loading
    
    private func loadAll() async {
        if viewModel.members.isEmpty { await viewModel.load() }
        
        if database.isConfigured {
            await directoryModel.loadDatabase()
        } else {
            directoryModel.errorText = "The member directory is not configured."
        }
        
        isLoadingPhone = true
        defer { isLoadingPhone = false }
        do {
            phoneContacts = try await phoneRepository.loadRecipients()
            phoneError = nil
        } catch {
            phoneError = error.localizedDescription
        }
    }
}
