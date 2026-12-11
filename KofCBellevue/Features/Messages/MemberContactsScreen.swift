//
//  MemberContactsScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import SwiftUI

struct MemberContactsScreen: View {
    private let repository: RecipientRepository

    @State private var members: [KoCRecipient] = []
    @State private var searchText = ""
    @State private var isLoading = false
    @State private var contactMessage: String?
    @State private var errorMessage: String?

    init(repository: RecipientRepository = PhoneContactsRepository()) {
        self.repository = repository
    }

    private var filteredMembers: [KoCRecipient] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return members }
        return members.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
            } else if filteredMembers.isEmpty && !isLoading {
                Text("No contacts found.")
                    .foregroundStyle(.secondary)
            }

            ForEach(filteredMembers) { member in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(member.name)
                            .font(.headline)
                        if let phone = member.phoneNumbers.first {
                            Text(phone)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if let email = member.emailAddresses.first {
                            Text(email)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Button {
                        saveToContacts(member)
                    } label: {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Save \(member.name) to Contacts")
                }
            }
        }
        .navigationTitle("Members")
        .searchable(text: $searchText, prompt: "Search")
        .overlay {
            if isLoading { ProgressView() }
        }
        .alert("Contacts", isPresented: Binding(
            get: { contactMessage != nil },
            set: { if !$0 { contactMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(contactMessage ?? "")
        }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            members = try await repository.loadRecipients()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveToContacts(_ member: KoCRecipient) {
        Task {
            do {
                let result = try await ContactSaver().save(
                    name: member.name,
                    phone: member.phoneNumbers.first,
                    email: member.emailAddresses.first
                )
                contactMessage = result == .saved
                    ? "Saved to Contacts."
                    : "Already in your Contacts."
            } catch {
                contactMessage = error.localizedDescription
            }
        }
    }
}
