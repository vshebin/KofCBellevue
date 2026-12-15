//
//  EventPermission.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/12/26.
//

import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class EventPermission: ObservableObject {
    @Published var canEdit = false
    @Published var isAdmin = false

    func load() {
        guard let email = Auth.auth().currentUser?.email?.lowercased() else {
            print("EventPermission: no signed-in email")
            return
        }
        Firestore.firestore().collection("members").document(email).getDocument { snapshot, error in
            if let error {
                print("EventPermission error: \(error.localizedDescription)")
                return
            }
            guard let data = snapshot?.data() else {
                print("EventPermission: no members document for \(email)")
                return
            }

            var roles: [String] = []
            if let list = data["roles"] as? [String] { roles = list }
            else if let single = data["roles"] as? String { roles = [single] }
            roles = roles.map { $0.lowercased() }

            let active = (data["active"] as? Bool) ?? false
            let isAdminRole = roles.contains("admin")
            let allowed = active && (isAdminRole || roles.contains("coordinator"))
            print("EventPermission: \(email) roles=\(roles) active=\(active) allowed=\(allowed)")

            Task { @MainActor in
                self.canEdit = allowed
                self.isAdmin = active && isAdminRole
            }
        }
    }
}
