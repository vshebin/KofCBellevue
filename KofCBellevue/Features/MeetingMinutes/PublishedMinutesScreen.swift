//
//  PublishedMinutesScreen.swift
//  KofCBellevue
//
//  Created by Shebin on 11/7/26.
//

import SwiftUI

struct PublishedMinutesScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = MinutesViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.isLoading {
                    ProgressView("Loading minutes…")
                } else if let error = model.errorMessage {
                    Text(error)
                        .foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let latest = model.latest {
                    Label("MEETING MINUTES", systemImage: "doc.text.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text(latest.title)
                        .font(.title.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)

                    Text("Published \(latest.publishedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Divider()

                    Text(latest.body)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                } else {
                    ContentUnavailableView(
                        "No Published Minutes",
                        systemImage: "doc.text",
                        description: Text("Published meeting minutes will appear here.")
                    )
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Meeting Minutes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}
