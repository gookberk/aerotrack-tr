import ActivityKit
import Foundation
import UserNotifications

enum NotificationManager {
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Yerel bildirimler: kalkıştan 3 saat ve 45 dakika önce.
    /// Push sunucusu yok; kapı değişimi gibi anlık olaylar uygulama açılınca görülür.
    static func scheduleReminders(for flight: FlightRecord) {
        let center = UNUserNotificationCenter.current()
        let reminders: [(suffix: String, offset: TimeInterval, title: String)] = [
            ("3h", -3 * 3600, "Uçuşuna 3 saat kaldı"),
            ("45m", -45 * 60, "Boarding yaklaşıyor")
        ]
        for reminder in reminders {
            let fireDate = flight.departure.addingTimeInterval(reminder.offset)
            guard fireDate > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = "\(flight.flightNumber) \(flight.routeText)"
            let gateText = flight.gate.isEmpty ? "" : " Kapı: \(flight.gate)."
            content.body = "\(reminder.title). Kalkış \(flight.departure.shortTime).\(gateText)"
            content.sound = .default
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: "flight-\(flight.id.uuidString)-\(reminder.suffix)",
                content: content,
                trigger: trigger)
            center.add(request)
        }
    }
}

enum LiveActivityManager {
    static func start(for flight: FlightRecord) throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            throw ServiceError.notFound("Live Activities ayarlardan kapalı görünüyor")
        }
        let attributes = FlightActivityAttributes(
            flightNumber: flight.flightNumber,
            origin: flight.origin.uppercased(),
            destination: flight.destination.uppercased(),
            departureText: flight.departure.shortTime,
            arrivalText: flight.arrival.shortTime)
        let state = FlightActivityAttributes.ContentState(
            status: flight.status.rawValue,
            gate: flight.gate,
            terminal: flight.terminal,
            progress: flight.progress,
            detail: detailText(for: flight),
            updatedAt: Date())
        _ = try Activity.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(30 * 60)),
            pushType: nil)
    }

    static func update(for flight: FlightRecord) async {
        let state = FlightActivityAttributes.ContentState(
            status: flight.status.rawValue,
            gate: flight.gate,
            terminal: flight.terminal,
            progress: flight.progress,
            detail: detailText(for: flight),
            updatedAt: Date())
        for activity in Activity<FlightActivityAttributes>.activities
        where activity.attributes.flightNumber == flight.flightNumber {
            await activity.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(30 * 60)))
        }
    }

    static func end(for flight: FlightRecord) async {
        for activity in Activity<FlightActivityAttributes>.activities
        where activity.attributes.flightNumber == flight.flightNumber {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func detailText(for flight: FlightRecord) -> String {
        if flight.predictedDelayMinutes > 0 {
            return "Tahmini gecikme: \(flight.predictedDelayMinutes) dk"
        }
        if flight.departure > Date() {
            let minutes = Int(flight.departure.timeIntervalSinceNow / 60)
            if minutes >= 60 {
                return "Kalkışa \(minutes / 60) sa \(minutes % 60) dk"
            }
            return "Kalkışa \(max(0, minutes)) dk"
        }
        return flight.status.rawValue
    }
}
