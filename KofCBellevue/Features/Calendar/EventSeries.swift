//
//  EventSeries.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/13/26.
//

import Foundation
import FirebaseFirestore

enum SeriesRepeat: String, CaseIterable, Identifiable {
    case everyNWeeks, nthWeekdayOfMonth
    var id: String { rawValue }
    var label: String { self == .everyNWeeks ? "Every N weeks" : "Day of each month" }
}

struct SeriesOccurrence: Identifiable, Hashable {
    let seriesID: String
    let title: String
    let location: String
    let start: Date
    let end: Date
    var id: String { seriesID + "-" + EventSeries.dayKey(start) }
}

struct EventSeries: Identifiable, Equatable {
    var id = UUID().uuidString
    var title = ""
    var location = ""
    var details = ""
    var repeatKind: SeriesRepeat = .everyNWeeks
    var intervalWeeks = 2
    var weekday = 3                 // 1 = Sunday ... 3 = Tuesday ... 7 = Saturday
    var nth = 2                     // 1, 2, 3, 4 or -1 (last)
    var startDate = Date()          // first meeting date; anchor for "every N weeks"
    var startMinutes = 19 * 60      // minutes after midnight
    var durationMinutes = 120
    var until: Date? = nil
    var skippedDates: [String] = [] // "yyyy-MM-dd"
    var reminderMinutes: [Int] = [1440]
    var isActive = true

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        return c
    }()

    static let nthValues = [1, 2, 3, 4, -1]

    static func nthLabel(_ n: Int) -> String {
        switch n {
        case 1: return "1st"
        case 2: return "2nd"
        case 3: return "3rd"
        case 4: return "4th"
        default: return "Last"
        }
    }

    static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func timeText(_ minutes: Int) -> String {
        var c = DateComponents()
        c.hour = minutes / 60
        c.minute = minutes % 60
        let f = DateFormatter()
        f.timeStyle = .short
        f.timeZone = calendar.timeZone
        return f.string(from: calendar.date(from: c) ?? Date())
    }

    var summary: String {
        let day = Self.calendar.weekdaySymbols[max(0, min(6, weekday - 1))]
        let time = Self.timeText(startMinutes)
        switch repeatKind {
        case .everyNWeeks:
            return intervalWeeks <= 1 ? "Every \(day) at \(time)"
                                      : "Every \(intervalWeeks) weeks on \(day) at \(time)"
        case .nthWeekdayOfMonth:
            return "\(Self.nthLabel(nth)) \(day) of each month at \(time)"
        }
    }

    func occurrences(from rangeStart: Date, to rangeEnd: Date) -> [SeriesOccurrence] {
        guard isActive else { return [] }
        let cal = Self.calendar
        let first = cal.startOfDay(for: startDate)
        var days: [Date] = []

        switch repeatKind {
        case .everyNWeeks:
            let offset = (weekday - cal.component(.weekday, from: first) + 7) % 7
            guard var day = cal.date(byAdding: .day, value: offset, to: first) else { return [] }
            let step = max(1, intervalWeeks) * 7
            var count = 0
            while day <= rangeEnd && count < 3000 {
                days.append(day)
                guard let next = cal.date(byAdding: .day, value: step, to: day) else { break }
                day = next
                count += 1
            }
        case .nthWeekdayOfMonth:
            guard var month = cal.date(from: cal.dateComponents([.year, .month], from: first)) else { return [] }
            var count = 0
            while month <= rangeEnd && count < 600 {
                var c = cal.dateComponents([.year, .month], from: month)
                c.weekday = weekday
                c.weekdayOrdinal = nth
                if let day = cal.date(from: c) { days.append(day) }
                guard let next = cal.date(byAdding: .month, value: 1, to: month) else { break }
                month = next
                count += 1
            }
        }

        let lastDay = until.map { cal.startOfDay(for: $0) }
        var result: [SeriesOccurrence] = []
        for day in days {
            if day < first { continue }
            if let lastDay, day > lastDay { continue }
            if skippedDates.contains(Self.dayKey(day)) { continue }
            guard let start = cal.date(bySettingHour: startMinutes / 60,
                                       minute: startMinutes % 60, second: 0, of: day) else { continue }
            let end = start.addingTimeInterval(Double(durationMinutes) * 60)
            if end < rangeStart || start > rangeEnd { continue }
            result.append(SeriesOccurrence(seriesID: id, title: title, location: location,
                                           start: start, end: end))
        }
        return result
    }

    // MARK: Firestore

    var data: [String: Any] {
        var d: [String: Any] = [
            "title": title,
            "location": location,
            "details": details,
            "repeatKind": repeatKind.rawValue,
            "intervalWeeks": intervalWeeks,
            "weekday": weekday,
            "nth": nth,
            "startDate": Timestamp(date: startDate),
            "startMinutes": startMinutes,
            "durationMinutes": durationMinutes,
            "skippedDates": skippedDates,
            "reminderMinutes": reminderMinutes,
            "isActive": isActive,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if let until { d["until"] = Timestamp(date: until) }
        return d
    }

    init() {}

    init?(id: String, data d: [String: Any]) {
        guard let title = d["title"] as? String,
              let start = (d["startDate"] as? Timestamp)?.dateValue() else { return nil }
        self.id = id
        self.title = title
        location = d["location"] as? String ?? ""
        details = d["details"] as? String ?? ""
        repeatKind = SeriesRepeat(rawValue: d["repeatKind"] as? String ?? "") ?? .everyNWeeks
        intervalWeeks = (d["intervalWeeks"] as? NSNumber)?.intValue ?? 2
        weekday = (d["weekday"] as? NSNumber)?.intValue ?? 3
        nth = (d["nth"] as? NSNumber)?.intValue ?? 2
        startDate = start
        startMinutes = (d["startMinutes"] as? NSNumber)?.intValue ?? 19 * 60
        durationMinutes = (d["durationMinutes"] as? NSNumber)?.intValue ?? 120
        until = (d["until"] as? Timestamp)?.dateValue()
        skippedDates = d["skippedDates"] as? [String] ?? []
        reminderMinutes = (d["reminderMinutes"] as? [NSNumber])?.map { $0.intValue } ?? []
        isActive = d["isActive"] as? Bool ?? true
    }
}
