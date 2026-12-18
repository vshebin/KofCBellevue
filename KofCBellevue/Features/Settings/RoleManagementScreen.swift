//
//  RoleManagementScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/14/26.
//

import SwiftUI
import Combine
import FirebaseAuth
import FirebaseFirestore

struct MemberRoleRecord: Identifiable, Equatable {
    let id: String            // email, which is the document ID
    var name: String
    var roles: [String]
    var active: Bool
}

@MainActor
final class RoleManagementViewModel: ObservableObject {
    @Published var members: [MemberRoleRecord] = []
    @Published var errorMessage: String?
    private var listener: ListenerRegistration?
    private var col: CollectionReference { Firestore.firestore().collection("members") }

    func start() {
        guard listener == nil else { return }
        listener = col.addSnapshotListener { [weak self] snap, error in
            let docs = snap?.documents
            let msg = error?.localizedDescription
            Task { @MainActor in
                guard let self else { return }
                if let msg { self.errorMessage = msg; return }
                self.members = (docs ?? []).map { d in
                    let data = d.data()
                    var roles: [String] = []
                    if let list = data["roles"] as? [String] { roles = list }
                    else if let one = data["roles"] as? String { roles = [one] }
                    return MemberRoleRecord(id: d.documentID,
                                            name: data["name"] as? String ?? d.documentID,
                                            roles: roles.map { $0.lowercased() },
                                            active: data["active"] as? Bool ?? false)
                }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            }
        }
    }

    func stop() { listener?.remove(); listener = nil }

    func save(_ m: MemberRoleRecord) async {
        do {
            try await col.document(m.id).updateData(["roles": m.roles, "active": m.active])
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RoleManagementScreen: View {
    @StateObject private var model = RoleManagementViewModel()
    @State private var search = ""

    private var myEmail: String { Auth.auth().currentUser?.email?.lowercased() ?? "" }
    private var filtered: [MemberRoleRecord] {
        search.isEmpty ? model.members : model.members.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        List {
            if let e = model.errorMessage {
                Text(e).font(.footnote).foregroundStyle(.red)
            }
            ForEach(filtered) { m in
                MemberRoleRow(member: m, isMe: m.id == myEmail) { await model.save($0) }
            }
        }
        .searchable(text: $search, prompt: "Search members")
        .navigationTitle("Manage Roles")
        .navigationBarTitleDisplayMode(.inline)
        .task { model.start() }
        .onDisappear { model.stop() }
    }
}

private struct MemberRoleRow: View {
    let member: MemberRoleRecord
    let isMe: Bool
    let onSave: (MemberRoleRecord) async -> Void

    private func update(_ change: (inout MemberRoleRecord) -> Void) {
        var m = member
        change(&m)
        Task { await onSave(m) }
    }

    private let assignable: [(key: String, label: String)] = [
        ("admin", "Admin"), ("coordinator", "Coordinator"),
        ("finance", "Finance"), ("communications", "Communications")
    ]

    private var roleSummary: String {
        let names = assignable.filter { member.roles.contains($0.key) }.map { $0.label }
        return names.isEmpty ? "Member" : names.joined(separator: ", ")
    }

    private func toggleRole(_ role: String) {
        update { m in
            if m.roles.contains(role) { m.roles.removeAll { $0 == role } }
            else { m.roles.append(role) }
            if !m.roles.contains("member") { m.roles.append("member") }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(member.name).font(.headline)
            Text(member.id).font(.caption).foregroundStyle(.secondary)
            Toggle("Active", isOn: Binding(get: { member.active },
                                           set: { on in update { $0.active = on } }))
            Menu {
                ForEach(assignable, id: \.key) { item in
                    Button { toggleRole(item.key) } label: {
                        if member.roles.contains(item.key) {
                            Label(item.label, systemImage: "checkmark")
                        } else {
                            Text(item.label)
                        }
                    }
                }
            } label: {
                HStack {
                    Text("Roles").foregroundStyle(.primary)
                    Spacer()
                    Text(roleSummary).foregroundStyle(.secondary)
                    Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
                }
            }
            if isMe {
                Text("You can't change your own access.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .disabled(isMe)
        .padding(.vertical, 4)
    }
}
