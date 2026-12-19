//
//  EventsScreen.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/11/26.
//

import SwiftUI
import Combine
import FirebaseFirestore

// MARK: - Model

enum EventCategory: String {
    case council, holyDay, feast, other
    
    init(raw: String?) {
        self = EventCategory(rawValue: raw ?? "") ?? .other
    }
    
    var label: String {
        switch self {
        case .council: return "Council Meeting"
        case .holyDay: return "Holy Day of Obligation"
        case .feast: return "Catholic Feast / Holiday"
        case .other: return "Event"
        }
    }
    
    var color: Color {
        switch self {
        case .council: return Color.orange
        case .holyDay: return Color.red
        case .feast: return Color(red: 0.42, green: 0.48, blue: 0.62)
        case .other: return Color.accentColor
        }
    }
}

struct EventColor: Identifiable {
    let key: String
    let name: String
    let color: Color
    var id: String { key }
}

enum EventPalette {
    static let all: [EventColor] = [
        EventColor(key: "orange", name: "Orange", color: .orange),
        EventColor(key: "red", name: "Red", color: .red),
        EventColor(key: "blue", name: "Blue", color: .blue),
        EventColor(key: "green", name: "Green", color: .green),
        EventColor(key: "purple", name: "Purple", color: .purple),
        EventColor(key: "pink", name: "Pink", color: .pink),
        EventColor(key: "teal", name: "Teal", color: .teal),
        EventColor(key: "brown", name: "Brown", color: .brown),
        EventColor(key: "slate", name: "Slate", color: Color(red: 0.42, green: 0.48, blue: 0.62))
    ]
    
    static func color(for key: String?) -> Color? {
        all.first { $0.key == key }?.color
    }
}

struct KofCEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date?
    let allDay: Bool
    let location: String
    let details: String
    let category: EventCategory
    let colorKey: String?
    
    var reminderMinutes: [Int] = []
    var seriesID: String? = nil
    var color: Color { EventPalette.color(for: colorKey) ?? category.color }
    var colorID: String { colorKey ?? "type-\(category.rawValue)" }
}

// MARK: - Data

@MainActor
final class EventsViewModel: ObservableObject {
    @Published var events: [KofCEvent] = []
    @Published var errorMessage: String?
    @Published var isLoading = true
    
    private var listener: ListenerRegistration?
    
    func start() {
        guard listener == nil else { return }
        listener = Firestore.firestore().collection("events")
            .order(by: "start")
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self else { return }
                    self.isLoading = false
                    if let error {
                        self.errorMessage = error.localizedDescription
                        return
                    }
                    self.errorMessage = nil
                    self.events = (snapshot?.documents ?? []).compactMap { doc in
                        let data = doc.data()
                        guard let title = data["title"] as? String,
                              let start = (data["start"] as? Timestamp)?.dateValue()
                                else { return nil }
                        return KofCEvent(
                            id: doc.documentID,
                            title: title,
                            start: start,
                            end: (data["end"] as? Timestamp)?.dateValue(),
                            allDay: data["allDay"] as? Bool ?? false,
                            location: data["location"] as? String ?? "",
                            details: data["details"] as? String ?? "",
                            category: EventCategory(raw: data["category"] as? String),
                            colorKey: data["colorKey"] as? String,
                            reminderMinutes: (data["reminderMinutes"] as? [NSNumber])?.map { $0.intValue } ?? []
                        )
                    }
                }
            }
    }
    
    func stop() {
        listener?.remove()
        listener = nil
    }
}

// MARK: - Full screen (scrolls on its own)

struct EventsScreen: View {
    var canEdit: Bool = false
    
