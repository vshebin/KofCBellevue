//
//  AppLinks.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import Foundation

enum AppLinks {
    // TODO: Replace these three values with your real pages and address before submitting.
    static let privacyPolicy = URL(string: "https://example.com/privacy")!
    static let termsOfUse = URL(string: "https://example.com/terms")!
    static let supportEmail = "support@example.com"

    static var supportMailto: URL {
        URL(string: "mailto:\(supportEmail)")!
    }
}
