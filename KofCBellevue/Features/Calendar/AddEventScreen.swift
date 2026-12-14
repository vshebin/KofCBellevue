//
//  AddEventScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/11/26.
//

import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct AddEventScreen: View {
    @Environment(\.dismiss) private var dismiss

    let initialDate: Date
    var editing: KofCEvent? = nil
    var onFinished: (() -> Void)? = nil

    @State private var title: String
    @State private var category: EventCategory
    @State private var allDay: Bool
    @State private var start: Date
    @State private var hasEnd: Bool
    @State private var end: Date
    @State private var location: String
    @State private var details: String
    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?
    @State private var colorKey: String?
    @State private var reminderMinutes: [Int]

    private let categories: [EventCategory] = [.council, .holyDay, .feast, .other]

    init(initialDate: Date, editing: KofCEvent? = nil, onFinished: (() -> Void)? = nil) {
        self.initialDate = initialDate
        self.editing = editing
        self.onFinished = onFinished

        if let event = editing {
            _title = State(initialValue: event.title)
            _category = State(initialValue: event.category)
            _allDay = State(initialValue: event.allDay)
            _start = State(initialValue: event.start)
            _hasEnd = State(initialValue: event.end != nil)
            _end = State(initialValue: event.end ?? event.start.addingTimeInterval(3600))
            _location = State(initialValue: event.location)
            _details = State(initialValue: event.details)
            _colorKey = State(initialValue: event.colorKey)
            _reminderMinutes = State(initialValue: event.reminderMinutes)
        } else {
            let evening = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: initialDate) ?? initialDate
            _title = State(initialValue: "")
            _category = State(initialValue: .council)
            _allDay = State(initialValue: false)
            _start = State(initialValue: evening)
            _hasEnd = State(initialValue: false)
            _end = State(initialValue: evening.addingTimeInterval(3600))
            _location = State(initialValue: "")
            _details = State(initialValue: "")
            _colorKey = State(initialValue: nil)
            _reminderMinutes = State(initialValue: [])
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Event") {
                    TextField("Title", text: $title, axis: .vertical)
                        .lineLimit(1...4)

                    Picker("Type", selection: $category) {
                        ForEach(categories, id: \.rawValue) { item in
                            HStack {
                                Circle().fill(item.color).frame(width: 12, height: 12)
                                Text(item.label)
                            }
                            .tag(item)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("When") {
                    Toggle("All day", isOn: $allDay)
                    DatePicker("Starts", selection: $start,
                               displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                    Toggle("Has end time", isOn: $hasEnd)
                    if hasEnd {
                        DatePicker("Ends", selection: $end, in: start...,
                                   displayedComponents: allDay ? .date : [.date, .hourAndMinute])
                    }
                }

                Section("Where") {
                    TextField("Address or place", text: $location, axis: .vertical)
                        .lineLimit(1...4)
                }

                Section("Details") {
                    TextField("Notes for members", text: $details, axis: .vertical)
                        .lineLimit(2...8)
                }
                
                ReminderOptionsSection(minutes: $reminderMinutes)
                
                Section("Color") {
                    Button {
                        colorKey = nil
                    } label: {
                        HStack {
                            Circle().fill(category.color).frame(width: 24, height: 24)
                            Text("Match event type")
                            Spacer()
                            if colorKey == nil { Image(systemName: "checkmark") }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 12) {
                        ForEach(EventPalette.all) { item in
                            Button {
                                colorKey = item.key
                            } label: {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 40, height: 40)
                                    .overlay {
                                        if colorKey == item.key {
                                            Image(systemName: "checkmark")
                                                .font(.headline.bold())
                                                .foregroundStyle(Color.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item.name)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if editing != nil {
                    Section {
                        Button("Delete event", role: .destructive) {
                            showDeleteConfirm = true
                        }
                    }
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(Color.red) }
                }
            }
            .navigationTitle(editing == nil ? "New Event" : "Edit Event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") { save() }
                        .disabled(isSaving || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(
                "Delete this event for all members?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) { delete() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil

        var data: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "start": Timestamp(date: start),
            "allDay": allDay,
            "location": location.trimmingCharacters(in: .whitespacesAndNewlines),
            "details": details.trimmingCharacters(in: .whitespacesAndNewlines),
            "category": category.rawValue,
            "reminderMinutes": reminderMinutes
        ]
        data["end"] = hasEnd ? Timestamp(date: end) : FieldValue.delete()
        
        if editing != nil {
            data["colorKey"] = colorKey ?? FieldValue.delete()
        } else if let colorKey {
            data["colorKey"] = colorKey
        }

        let collection = Firestore.firestore().collection("events")

        if let editing {
            data["updatedBy"] = Auth.auth().currentUser?.uid ?? ""
            data["updatedAt"] = FieldValue.serverTimestamp()
            collection.document(editing.id).updateData(data, completion: finish)
        } else {
            if !hasEnd { data.removeValue(forKey: "end") }
            data["createdBy"] = Auth.auth().currentUser?.uid ?? ""
            data["createdAt"] = FieldValue.serverTimestamp()
            collection.addDocument(data: data, completion: finish)
        }
    }

    private func delete() {
        guard let editing else { return }
        isSaving = true
        Firestore.firestore().collection("events").document(editing.id).delete(completion: finish)
    }

    private func finish(_ error: Error?) {
        isSaving = false
        if let error {
            errorMessage = error.localizedDescription
        } else {
            dismiss()
            onFinished?()
        }
    }
}
