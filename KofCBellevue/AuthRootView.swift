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
    @EnvironmentObject private var seriesStore: SeriesStore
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
                    MemberGateView { ContentView() }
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
        .onChange(of: session.user?.uid, initial: true) { _, uid in
            emailVerified = session.user?.isEmailVerified ?? false
            if uid == nil { seriesStore.reset() }
        }
        .task(id: emailVerified) {
            guard emailVerified else { return }
            await MemberRecordService.ensureRecord()
            if let uid = session.user?.uid {
                await session.syncRemoteProfileImage(for: uid)
            }
        }
    }
}
