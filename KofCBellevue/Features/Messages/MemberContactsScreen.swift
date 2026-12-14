//
//  MemberContactsScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import SwiftUI

struct MemberContactsScreen: View {
    private let phoneRepository: RecipientRepository
    private let directoryRepository: RecipientRepository

    @State private var directory: [KoCRecipient] = []
    @State private var phoneContacts: [KoCRecipient] = []
    @State private var searchText = ""
    @State private var isLoadingDirectory = false
    @State private var isLoadingPhone = false
    @State private var directoryError: String?
    @State private var phoneError: String?
    @State private var contactMessage: String?
    @State private var savingIDs: Set<String> = []

    init(
        repository: RecipientRepository = PhoneContactsRepository(),
        database: RecipientRepository = DatabaseRecipientRepository()
    ) {
        self.phoneRepository = repository
        self.directoryRepository = database
    }

    // MARK: - Lists

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var directoryList: [KoCRecipient] { filtered(directory) }
    private var phoneList: [KoCRecipient] { filtered(phoneContacts) }

    private func filtered(_ list: [KoCRecipient]) -> [KoCRecipient] {
        guard !query.isEmpty else { return list }
        return list.filter {
            $0.name.localizedCaseInsensitiveContains(query)
            || $0.phoneNumbers.contains { $0.localizedCaseInsensitiveContains(query) }
            || $0.emailAddresses.contains { $0.localizedCaseInsensitiveContains(query) }
        }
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

    private func isSaved(_ member: KoCRecipient) -> Bool {
        let wanted = keys(for: member)
        return phoneContacts.contains { !keys(for: $0).isDisjoint(with: wanted) }
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 12) {
            ContactSearchField(text: $searchText, prompt: "Search names, phones or emails")

            directoryPanel
            phonePanel
        }
        .padding(.vertical, 8)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Members")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Contacts", isPresented: Binding(
            get: { contactMessage != nil },
            set: { if !$0 { contactMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(contactMessage ?? "")
        }
        .task {
            await loadDirectory()
            await loadPhone()
        }
    }

    private var directoryPanel: some View {
        ContactPanel(title: "KofC Directory") {
            if isLoadingDirectory {
                ProgressView().padding()
            } else if let directoryError {
                Text(directoryError)
                    .foregroundStyle(Color.secondary)
                    .padding()
            } else if directoryList.isEmpty {
                Text(query.isEmpty ? "No directory members available." : "No matches.")
                    .foregroundStyle(Color.secondary)
                    .padding()
            } else {
                ForEach(directoryList) { member in
                    ContactRow(
                        title: member.name,
                        subtitle: member.phoneNumbers.first ?? "",
                        detail: member.emailAddresses.first ?? ""
                    ) {
                        saveControl(for: member)
                    }
                }
            }
        }
    }

    private var phonePanel: some View {
        ContactPanel(title: "Contacts") {
            if isLoadingPhone {
                ProgressView().padding()
            } else if let phoneError {
                Text(phoneError)
                    .foregroundStyle(Color.secondary)
                    .padding()
            } else if phoneList.isEmpty {
                Text(query.isEmpty ? "No contacts found." : "No matches.")
                    .foregroundStyle(Color.secondary)
                    .padding()
            } else {
                ForEach(phoneList) { member in
                    ContactRow(
                        title: member.name,
                        subtitle: member.phoneNumbers.first ?? "",
                        detail: member.emailAddresses.first ?? ""
                    ) {
                        EmptyView()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func saveControl(for member: KoCRecipient) -> some View {
        if isSaved(member) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(Color.green)
                .accessibilityLabel("Saved to Contacts")
        } else {
            Button {
                saveToContacts(member)
            } label: {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.title3)
            }
            .buttonStyle(.borderless)
            .disabled(savingIDs.contains(member.id))
            .accessibilityLabel("Save \(member.name) to Contacts")
        }
    }

    // MARK: - Loading and saving

    private func loadDirectory() async {
        isLoadingDirectory = true
        defer { isLoadingDirectory = false }
        do {
            directory = try await directoryRepository.loadRecipients()
            directoryError = nil
        } catch {
            directoryError = error.localizedDescription
        }
    }

    private func loadPhone() async {
        isLoadingPhone = true
        defer { isLoadingPhone = false }
        do {
            phoneContacts = try await phoneRepository.loadRecipients()
            phoneError = nil
        } catch {
            phoneError = error.localizedDescription
        }
    }

    private func saveToContacts(_ member: KoCRecipient) {
        guard !savingIDs.contains(member.id) else { return }
        savingIDs.insert(member.id)

        Task {
            defer { savingIDs.remove(member.id) }
            do {
                let result = try await ContactSaver().save(
                    name: member.name,
                    phone: member.phoneNumbers.first,
                    email: member.emailAddresses.first
                )
                contactMessage = result == .saved
                    ? "Saved to Contacts."
                    : "Already in your Contacts."
                await loadPhone()
            } catch {
                contactMessage = error.localizedDescription
            }
        }
    }
}
