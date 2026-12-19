//
//  ReminderScheduler.swift
//  KofCBellevue
//
//  Created by Shebin Vins on 12/13/26.
//

import Foundation
import UserNotifications
import FirebaseFirestore

@MainActor
final class ReminderScheduler {
    static let shared = ReminderScheduler()
    
    private struct Item { let id: String; let fire: Date; let title: String; let body: String }
    private struct EventInfo { let id: String; let title: String; let start: Date; let allDay: Bool; let minutes: [Int] }
    
    private var eventsListener: ListenerRegistration?
    private var series: [EventSeries] = []
    private var events: [EventInfo] = []
    private let prefix = "evt-"
    private let maxPending = 55
    
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "eventRemindersEnabled") as? Bool ?? true
    }
    
    func start() {
        guard eventsListener == nil else { return }
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) }
        eventsListener = Firestore.firestore().collection("events").addSnapshotListener { [weak self] snapshot, error in
            if error != nil {
                Task { @MainActor in
                    self?.eventsListener?.remove()
                    self?.eventsListener = nil
                }
                return
            }
            guard let snapshot else { return }
            let parsed: [EventInfo] = snapshot.documents.compactMap { doc in
                let d = doc.data()
                guard let title = d["title"] as? String,
                      let start = (d["start"] as? Timestamp)?.dateValue() else { return nil }
                let minutes = (d["reminderMinutes"] as? [NSNumber])?.map { $0.intValue } ?? []
                return EventInfo(id: doc.documentID, title: title, start: start,
                                 allDay: d["allDay"] as? Bool ?? false, minutes: minutes)
            }
            Task { @MainActor in
                self?.events = parsed
                await self?.rebuild()
            }
        }
    }
    
    func updateSeries(_ list: [EventSeries]) {
        series = list
        Task { await rebuild() }
    }
    
    func rebuild() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(prefix) })
        guard Self.isEnabled else { ReminderLog.shared.replaceUpcoming(with: []); return }
        
        let now = Date()
        let horizon = now.addingTimeInterval(60 * 86_400)
        var items: [Item] = []
        
        for e in events {
            for m in e.minutes {
                let fire = fireDate(start: e.start, allDay: e.allDay, minutes: m)
                items.append(Item(id: "\(prefix)\(e.id)-\(m)", fire: fire, title: e.title,
                                  body: body(start: e.start, allDay: e.allDay, minutes: m)))
            }
        }
        for s in series {
            for o in s.occurrences(from: now, to: horizon) {
                for m in s.reminderMinutes {
                    let fire = fireDate(start: o.start, allDay: false, minutes: m)
                    items.append(Item(id: "\(prefix)\(o.id)-\(m)", fire: fire, title: o.title,
                                      body: body(start: o.start, allDay: false, minutes: m)))
                }
            }
        }
        
        let upcoming = items.filter { $0.fire > now && $0.fire < horizon }
            .sorted { $0.fire < $1.fire }
            .prefix(maxPending)
        
        var records: [ReminderRecord] = []
        for item in upcoming {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default

            let interval = item.fire.timeIntervalSinceNow
            guard interval > 1 else { continue }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)

            records.append(ReminderRecord(id: item.id, title: item.title, body: item.body, fire: item.fire))
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
        ReminderLog.shared.replaceUpcoming(with: records)
        
        // Add these two lines here, still inside rebuild()
        let queued = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
        print("Reminders scheduled:", queued.count)
    }
    
    private func fireDate(start: Date, allDay: Bool, minutes: Int) -> Date {
        let cal = EventSeries.calendar
        guard allDay else { return start.addingTimeInterval(-Double(minutes) * 60) }
        let day = cal.startOfDay(for: start)
        if minutes >= 1440 { return day.addingTimeInterval(-6 * 3600) }   // 6 PM the day before
        return day.addingTimeInterval(8 * 3600)                            // 8 AM that day
    }
    
    private func body(start: Date, allDay: Bool, minutes: Int) -> String {
        if allDay { return minutes >= 1440 ? "Tomorrow, all day" : "Today, all day" }
        let f = DateFormatter()
        f.timeStyle = .short
        f.timeZone = EventSeries.calendar.timeZone
        return (minutes >= 1440 ? "Tomorrow at " : "Today at ") + f.string(from: start)
    }
}
