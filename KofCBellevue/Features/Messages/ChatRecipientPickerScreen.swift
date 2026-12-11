//
//  ChatRecipientPickerScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI

struct ChatRecipientPickerScreen: View {

    // MARK: - Text used on this screen (edit here)
    private enum Strings {
        static let screenTitle = "Select Recipients"
        static let searchPrompt = "Search names, phones or emails"
        static let directorySection = "KofC Directory"
        static let contactsSection = "Contacts"
        static let otherMembersSection = "Other app members"
        static let loadingDirectory = "Loading directory…"
        static let loadingContacts = "Loading contacts…"
        static let noDirectory = "No directory members available."
        static let noContacts = "No saved contacts."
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
    private let firebaseContacts = FirebaseMessageContacts()

    @State private var savedContacts: [KoCRecipient] = []
    @State private var isLoadingSaved = false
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
        List {
            directorySection
            contactsSection
            otherMembersSection
        }
        .navigationTitle(Strings.screenTitle)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: Strings.searchPrompt)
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

    // MARK: - Sections

    private var directorySection: some View {
        Section(Strings.directorySection) {
            if directoryModel.isLoading {
                ProgressView(Strings.loadingDirectory)
            } else if let error = directoryModel.errorText {
                Text(error).font(.footnote).foregroundStyle(Color.red)
            } else if filteredDirectory.isEmpty {
                Text(searchQuery.isEmpty ? Strings.noDirectory : Strings.noMatches)
                    .foregroundStyle(Color.secondary)
            } else {
                ForEach(filteredDirectory) { recipient in
                    recipientRow(recipient, inDirectory: true)
                }
            }
        }
    }

    private var contactsSection: some View {
        Section(Strings.contactsSection) {
            if isLoadingSaved {
                ProgressView(Strings.loadingContacts)
            } else if filteredSaved.isEmpty {
                Text(searchQuery.isEmpty ? Strings.noContacts : Strings.noMatches)
                    .foregroundStyle(Color.secondary)
            } else {
                ForEach(filteredSaved) { recipient in
                    recipientRow(recipient, inDirectory: isInDirectory(recipient))
                }
            }
        }
    }

    @ViewBuilder
    private var otherMembersSection: some View {
        let others = filteredOtherMembers
        if !others.isEmpty {
            Section(Strings.otherMembersSection) {
                ForEach(others) { profile in
                    row(
                        title: profile.displayName,
                        subtitle: profile.email,
                        subtitleIsWarning: false,
                        selected: viewModel.selectedIDs.contains(profile.id),
                        blocked: false
                    ) {
                        viewModel.toggle(profile)
                    }
                }
            }
        }
    }

    // MARK: - Rows

    private func recipientRow(_ recipient: KoCRecipient, inDirectory: Bool) -> some View {
        let state = status(for: recipient, inDirectory: inDirectory)
        let address = recipient.emailAddresses.first ?? recipient.phoneNumbers.first ?? ""

        switch state {
        case .onApp(let profile):
            return row(
                title: recipient.name,
                subtitle: address,
                subtitleIsWarning: false,
                selected: viewModel.selectedIDs.contains(profile.id),
                blocked: false
            ) {
                viewModel.toggle(profile)
            }
        case .notOnApp:
            return row(
                title: recipient.name,
                subtitle: Strings.notOnAppLabel,
                subtitleIsWarning: true,
                selected: false,
                blocked: true
            ) {
                blockedMessage = "\(recipient.name) is in the KofC Bellevue directory but hasn't signed in to the app yet. Ask them to install the app and sign in once."
            }
        case .notMember:
            return row(
                title: recipient.name,
                subtitle: Strings.notMemberLabel,
                subtitleIsWarning: true,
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
        subtitleIsWarning: Bool,
        selected: Bool,
        blocked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .foregroundStyle(blocked ? Color.secondary : Color.primary)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(subtitleIsWarning ? Color.orange : Color.secondary)
                    }
                }
                Spacer()
                Image(systemName: blocked
                      ? "exclamationmark.circle"
                      : (selected ? "checkmark.circle.fill" : "circle"))
                    .foregroundStyle(
                        blocked ? Color.orange
                                : (selected ? Color.accentColor : Color.secondary)
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Membership logic

    private func status(for recipient: KoCRecipient, inDirectory: Bool) -> Status {
        if let profile = profile(for: recipient) { return .onApp(profile) }
        return inDirectory ? .notOnApp : .notMember
    }

    private func profile(for recipient: KoCRecipient) -> ChatProfile? {
        let emails = Set(recipient.emailAddresses.map { $0.lowercased() })
        guard !emails.isEmpty else { return nil }
        return viewModel.members.first { emails.contains($0.email.lowercased()) }
    }

    private func isInDirectory(_ recipient: KoCRecipient) -> Bool {
        let emails = Set(recipient.emailAddresses.map { $0.lowercased() })
        let phones = Set(recipient.phoneNumbers.map { phoneKey($0) }.filter { !$0.isEmpty })

        return directoryModel.members.contains { member in
            let memberEmails = Set(member.emailAddresses.map { $0.lowercased() })
            let memberPhones = Set(member.phoneNumbers.map { phoneKey($0) })
            return !emails.isDisjoint(with: memberEmails)
                || !phones.isDisjoint(with: memberPhones)
        }
    }

    private func phoneKey(_ raw: String) -> String {
        let digits = raw.filter { $0.isNumber }
        return digits.count >= 10 ? String(digits.suffix(10)) : digits
    }

    // MARK: - Filtering

    private var searchQuery: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredDirectory: [KoCRecipient] { filtered(directoryModel.members) }
    private var filteredSaved: [KoCRecipient] { filtered(savedContacts) }

    private func filtered(_ recipients: [KoCRecipient]) -> [KoCRecipient] {
        let query = searchQuery
        guard !query.isEmpty else { return recipients }
        return recipients.filter { recipient in
            recipient.name.localizedCaseInsensitiveContains(query)
            || recipient.phoneNumbers.contains { $0.localizedCaseInsensitiveContains(query) }
            || recipient.emailAddresses.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private var filteredOtherMembers: [ChatProfile] {
        let listed = directoryModel.members + savedContacts
        let matchedIDs = Set(listed.compactMap { profile(for: $0)?.id })
        let others = viewModel.members.filter { !matchedIDs.contains($0.id) }

        let query = searchQuery
        guard !query.isEmpty else { return others }
        return others.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
            || $0.email.localizedCaseInsensitiveContains(query)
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

        isLoadingSaved = true
        savedContacts = (try? await firebaseContacts.loadContacts()) ?? []
        isLoadingSaved = false
    }
}
