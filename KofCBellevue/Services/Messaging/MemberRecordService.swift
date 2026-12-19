//
//  MemberRecordService.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/18/26.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

enum MemberRecordService {
    /// Creates an inactive member record for a verified user who has none yet.
    /// Existing records (added by an admin) are left alone.
    static func ensureRecord() async {
        guard let user = Auth.auth().currentUser else { print("EnsureRecord: no user"); return }
        print("EnsureRecord: start", user.email ?? "nil", "verified:", user.isEmailVerified)
        guard user.isEmailVerified, let email = user.email?.lowercased() else { return }

        do {
            let token = try await user.getIDTokenResult(forcingRefresh: true)
            print("EnsureRecord: token email_verified =", token.claims["email_verified"] ?? "nil")

            let ref = Firestore.firestore().collection("members").document(email)
            let snapshot = try await ref.getDocument()
            print("EnsureRecord: exists =", snapshot.exists)
            guard !snapshot.exists else { return }

            let name = (user.displayName?.isEmpty == false) ? user.displayName! : email
            try await ref.setData([
                "name": name,
                "roles": ["member"],
                "active": false,
                "authUID": user.uid
            ])
            print("EnsureRecord: created", email)
        } catch {
            print("EnsureRecord FAILED:", error)
        }
    }
}
