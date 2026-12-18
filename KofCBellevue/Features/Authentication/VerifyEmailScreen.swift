//
//  VerifyEmailScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/16/26.
//

import SwiftUI
import FirebaseAuth

struct VerifyEmailScreen: View {
    @EnvironmentObject private var session: AuthSession
    let onVerified: () -> Void

    @State private var message: String?
    @State private var isChecking = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            Text("Verify your email")
                .font(.title2.bold())

            Text("We sent a link to \(Auth.auth().currentUser?.email ?? "your email address"). Open it, then come back and tap the button below.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                Task { await checkVerified() }
            } label: {
                Text("I've verified my email").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isChecking)

            Button("Resend email") { Task { await resend() } }

            Button("Sign out", role: .destructive) { session.signOut() }

            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(maxWidth: 480)
        .task { await resend() }
    }

    private func checkVerified() async {
        guard let user = Auth.auth().currentUser else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            try await user.reload()
            if user.isEmailVerified {
                _ = try await user.getIDTokenResult(forcingRefresh: true)
                onVerified()
            } else {
                message = "Not verified yet. Open the link in your email first."
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func resend() async {
        guard let user = Auth.auth().currentUser, !user.isEmailVerified else { return }
        do {
            try await user.sendEmailVerification()
            message = "Verification email sent. Check your spam folder too."
        } catch {
            message = error.localizedDescription
        }
    }
}
