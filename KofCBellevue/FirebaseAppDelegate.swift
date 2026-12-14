//
//  FirebaseAppDelegate.swift
//  KofCBellevue
//
//  Created by Shebin on 11/9/26.
//

import Foundation
import UIKit
import FirebaseCore
import UserNotifications

final class FirebaseAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions:
            [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseApp.configure()
        UNUserNotificationCenter.current().delegate = self

        #if DEBUG
        print("Firebase initialized.")
        print("Firebase project:", FirebaseApp.app()?.options.projectID ?? "Unknown")
        #endif

        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
