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
        guard let user = Auth.auth().currentUser,
              user.isEmailVerified,
              let email = user.email?.lowercased() else { return }

        let ref = Firestore.firestore().collection("members").document(email)

        do {
            let snapshot = try await ref.getDocument()
            guard !snapshot.exists else { return }

            let name = (user.displayName?.isEmpty == false) ? user.displayName! : email
            try await ref.setData([
                "name": name,
                "roles": ["member"],
                "active": false,
                "authUID": user.uid
            ])
        } catch {
            print("Member record check failed:", error.localizedDescription)
        }
    }
}
