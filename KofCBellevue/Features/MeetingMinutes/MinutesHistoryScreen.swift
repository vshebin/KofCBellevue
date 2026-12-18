//
//  MinutesHistoryScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/17/26.
//

import SwiftUI

struct MinutesHistoryScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = MinutesViewModel()
    @StateObject private var permission = EventPermission()

    @State private var pendingDelete: PublishedMinutes?
    @State private var deleteError: String?

    var body: some View {
        List {
            if model.isLoading {
                ProgressView("Loading minutes…")
            } else if let error = model.errorMessage {
                Text(error).foregroundStyle(.secondary)
            } else if model.minutes.isEmpty {
                ContentUnavailableView(
                    "No Published Minutes",
                    systemImage: "doc.text",
                    description: Text("Published meeting minutes will appear here.")
                )
            } else {
                ForEach(model.minutes) { item in
                    NavigationLink {
                        MinutesDetailView(
                            item: item,
                            canDelete: permission.isAdmin,
                            onDelete: { await delete(item) }
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.headline).lineLimit(2)
                            Text(item.publishedAt.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if permission.isAdmin {
                            Button(role: .destructive) {
                                pendingDelete = item
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Minutes History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .confirmationDialog(
            "Delete these minutes?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { item in
            Button("Delete", role: .destructive) {
                Task { await delete(item) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("\"\(item.title)\" will be removed for all members.")
        }
        .alert("Could not delete", isPresented: Binding(
            get: { deleteError != nil },
            set: { if !$0 { deleteError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .onAppear {
            model.start()
            permission.load()
        }
        .onDisappear { model.stop() }
    }

    private func delete(_ item: PublishedMinutes) async {
        do {
            try await MinutesViewModel.delete(id: item.id)
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

private struct MinutesDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let item: PublishedMinutes
    let canDelete: Bool
    let onDelete: () async -> Void

    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(item.title)
                    .font(.title.bold())
                    .textSelection(.enabled)

                Text("Published \(item.publishedAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Divider()

                Text(item.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)

                if canDelete {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Delete minutes", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 12)
                }
            }
            .padding(24)
        }
        .navigationTitle("Minutes")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete these minutes?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    await onDelete()
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They will be removed for all members.")
        }
    }
}
