//
//  SeriesViews.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/13/26.
//

import SwiftUI

struct ReminderOptionsSection: View {
    @Binding var minutes: [Int]
    private let options: [(Int, String)] = [
        (1440, "1 day before"), (120, "2 hours before"), (60, "1 hour before"), (30, "30 minutes before")
    ]
    var body: some View {
        Section {
            ForEach(options, id: \.0) { value, label in
                Toggle(label, isOn: Binding(
                    get: { minutes.contains(value) },
                    set: { on in
                        if on { if !minutes.contains(value) { minutes.append(value) } }
                        else { minutes.removeAll { $0 == value } }
                    }))
            }
        } header: { Text("Reminders") } footer: {
            Text("Members get a notification on their phone.")
        }
    }
}

struct SeriesListScreen: View {
    @EnvironmentObject private var store: SeriesStore
    @State private var editing: EventSeries?
    @State private var creating = false

    var body: some View {
        List {
            if store.series.isEmpty {
                Text("No recurring events yet.").foregroundStyle(.secondary)
            }
            ForEach(store.series) { s in
                Button { editing = s } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.headline)
                        Text(s.summary).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Recurring Events")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New recurring event")
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { SeriesEditorScreen(series: EventSeries(), isNew: true) }
        }
        .sheet(item: $editing) { s in
            NavigationStack { SeriesEditorScreen(series: s, isNew: false) }
        }
    }
}

struct SeriesEditorScreen: View {
    @EnvironmentObject private var store: SeriesStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EventSeries
    @State private var skipPick = Date()
    @State private var confirmDelete = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let isNew: Bool

    init(series: EventSeries, isNew: Bool) {
        _draft = State(initialValue: series)
        self.isNew = isNew
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                EventSeries.calendar.date(bySettingHour: draft.startMinutes / 60,
                                          minute: draft.startMinutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: {
                let c = EventSeries.calendar.dateComponents([.hour, .minute], from: $0)
                draft.startMinutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            })
    }

    var body: some View {
        Form {
            Section("Event") {
                TextField("Title", text: $draft.title)
                TextField("Location", text: $draft.location)
                TextField("Details", text: $draft.details, axis: .vertical)
            }
            Section("Repeat") {
                Picker("Pattern", selection: $draft.repeatKind) {
                    ForEach(SeriesRepeat.allCases) { Text($0.label).tag($0) }
                }
                if draft.repeatKind == .everyNWeeks {
                    Stepper("Every \(draft.intervalWeeks) week(s)", value: $draft.intervalWeeks, in: 1...8)
                } else {
                    Picker("Which", selection: $draft.nth) {
                        ForEach(EventSeries.nthValues, id: \.self) { Text(EventSeries.nthLabel($0)).tag($0) }
                    }
                }
                Picker("Day", selection: $draft.weekday) {
                    ForEach(1...7, id: \.self) { Text(EventSeries.calendar.weekdaySymbols[$0 - 1]).tag($0) }
                }
                DatePicker("Starts on", selection: $draft.startDate, displayedComponents: .date)
                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                Stepper("Length: \(draft.durationMinutes / 60)h \(draft.durationMinutes % 60)m",
                        value: $draft.durationMinutes, in: 30...720, step: 30)
                Toggle("Ends on a date", isOn: Binding(
                    get: { draft.until != nil },
                    set: { draft.until = $0 ? (draft.until ?? Date().addingTimeInterval(365 * 86_400)) : nil }))
                if draft.until != nil {
                    DatePicker("Last day", selection: Binding(
                        get: { draft.until ?? Date() }, set: { draft.until = $0 }),
                        displayedComponents: .date)
                }
                Text("Set “Starts on” to the first real meeting date. For every other week, this date fixes which weeks count.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ReminderOptionsSection(minutes: $draft.reminderMinutes)
            Section("Skip a date") {
                DatePicker("Date", selection: $skipPick, displayedComponents: .date)
                Button("Skip this date") {
                    let key = EventSeries.dayKey(skipPick)
                    if !draft.skippedDates.contains(key) { draft.skippedDates.append(key) }
                }
                ForEach(draft.skippedDates.sorted(), id: \.self) { Text($0) }
                    .onDelete { offsets in
                        let sorted = draft.skippedDates.sorted()
                        let remove = Set(offsets.map { sorted[$0] })
                        draft.skippedDates.removeAll { remove.contains($0) }
                    }
            }
            Section {
                Toggle("Active", isOn: $draft.isActive)
                Button("Save") { save() }
                    .disabled(isSaving || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                if !isNew { Button("Delete Series", role: .destructive) { confirmDelete = true } }
            }
        }
        .environment(\.timeZone, EventSeries.calendar.timeZone)
        .environment(\.calendar, EventSeries.calendar)
        .navigationTitle(isNew ? "New Recurring Event" : "Edit Series")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .confirmationDialog("Delete this whole series?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task {
                    do { try await store.delete(draft); dismiss() }
                    catch { errorMessage = error.localizedDescription }
                }
            }
        }
        .alert("Could Not Save", isPresented: Binding(get: { errorMessage != nil },
                                                     set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func save() {
        isSaving = true
        Task {
            do { try await store.save(draft); dismiss() }
            catch { errorMessage = error.localizedDescription }
            isSaving = false
        }
    }
}