    var body: some View {
        ScrollView {
            CalendarSection(canEdit: canEdit)
                .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Embeddable calendar (no scroll view inside)

struct CalendarSection: View {
    var canEdit: Bool = false
    
    @StateObject private var model = EventsViewModel()
    @EnvironmentObject private var seriesStore: SeriesStore
    @State private var monthStart = CalendarSection.startOfMonth(Date())
    @State private var selectedDay: Date?
    @State private var showingAdd = false
    
    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            gridCard
            legend
            addEventButton
            listSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .sheet(isPresented: $showingAdd) {
            AddEventScreen(initialDate: selectedDay ?? Date())
        }
    }
    
    // MARK: Header
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(monthStart.formatted(.dateTime.month(.wide).year()))
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                
                Spacer()
                
                Button {
                    monthStart = Self.startOfMonth(Date())
                    selectedDay = calendar.startOfDay(for: Date())
                } label: {
                    Text("Today")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Color.accentColor))
                        .foregroundStyle(Color.white)
                }
            }
        }
    }
    
    // MARK: Helpers :
    
    private var allEvents: [KofCEvent] {
        let from = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        let to = calendar.date(byAdding: .month, value: 2, to: monthStart) ?? monthStart
        let fromSeries = seriesStore.occurrences(from: from, to: to).map { o in
            KofCEvent(
                id: o.id, title: o.title, start: o.start, end: o.end, allDay: false,
                location: o.location,
                details: seriesStore.series.first { $0.id == o.seriesID }?.details ?? "",
                category: .council, colorKey: nil,
                reminderMinutes: [], seriesID: o.seriesID)
        }
        return (model.events + fromSeries).sorted { $0.start < $1.start }
    }
    
    private func changeMonth(by value: Int) {
        if let next = calendar.date(byAdding: .month, value: value, to: monthStart) {
            monthStart = Self.startOfMonth(next)
            selectedDay = nil
        }
    }
    
    private func sideArrow(systemName: String, label: String, delta: Int) -> some View {
        Button {
            changeMonth(by: delta)
        } label: {
            Image(systemName: systemName)
                .font(.title.weight(.bold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 140)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
    
    // MARK: Grid
    
    private var weekdaySymbols: [String] {
        let symbols = calendar.shortWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        return Array(symbols[shift...] + symbols[..<shift])
    }
    
    private var gridDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        let weekday = calendar.component(.weekday, from: monthStart)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var result: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            result.append(calendar.date(byAdding: .day, value: day - 1, to: monthStart))
        }
        return result
    }
    
    private var gridCard: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(gridDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 58)
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 30)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemGroupedBackground)))
        .overlay(alignment: .leading) {
            sideArrow(systemName: "chevron.left", label: "Previous month", delta: -1)
        }
        .overlay(alignment: .trailing) {
            sideArrow(systemName: "chevron.right", label: "Next month", delta: 1)
        }
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -60 { changeMonth(by: 1) }
                if value.translation.width > 60 { changeMonth(by: -1) }
            }
        )
    }
    
    private func dayCell(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
        let dayEvents = events(on: day)
        var seen: [KofCEvent] = []
        for event in dayEvents where !seen.contains(where: { $0.colorID == event.colorID }) {
            seen.append(event)
        }
        
        return Button {
            selectedDay = isSelected ? nil : day
        } label: {
            VStack(spacing: 4) {
                Text(day.formatted(.dateTime.day()))
                    .font(.title3.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(isToday ? Color.primary : Color.clear))
                    .overlay(Circle().stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 3))
                    .foregroundStyle(isToday ? Color(.systemBackground) : Color.primary)
                
                HStack(spacing: 3) {
                    ForEach(Array(seen.prefix(3).enumerated()), id: \.offset) { _, event in
                        Circle().fill(event.color).frame(width: 10, height: 10)
                    }
                }
                .frame(height: 10)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            day.formatted(.dateTime.weekday(.wide).month(.wide).day())
            + (dayEvents.isEmpty ? "" : ", \(dayEvents.count) event\(dayEvents.count == 1 ? "" : "s")")
        )
    }
    
    // MARK: Legend
    
    private var legend: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach([EventCategory.council, .holyDay, .feast], id: \.rawValue) { category in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(category.color)
                        .frame(width: 12, height: 12)
                        .padding(.top, 4)
                    Text(category.label)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    
    @ViewBuilder
    private var addEventButton: some View {
        if canEdit {
            VStack(spacing: 10) {
                Button {
                    showingAdd = true
                } label: {
                    Label("Add event", systemImage: "plus.circle.fill")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.secondarySystemGroupedBackground)))
                }
                NavigationLink {
                    SeriesListScreen()
                } label: {
                    Label("Recurring events", systemImage: "repeat")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 12)
                            .fill(Color(.secondarySystemGroupedBackground)))
                }
            }
        }
    }
    
    // MARK: List
    
    private var listEvents: [KofCEvent] {
        if let selectedDay { return events(on: selectedDay) }
        guard let interval = calendar.dateInterval(of: .month, for: monthStart) else { return [] }
        return allEvents.filter { event in
            let last = event.end ?? event.start
            return event.start < interval.end && last >= interval.start
        }
        .sorted { $0.start < $1.start }
    }
    
    private var listTitle: String {
        if let selectedDay {
            return selectedDay.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
        return "Events in \(monthStart.formatted(.dateTime.month(.wide)))"
    }
    
    private var listSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(listTitle)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
            
            if selectedDay != nil {
                Button("Show whole month") { selectedDay = nil }
                    .font(.title3.weight(.semibold))
            }
            
            if model.isLoading {
                ProgressView("Loading events…")
            } else if let error = model.errorMessage {
                Text(error)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if listEvents.isEmpty {
                Text(selectedDay == nil ? "No events this month." : "No events on this day.")
                    .font(.title3)
                    .foregroundStyle(Color.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(listEvents) { event in
                    NavigationLink {
                        EventDetailScreen(event: event, canEdit: canEdit)
                    } label: {
                        EventRow(event: event)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: Helpers
    
    private func events(on day: Date) -> [KofCEvent] {
        let dayStart = calendar.startOfDay(for: day)
        return allEvents.filter { event in
            let first = calendar.startOfDay(for: event.start)
            let last = calendar.startOfDay(for: event.end ?? event.start)
            return first <= dayStart && dayStart <= last
        }
        .sorted { $0.start < $1.start }
    }
    
    private static func startOfMonth(_ date: Date) -> Date {
        let calendar = Calendar.current
        return calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }
}

// MARK: - Row (text wraps, card stays screen width)

private struct EventRow: View {
    let event: KofCEvent
    
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text(event.start.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.caption.bold())
                Text(event.start.formatted(.dateTime.day()))
                    .font(.title.bold())
            }
            .foregroundStyle(Color.white)
            .frame(width: 64, height: 64)
            .background(RoundedRectangle(cornerRadius: 12).fill(event.category.color))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                
                Text(event.category.label)
                    .font(.subheadline)
                    .foregroundStyle(event.category.color)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                
                Text(timeText(for: event))
                    .font(.body)
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                
                if !event.location.isEmpty {
                    Text(event.location)
                        .font(.body)
                        .foregroundStyle(Color.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            
            Image(systemName: "chevron.right")
                .foregroundStyle(Color.secondary)
                .padding(.top, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
    }
}

private func timeText(for event: KofCEvent) -> String {
    if event.allDay { return "All day" }
    let start = event.start.formatted(.dateTime.hour().minute())
    if let end = event.end, Calendar.current.isDate(end, inSameDayAs: event.start) {
        return "\(start) – \(end.formatted(.dateTime.hour().minute()))"
    }
    return start
}

// MARK: - Detail

struct EventDetailScreen: View {
    let event: KofCEvent
    var canEdit: Bool = false
    
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var seriesStore: SeriesStore
    @State private var showingEdit = false
    
    private var mapsURL: URL? {
        let query = event.location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://maps.apple.com/?q=\(query)")
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(event.category.label)
                    .font(.headline)
                    .foregroundStyle(event.category.color)
                    .fixedSize(horizontal: false, vertical: true)
                
                Text(event.title)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.start.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(timeText(for: event))
                        .font(.title3)
                }
                
                if !event.location.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(event.location)
                            .font(.title3)
                            .fixedSize(horizontal: false, vertical: true)
                        if let mapsURL {
                            Link(destination: mapsURL) {
                                Label("Open in Maps", systemImage: "map")
                                    .font(.title3.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor))
                                    .foregroundStyle(Color.white)
                            }
                        }
                    }
                }
                
                if !event.details.isEmpty {
                    Text(event.details)
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { print("Detail opened:", event.id, event.seriesID ?? "no series") }
        .onChange(of: seriesStore.series) { _, list in
            if let sid = event.seriesID, !list.contains(where: { $0.id == sid }) {
                dismiss()
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canEdit {
                ToolbarItem(placement: .primaryAction) {
                    Button(event.seriesID == nil ? "Edit" : "Edit series") { showingEdit = true }
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let sid = event.seriesID {
                NavigationStack {
                    if let s = seriesStore.series.first(where: { $0.id == sid }) {
                        SeriesEditorScreen(series: s, isNew: false)
                    } else {
                        Text("This series could not be found.")
                    }
                }
            } else {
                AddEventScreen(initialDate: event.start, editing: event) { dismiss() }
            }
        }
    }
}
