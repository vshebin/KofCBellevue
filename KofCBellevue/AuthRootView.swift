//
//  AuthRootView.swift
//  KofCBellevue
//
//  Created by Shebin on 11/9/26.
//

import SwiftUI
import FirebaseAuth

struct AuthRootView<PublicBanner: View>: View {
    @EnvironmentObject private var session: AuthSession
    @State private var emailVerified = false

    private let publicBanner: () -> PublicBanner

    init(
        @ViewBuilder publicBanner: @escaping () -> PublicBanner
    ) {
        self.publicBanner = publicBanner
    }

    var body: some View {
        Group {
            if session.isRestoringSession {
                ProgressView("Opening KoC Bellevue…")
            } else if session.user != nil && !session.isBusy {
                if emailVerified {
                    ContentView()
                } else {
                    VerifyEmailScreen { emailVerified = true }
                }
            } else {
                PublicLandingScreen(
                bannerAssetName: "ChurchBanner"
                    )
            }
        }
        .task {
            session.start()
        }
        .onChange(of: session.user?.uid, initial: true) { _, _ in
            emailVerified = session.user?.isEmailVerified ?? false
        }
        .task(id: emailVerified) {
            if emailVerified { await MemberRecordService.ensureRecord() }
        }
    }
}
