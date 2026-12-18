//
//  PublishMinutesScreen.swift
//  KofCBellevue
//
//  Created by Shebin on 11/7/26.
//

import SwiftUI
import UniformTypeIdentifiers

// Local-only storage shared by the editor and Home banner.
// This prototype supports one draft and one published MOM.
enum LocalMinutesStorage {
    static let draftTitleKey = "mom.draft.title"
    static let draftBodyKey = "mom.draft.body"

    static let publishedTitleKey = "mom.published.title"
    static let publishedBodyKey = "mom.published.body"
    static let publishedDateKey = "mom.published.date"

    @MainActor
    static func refreshBanner(
        in bannerModel: BannerManagementViewModel
    ) {
        let defaults = UserDefaults.standard

        let title = defaults.string(
            forKey: publishedTitleKey
        ) ?? ""

        let body = defaults.string(
            forKey: publishedBodyKey
        ) ?? ""

        guard !title.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty,
        !body.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            bannerModel.setLatestMinutesBanner(nil)
            return
        }

        let publishedDate = defaults.object(
            forKey: publishedDateKey
        ) as? Date

        let subtitle: String

        if let publishedDate {
            subtitle = "Published \(publishedDate.formatted(date: .abbreviated, time: .omitted))"
        } else {
            subtitle = "Published meeting minutes"
        }

        bannerModel.setLatestMinutesBanner(
            BannerContent(
                slot: .minutes,
                title: title,
                subtitle: subtitle,
                imageDescription: "Published meeting minutes",
                isPublished: true,
                isEnabled: true
            )
        )
    }
}

struct PublishMinutesScreen: View {
    @EnvironmentObject private var bannerModel:
        BannerManagementViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage(LocalMinutesStorage.draftTitleKey)
    private var savedDraftTitle = ""

    @AppStorage(LocalMinutesStorage.draftBodyKey)
    private var savedDraftBody = ""

    @State private var title = ""
    @State private var minutesBody = ""

    @State private var loadedDraft = false
    @State private var showPreview = false
    @State private var showPublishConfirmation = false

    @State private var showMessage = false
    @State private var messageTitle = ""
    @State private var messageText = ""
    @State private var pdfs: [PickedPDF] = []
    @State private var showImporter = false
    @State private var isPublishing = false

    private var canPublish: Bool {
        !title.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty &&
        !minutesBody.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty
    }
    
    var body: some View {
        Section("Attachments (PDF, up to 10 MB each)") {
            ForEach(pdfs) { pdf in
                Label(pdf.name, systemImage: "doc.richtext")
            }
            .onDelete { pdfs.remove(atOffsets: $0) }

            Button("Add PDF") { showImporter = true }
        }
        
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.pdf],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let picked = MinutesViewModel.readPDFs(urls)
            pdfs.append(contentsOf: picked.files)
            if !picked.skipped.isEmpty {
                notify(title: "Some files skipped",
                       text: "Over 10 MB or unreadable: \(picked.skipped.joined(separator: ", "))")
            }
        }

        Form {
            Section("Meeting title") {
                TextField(
                    "For example: November Council Meeting",
                    text: $title,
                    axis: .vertical
                )
            }

            Section("Minutes of meeting") {
                TextEditor(text: $minutesBody)
                    .frame(minHeight: 300)
                    .accessibilityLabel("Meeting minutes")
            }

            Section {
                Button("Save Draft") {
                    saveDraft()

                    notify(
                        title: "Draft Saved",
                        text: "Your draft is saved on this device."
                    )
                }

                Button("Preview") {
                    showPreview = true
                }
                .disabled(!canPublish)

                Button("Publish Minutes") {
                    showPublishConfirmation = true
                }
                .disabled(!canPublish)
                
            } footer: {
                Text("Publishing shares these minutes with all active members and updates Banner 5 on Home.")
            }
        }
        .navigationTitle("Publish Minutes")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loadedDraft else { return }

            title = savedDraftTitle
            minutesBody = savedDraftBody
            loadedDraft = true
        }
        .sheet(isPresented: $showPreview) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(title)
                            .font(.title.bold())

                        Text(minutesBody)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .textSelection(.enabled)
                    }
                    .padding()
                }
                .navigationTitle("MOM Preview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
        .confirmationDialog(
            "Publish these minutes?",
            isPresented: $showPublishConfirmation,
            titleVisibility: .visible
        ) {
            Button("Publish") { publish() }
        } message: {
            Text("This sends the minutes to all active members and updates Banner 5 on Home.")
        }

        .alert(
            messageTitle,
            isPresented: $showMessage
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(messageText)
        }
    }

    private func saveDraft() {
        savedDraftTitle = title
        savedDraftBody = minutesBody
    }

    private func publish() {
        guard canPublish else { return }

        let publishedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let publishedBody = minutesBody.trimmingCharacters(in: .whitespacesAndNewlines)

        Task {
            do {
                try await MinutesViewModel.publish(title: publishedTitle, body: publishedBody)

                let defaults = UserDefaults.standard
                defaults.set(publishedTitle, forKey: LocalMinutesStorage.publishedTitleKey)
                defaults.set(publishedBody, forKey: LocalMinutesStorage.publishedBodyKey)
                defaults.set(Date(), forKey: LocalMinutesStorage.publishedDateKey)
                LocalMinutesStorage.refreshBanner(in: bannerModel)

                savedDraftTitle = ""
                savedDraftBody = ""
                title = ""
                minutesBody = ""

                notify(title: "Minutes Published",
                       text: "Your minutes are now visible to all active members.")
            } catch {
                notify(title: "Could not publish", text: error.localizedDescription)
            }
        }
    }


    private func notify(title: String, text: String) {
        messageTitle = title
        messageText = text
        showMessage = true
    }
}

#Preview("Publish Minutes") {
    NavigationStack {
        PublishMinutesScreen()
    }
    .environmentObject(
        BannerManagementViewModel(
            repository: LocalBannerRepository()
        )
    )
}
