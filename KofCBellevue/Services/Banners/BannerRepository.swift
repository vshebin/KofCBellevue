//
//  BannerRepository.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/9/26.
//

import Foundation

@MainActor
protocol BannerRepository: AnyObject {
    func load() throws -> [BannerContent]
    func save(_ banners: [BannerContent]) throws
}
