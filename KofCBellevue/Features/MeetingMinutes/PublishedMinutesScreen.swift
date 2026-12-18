//
//  PublishedMinutesScreen.swift
//  KofCBellevue
//
//  Created by Shebin on 11/7/26.
//

import SwiftUI
import QuickLook
import UniformTypeIdentifiers

struct PublishedMinutesScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = MinutesViewModel()
    @StateObject private var permission = MinutesPermission()

    @State private var showImporter = false
    @State private var previewURL: URL?
    @State private var isWorking = false
    @State private var alertText: String?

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

                    if !latest.attachments.isEmpty {
                        Divider()
                        Text("Attachments").font(.headline)
                        ForEach(latest.attachments) { file in
                            Button { open(file) } label: {
                                Label(file.name, systemImage: "doc.richtext")
                            }
                        }
                    }

                    if isWorking { ProgressView() }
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
            ToolbarItem(placement: .cancellationAction) {
                if permission.canEdit, model.latest != nil {
                    Button("Add PDF") { showImporter = true }
                        .disabled(isWorking)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.pdf],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, let id = model.latest?.id else { return }
            let picked = MinutesViewModel.readPDFs(urls)
            if !picked.skipped.isEmpty {
                alertText = "Skipped (over 10 MB or unreadable): \(picked.skipped.joined(separator: ", "))"
            }
            guard !picked.files.isEmpty else { return }
            isWorking = true
            Task {
                do {
                    try await MinutesViewModel.addAttachments(picked.files, to: id)
                } catch {
                    alertText = error.localizedDescription
                }
                isWorking = false
            }
        }
        .quickLookPreview($previewURL)
        .alert("Meeting Minutes", isPresented: Binding(
            get: { alertText != nil },
            set: { if !$0 { alertText = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertText ?? "")
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .task { await permission.load() }
    }

    private func open(_ file: MinutesAttachment) {
        isWorking = true
        Task {
            do {
                previewURL = try await MinutesViewModel.download(file)
            } catch {
                alertText = error.localizedDescription
            }
            isWorking = false
        }
    }
}
