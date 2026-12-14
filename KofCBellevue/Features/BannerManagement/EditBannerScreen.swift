//
//  EditBannerScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/11/26.
//

import SwiftUI
import UniformTypeIdentifiers

struct EditBannerScreen: View {
    @EnvironmentObject private var model: BannerManagementViewModel
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var bannerHeight: CGFloat = 285
    @State private var draft: BannerContent
    @State private var imageData: Data?
    @State private var importing = false
    @State private var confirmPublish = false
    @State private var confirmRemove = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(content: BannerContent) { _draft = State(initialValue: content) }

    var body: some View {
        Form {
            Section("Banner image") {
                HomeBannerCard(banner: draft, imageOverride: imageData.flatMap { UIImage(data: $0) })
                    .frame(height: bannerHeight)
                Button("Choose JPEG or PNG") { importing = true }
                Text("Choose from Files. Maximum file size: 20 MB. The image is resized for sharing.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Image display", selection: Binding(
                    get: { draft.imageFit ?? "fill" },
                    set: { draft.imageFit = ($0 == "fit") ? "fit" : nil })) {
                    Text("Fill (may crop)").tag("fill")
                    Text("Fit (show whole image)").tag("fit")
                }
            }
            Section("Optional text over image") {
                TextField("Heading", text: $draft.title)
                TextField("Description", text: $draft.subtitle, axis: .vertical)
                TextField("Image description for accessibility", text: $draft.imageDescription, axis: .vertical)
                Toggle("Heading above image", isOn: Binding(
                    get: { draft.textAbove ?? false },
                    set: { draft.textAbove = $0 ? true : nil }))
                TextField("Button text (e.g. Make a Donation)", text: Binding(
                    get: { draft.linkButtonTitle ?? "" },
                    set: { draft.linkButtonTitle = $0.isEmpty ? nil : $0 }))
                TextField("Link URL (https://...)", text: Binding(
                    get: { draft.linkURL ?? "" },
                    set: { draft.linkURL = $0.isEmpty ? nil : $0 }))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("For a poster with text already included, leave Heading and Description empty.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show on Home when published", isOn: $draft.isEnabled)
                NavigationLink("Preview") { BannerPreviewScreen(banner: draft, imageData: imageData) }
                Button("Save Draft") { save(publish: false) }
                Button("Publish to All Members") { confirmPublish = true }
            } footer: {
                Text("Published banners are shared with all members. A draft is saved but hidden from Home.")
            }
            .disabled(isSaving)
            Section {
                Button("Remove Banner", role: .destructive) { confirmRemove = true }
                    .disabled(isSaving)
            }
        }
        .navigationTitle("Edit \(draft.slot.title)")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.jpeg, .png]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 20 * 1024 * 1024 else { throw BannerStoreError.tooLarge }
                let data = try Data(contentsOf: url)
                guard UIImage(data: data) != nil else { throw BannerStoreError.invalidImage }
                imageData = data
            } catch { errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Publish this banner to all members?", isPresented: $confirmPublish, titleVisibility: .visible) {
            Button("Publish") { save(publish: true) }
        } message: { Text("Every member will see this banner on Home.") }
        .confirmationDialog("Remove this banner for everyone?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                isSaving = true
                Task {
                    do { try await model.remove(draft.slot); dismiss() }
                    catch { errorMessage = error.localizedDescription }
                    isSaving = false
                }
            }
        }
        .alert("Could Not Save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func save(publish: Bool) {
        if let link = draft.linkURL, !link.trimmingCharacters(in: .whitespaces).isEmpty,
           draft.resolvedLink == nil {
            errorMessage = "Enter a valid web link, such as https://example.org/donate"
            return
        }
        isSaving = true
        Task {
            do {
                try await model.save(draft, imageData: imageData, publish: publish)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}
