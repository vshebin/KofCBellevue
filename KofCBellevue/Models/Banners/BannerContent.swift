//
//  BannerContent.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation

struct BannerContent: Identifiable, Codable, Equatable {
    var slot: BannerSlot
    var title: String = ""
    var subtitle: String = ""
    var imageDescription: String = ""
    var imageFilename: String? = nil
    var isPublished: Bool = false
    var isEnabled: Bool = true
    var linkButtonTitle: String? = nil
    var linkURL: String? = nil
    var imageFit: String? = nil
    var textAbove: Bool? = nil
    var imageRevision: Int? = nil
    var id: Int { slot.rawValue }

    var resolvedLink: URL? {
        let raw = (linkURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let full = raw.contains("://") ? raw : "https://" + raw
        guard let url = URL(string: full),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else { return nil }
        return url
    }
}
