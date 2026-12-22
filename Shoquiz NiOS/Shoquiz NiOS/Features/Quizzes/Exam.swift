//
//  Exam.swift
//  Exam
//
//  Created by kat on 8/20/26.
//


import Foundation
import UserNotifications
import EventKit
import Combine

struct Exam: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var examDate: Date
    var quizFileName: String?      // matches file.lastPathComponent
    var notificationHour: Int
    var notificationMinute: Int
    var remindersEnabled: Bool
    var addedToCalendar: Bool
    var calendarEventID: String? = nil
}

@MainActor
final class ExamPlannerViewModel: ObservableObject {

    @Published var exams: [Exam] = []

    private let storageKey = "shoquizPlannerExams"
    private let eventStore = EKEventStore()

    init() {
        load()
    }

    func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Exam].self, from: data)
        else { return }
        exams = decoded.sorted { $0.examDate < $1.examDate }
    }

    func save() {
        exams.sort { $0.examDate < $1.examDate }
        if let data = try? JSONEncoder().encode(exams) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func addExam(_ exam: Exam, addToCalendar: Bool) {
        var newExam = exam

        exams.append(newExam)
        save()

        if newExam.remindersEnabled {
            scheduleNotifications(for: newExam)
        }

        if addToCalendar {
            requestCalendarAccess { [weak self] granted in
                guard granted else { return }
                self?.addToCalendar(&newExam)
            }
        }
    }

    func deleteExam(_ exam: Exam) {
        cancelNotifications(for: exam)
        removeFromCalendar(exam)
        exams.removeAll { $0.id == exam.id }
        save()
    }

    func updateExam(_ exam: Exam) {
        guard let index = exams.firstIndex(where: { $0.id == exam.id }) else { return }
        let previousExam = exams[index]
        var updatedExam = exam
        if !updatedExam.addedToCalendar {
            updatedExam.calendarEventID = nil
        }

        exams[index] = updatedExam
        save()

        cancelNotifications(for: previousExam)
        if updatedExam.remindersEnabled {
            scheduleNotifications(for: updatedExam)
        }

        if !updatedExam.addedToCalendar {
            if previousExam.calendarEventID != nil {
                removeFromCalendar(previousExam)
            }
            return
        }

        if let eventID = previousExam.calendarEventID,
           let event = eventStore.event(withIdentifier: eventID) {
            event.title = updatedExam.title
            event.startDate = updatedExam.examDate
            event.endDate = updatedExam.examDate.addingTimeInterval(3600)
            event.notes = "Added from Shoquiz"
            do {
                try eventStore.save(event, span: .thisEvent)
            } catch {
                print("Calendar update failed:", error)
            }
        } else {
            requestCalendarAccess { [weak self] granted in
                guard granted, let self = self else { return }
                var examToAdd = updatedExam
                self.addToCalendar(&examToAdd)
            }
        }
    }

    // MARK: - Notifications

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { _, _ in }
    }

    func scheduleNotifications(for exam: Exam) {
        cancelNotifications(for: exam)

        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current

        var day = calendar.startOfDay(for: Date())
        let lastDay = calendar.startOfDay(for: exam.examDate)

        var dayIndex = 0

        while day <= lastDay && dayIndex < 90 {

            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = exam.notificationHour
            components.minute = exam.notificationMinute

            if let fireDate = calendar.date(from: components), fireDate > Date() {

                let content = UNMutableNotificationContent()
                content.title = "Study for \(exam.title)"

                let daysLeft = calendar.dateComponents([.day], from: day, to: lastDay).day ?? 0
                content.body = daysLeft == 0
                    ? "Exam is today!"
                    : "\(daysLeft) day\(daysLeft == 1 ? "" : "s") until your exam."
                content.sound = .default
                content.userInfo = [
                    "examID": exam.id.uuidString,
                    "quizFileName": exam.quizFileName ?? ""
                ]

                let trigger = UNCalendarNotificationTrigger(
                    dateMatching: calendar.dateComponents(
                        [.year, .month, .day, .hour, .minute],
                        from: fireDate
                    ),
                    repeats: false
                )

                let identifier = "exam-\(exam.id.uuidString)-\(dayIndex)"

                let request = UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: trigger
                )

                center.add(request)
            }

            day = calendar.date(byAdding: .day, value: 1, to: day) ?? lastDay.addingTimeInterval(1)
            dayIndex += 1
        }
    }

    func cancelNotifications(for exam: Exam) {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let ids = requests
                .map(\.identifier)
                .filter { $0.hasPrefix("exam-\(exam.id.uuidString)-") }

            UNUserNotificationCenter.current()
                .removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    // MARK: - Calendar

    func requestCalendarAccess(completion: @escaping (Bool) -> Void) {
        eventStore.requestAccess(to: .event) { granted, _ in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }

    private func addToCalendar(_ exam: inout Exam) {
        let event = EKEvent(eventStore: eventStore)
        event.title = exam.title
        event.startDate = exam.examDate
        event.endDate = exam.examDate.addingTimeInterval(3600)
        event.calendar = eventStore.defaultCalendarForNewEvents
        event.notes = "Added from Shoquiz"

        do {
            try eventStore.save(event, span: .thisEvent)
            exam.calendarEventID = event.eventIdentifier

            if let index = exams.firstIndex(where: { $0.id == exam.id }) {
                exams[index] = exam
                save()
            }
        } catch {
            print("Calendar save failed:", error)
        }
    }

    private func removeFromCalendar(_ exam: Exam) {
        guard let eventID = exam.calendarEventID,
              let event = eventStore.event(withIdentifier: eventID)
        else { return }

        try? eventStore.remove(event, span: .thisEvent)
    }
}

// MARK: - Notification tap handling

final class ShoquizNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ShoquizNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo

        if let fileName = userInfo["quizFileName"] as? String, !fileName.isEmpty {
            NotificationCenter.default.post(
                name: .shoquizOpenFile,
                object: nil,
                userInfo: ["fileName": fileName]
            )
        }

        completionHandler()
    }
}
