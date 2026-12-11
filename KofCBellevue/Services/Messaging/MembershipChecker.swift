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
    private let repository = ChatRepository()

    func check(email: String?, phone: String?) async -> MembershipStatus {
        let rosterDoc = await findRosterEntry(email: email, phone: phone)
        guard let rosterDoc else { return .notMember }

        let data = rosterDoc.data()
        let name = data["name"] as? String ?? "This person"
        let rosterEmail = (data["emailLower"] as? String) ?? rosterDoc.documentID

        if let profile = try? await repository.findProfile(email: rosterEmail) {
            return .memberOnApp(profile)
        }
        return .memberNotOnApp(name: name)
    }

    private func findRosterEntry(email: String?, phone: String?) async -> QueryDocumentSnapshot? {
        let roster = db.collection("memberRoster")

        if let email, !email.isEmpty {
            let snap = try? await roster
                .whereField("emailLower", isEqualTo: email.lowercased())
                .whereField("active", isEqualTo: true)
                .limit(to: 1).getDocuments()
            if let doc = snap?.documents.first { return doc }
        }
        if let phone, let e164 = Self.normalizePhone(phone) {
            let snap = try? await roster
                .whereField("phoneE164", isEqualTo: e164)
                .whereField("active", isEqualTo: true)
                .limit(to: 1).getDocuments()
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
