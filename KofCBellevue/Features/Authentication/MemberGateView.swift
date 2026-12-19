//
//  MemberGateView.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/18/26.
//

import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class MemberStatusModel: ObservableObject {
    enum State { case loading, active, pending }

    @Published private(set) var state: State = .loading
    private var listener: ListenerRegistration?

    func start() {
        guard listener == nil,
              let email = Auth.auth().currentUser?.email?.lowercased() else { return }

        listener = Firestore.firestore()
            .collection("members")
            .document(email)
            .addSnapshotListener { [weak self] snapshot, error in
                let active = snapshot?.data()?["active"] as? Bool == true
                let missingFromCache = (snapshot?.metadata.isFromCache ?? true)
                    && snapshot?.exists != true
                let failed = error != nil

                Task { @MainActor in
                    guard let self else { return }
                    if failed {
                        if self.state == .loading { self.state = .pending }
                        return
                    }
                    // Wait for the server before deciding a record is missing.
                    if missingFromCache { return }
                    self.state = active ? .active : .pending
                }
            }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }
}

struct MemberGateView<Content: View>: View {
    @StateObject private var model = MemberStatusModel()
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView("Checking your membership…")
            case .active:
                content()
            case .pending:
                PendingApprovalScreen()
            }
        }
        .task { model.start() }
        .onDisappear { model.stop() }
    }
}

struct PendingApprovalScreen: View {
    @EnvironmentObject private var session: AuthSession

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "hourglass")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            Text("Waiting for approval")
                .font(.title2.bold())

            Text("Your account \(Auth.auth().currentUser?.email ?? "") is verified. A KofC Bellevue admin needs to activate it before you can use the app. This screen updates by itself once you're approved.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Sign out", role: .destructive) { session.signOut() }
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: 480)
    }
}
