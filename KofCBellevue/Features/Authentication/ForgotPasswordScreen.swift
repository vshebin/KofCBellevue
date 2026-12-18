//
//  ForgotPasswordScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/18/26.
//

import SwiftUI
import FirebaseAuth

struct ForgotPasswordScreen: View {
    @Environment(\.dismiss) private var dismiss

    @State private var email: String
    @State private var isSending = false
    @State private var sent = false
    @State private var errorMessage: String?

    init(prefilledEmail: String = "") {
        _email = State(initialValue: prefilledEmail)
    }

    private var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "lock.rotation")
                    .font(.system(size: 52))
                    .foregroundStyle(.blue)
                    .padding(.top, 24)

                Text("Reset your password")
                    .font(.title2.bold())

                Text("Enter the email address you signed up with. We'll send you a link to choose a new password.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                TextField("Email address", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .disabled(isSending || sent)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if sent {
                    Label("If an account exists for \(trimmedEmail), a reset link is on its way. Check your spam folder too.",
                          systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button("Back to sign in") { dismiss() }
                        .buttonStyle(.bordered)
                } else {
                    Button {
                        Task { await sendReset() }
                    } label: {
                        Text(isSending ? "Sending…" : "Send reset link")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSending || trimmedEmail.isEmpty)
                }
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Forgot password")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func sendReset() async {
        isSending = true
        errorMessage = nil
        defer { isSending = false }

        do {
            try await Auth.auth().sendPasswordReset(withEmail: trimmedEmail)
            sent = true
        } catch {
            let code = AuthErrorCode(rawValue: (error as NSError).code)
            switch code {
            case .invalidEmail:
                errorMessage = "That email address doesn't look right."
            case .userNotFound:
                sent = true
            case .networkError:
                errorMessage = "No connection. Please try again."
            default:
                errorMessage = error.localizedDescription
            }
        }
    }
}
