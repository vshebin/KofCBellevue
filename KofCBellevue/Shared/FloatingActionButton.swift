//
//  FloatingActionButton.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/10/26.
//

import SwiftUI

struct FloatingActionButton: View {
    let title: String
    var systemImage: String = "square.and.pencil"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(
                    Capsule().fill(Color(red: 0.14, green: 0.28, blue: 0.47))
                )
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 20)
        .accessibilityLabel(title)
    }
}

extension View {
    func floatingActionButton(
        _ title: String,
        systemImage: String = "square.and.pencil",
        action: @escaping () -> Void
    ) -> some View {
        overlay(alignment: .bottomTrailing) {
            FloatingActionButton(title: title, systemImage: systemImage, action: action)
        }
    }
}
