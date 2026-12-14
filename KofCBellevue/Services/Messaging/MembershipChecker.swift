//
//  MembershipChecker.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import FirebaseFirestore

enum MembershipStatus {
    case memberOnApp(ChatProfile)
    case memberNotOnApp(name: String)
    case notMember
}

final class MembershipChecker {
    private let db = Firestore.firestore()
    
    func check(email: String?, phone: String?) async -> MembershipStatus {
        guard let doc = await findMember(email: email, phone: phone),
              let data = doc.data(),
              data["active"] as? Bool ?? true else { return .notMember }
        
        let name = data["name"] as? String ?? "This person"
        let memberEmail = doc.documentID.lowercased()
        
        if let uid = data["authUID"] as? String, !uid.isEmpty {
            return .memberOnApp(ChatProfile(id: uid, email: memberEmail, displayName: name))
        }
        return .memberNotOnApp(name: name)
    }
    
    private func findMember(email: String?, phone: String?) async -> DocumentSnapshot? {
        let members = db.collection("members")
        
        if let email, !email.isEmpty,
           let doc = try? await members.document(email.lowercased()).getDocument(),
           doc.exists {
            return doc
        }
        if let phone, let e164 = Self.normalizePhone(phone) {
            let snap = try? await members
                .whereField("phoneE164", isEqualTo: e164)
                .limit(to: 1)
                .getDocuments()
            if let doc = snap?.documents.first { return doc }
        }
        return nil
    }
    
    static func normalizePhone(_ raw: String) -> String? {
        let digits = raw.filter { $0.isNumber }
        if digits.count == 10 { return "+1" + digits }
        if digits.count == 11, digits.hasPrefix("1") { return "+" + digits }
        return nil
    }
}
