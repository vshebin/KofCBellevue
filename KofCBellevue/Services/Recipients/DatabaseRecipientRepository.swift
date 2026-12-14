//
//  DatabaseRecipientRepository.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

struct DatabaseRecipientRepository: RecipientRepository {
    let fetch: (() async throws -> [KoCRecipient])?

    init(fetch: (() async throws -> [KoCRecipient])? = nil) {
        self.fetch = fetch ?? {
            guard Auth.auth().currentUser != nil else {
                throw DirectoryError.signInRequired
            }

            let snapshot = try await Firestore.firestore()
                .collection("members")
                .getDocuments(source: .server)

            return snapshot.documents.compactMap { document in
                let data = document.data()

                guard data["active"] as? Bool ?? true else { return nil }

                let name = (data["name"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return nil }

                let email = document.documentID.lowercased()
                let phone = (data["phoneE164"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                return KoCRecipient(
                    id: document.documentID,
                    name: name,
                    phoneNumbers: phone.isEmpty ? [] : [phone],
                    emailAddresses: [email]
                )
            }
            .sorted {
                $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
        }
    }

    var isConfigured: Bool { fetch != nil }

    func loadRecipients() async throws -> [KoCRecipient] {
        guard let fetch else { throw DirectoryError.notConfigured }
        return try await fetch()
    }

    private enum DirectoryError: LocalizedError {
        case signInRequired
        case notConfigured

        var errorDescription: String? {
            switch self {
            case .signInRequired: return "Please log in to view the member directory."
            case .notConfigured: return "The member directory is not configured."
            }
        }
    }
}
