//
//  ReportService.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

enum ReportService {
    static func submit(
        conversationID: String,
        reportedUserID: String,
        messageID: String,
        messageText: String,
        reason: String
    ) async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw ChatError.notSignedIn
        }

        _ = try await Firestore.firestore()
            .collection("reports")
            .addDocument(data: [
                "reporterID": uid,
                "reportedUserID": reportedUserID,
                "conversationID": conversationID,
                "messageID": messageID,
                "messageText": String(messageText.prefix(500)),
                "reason": reason,
                "status": "open",
                "createdAt": FieldValue.serverTimestamp()
            ])
    }
}
