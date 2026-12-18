//
//  AuthSession+DeleteAccount.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation
import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn

extension AuthSession {

    private enum DeleteAccountError: LocalizedError {
        case notSignedIn
        case passwordRequired
        case googleUnavailable

        var errorDescription: String? {
            switch self {
            case .notSignedIn: return "You are not signed in."
            case .passwordRequired: return "Enter your password to delete your account."
            case .googleUnavailable: return "Unable to open Google sign-in to confirm your identity."
            }
        }
    }

    /// Re-confirms identity, removes the profile document, then deletes the login account.
    /// Returns true when the account was deleted.
    func deleteAccount(password: String?) async -> Bool {
        guard let user = Auth.auth().currentUser else {
            errorMessage = DeleteAccountError.notSignedIn.localizedDescription
            return false
        }

        errorMessage = nil

        do {
            try await reauthenticateForDeletion(user, password: password)

            // Remove the app profile first; Firestore rules need a signed-in user.
            try? await Firestore.firestore()
                .collection("users")
                .document(user.uid)
                .delete()

            try await user.delete()

            GIDSignIn.sharedInstance.signOut()
            Self.removeLocalProfilePhotos()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func reauthenticateForDeletion(_ user: User, password: String?) async throws {
        if let password, !password.isEmpty, let email = user.email {
            let credential = EmailAuthProvider.credential(withEmail: email, password: password)
            try await user.reauthenticate(with: credential)
            return
        }

        let usesGoogle = user.providerData.contains { $0.providerID == "google.com" }
        guard usesGoogle else { throw DeleteAccountError.passwordRequired }

        guard let clientID = FirebaseApp.app()?.options.clientID,
              let presenter = Self.topViewController() else {
            throw DeleteAccountError.googleUnavailable
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)

        guard let idToken = result.user.idToken?.tokenString else {
            throw DeleteAccountError.googleUnavailable
        }

        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        try await user.reauthenticate(with: credential)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }

        guard var controller = scene?.windows
            .first(where: { $0.isKeyWindow })?
            .rootViewController else { return nil }

        while let presented = controller.presentedViewController {
            controller = presented
        }
        return controller
    }

    private static func removeLocalProfilePhotos() {
        guard let support = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else { return }

        try? FileManager.default.removeItem(
            at: support.appendingPathComponent("ProfilePhotos", isDirectory: true)
        )
    }
}
