//
//  SettingsScreen.swift
//  KofCBellevue
//
//  Created by Shebin on 11/6/26.
//

import SwiftUI
import FirebaseAuth

struct SettingsScreen: View {
    @Binding var appearance: String

    @EnvironmentObject private var session: AuthSession
    @ObservedObject private var blocked = BlockedUsers.shared

    @State private var showDeleteConfirm = false
    @State private var showPasswordPrompt = false
    @State private var password = ""
    @State private var isDeleting = false

    private var usesPassword: Bool {
        session.user?.providerData.contains { $0.providerID == "password" } ?? false
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    Text("System").tag("System")
                    Text("Light").tag("Light")
                    Text("Dark").tag("Dark")
                }
            }

            Section("Notifications") {
                NavigationLink("Notification preferences") {
                    NotificationSettingsScreen()
                }
            }

            if !blocked.ids.isEmpty {
                Section("Safety") {
                    Button("Unblock all members (\(blocked.ids.count))") {
                        blocked.unblockAll()
                    }
                }
            }

            Section("Information") {
                NavigationLink("About KofC Bellevue") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("KofC Bellevue")
                                .font(.largeTitle.bold())

                            Text("A community communication app for KofC Bellevue.")

                            Text(versionText)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    }
                    .navigationTitle("About")
                }

                Link("Privacy Policy", destination: AppLinks.privacyPolicy)
                Link("Terms of Use", destination: AppLinks.termsOfUse)
                Link("Contact support", destination: AppLinks.supportMailto)
            }

            Section {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    if isDeleting {
                        ProgressView()
                    } else {
                        Text("Delete account")
                    }
                }
                .disabled(isDeleting || session.user == nil)
            } header: {
                Text("Account")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Deleting your account permanently removes your login and your profile from the app.")
                    if let message = session.errorMessage {
                        Text(message).foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .confirmationDialog(
            "Delete your account?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete account", role: .destructive) {
                if usesPassword {
                    showPasswordPrompt = true
                } else {
                    runDelete(password: nil)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
        .alert("Confirm your password", isPresented: $showPasswordPrompt) {
            SecureField("Password", text: $password)
            Button("Delete", role: .destructive) {
                let entered = password
                password = ""
                runDelete(password: entered)
            }
            Button("Cancel", role: .cancel) { password = "" }
        } message: {
            Text("Enter your password to permanently delete your account.")
        }
    }

    private func runDelete(password: String?) {
        isDeleting = true
        Task {
            _ = await session.deleteAccount(password: password)
            isDeleting = false
        }
    }
}
