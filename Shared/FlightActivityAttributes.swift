import ActivityKit
import Foundation

/// Live Activity verisi App Group kullanmadan, ActivityKit üzerinden taşınır.
/// Bu sayede ücretsiz Apple ID + Sideloadly kurulumuna daha uygundur.
struct FlightActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: String
        var gate: String
        var terminal: String
        var progress: Double // 0...1
        var detail: String
        var updatedAt: Date
    }

    var flightNumber: String
    var origin: String
    var destination: String
    var departureText: String
    var arrivalText: String
}
