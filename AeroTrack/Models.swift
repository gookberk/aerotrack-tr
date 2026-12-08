import CoreLocation
import Foundation

enum FlightStatus: String, Codable, CaseIterable {
    case scheduled = "Planlandı"
    case boarding = "Boarding"
    case departed = "Kalktı"
    case enRoute = "Havada"
    case landed = "İndi"
    case delayed = "Gecikti"
    case cancelled = "İptal"
    case unknown = "Bilinmiyor"
}

struct FlightRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var flightNumber: String = ""          // Örn. TK1587
    var callsign: String = ""              // ADS-B callsign, örn. THY1587 (boşsa uçuş no kullanılır)
    var date: Date = Date()
    var origin: String = ""                // IATA, örn. IST
    var destination: String = ""           // IATA, örn. FRA
    var departure: Date = Date()
    var arrival: Date = Date().addingTimeInterval(3 * 3600)
    var terminal: String = ""
    var gate: String = ""
    var arrivalTerminal: String = ""
    var arrivalGate: String = ""
    var baggage: String = ""
    var seat: String = ""
    var pnrNote: String = ""
    var inboundFlightNumber: String = ""   // Gelen uçak / önceki bacak
    var inboundArrival: Date? = nil
    var delayMinutes: Int = 0
    var status: FlightStatus = .scheduled
    var aircraftType: String = ""
    var registration: String = ""
    var notes: String = ""
    var isFavorite: Bool = false
    // Gerçek uçuş kaynağından gelen ek alanlar (eski kayıtlarla uyum için opsiyonel)
    var airlineName: String?
    var statusText: String?
    var estimatedDeparture: Date?
    var estimatedArrival: Date?
    var sourceName: String?

    var routeText: String {
        let o = origin.isEmpty ? "—" : origin.uppercased()
        let d = destination.isEmpty ? "—" : destination.uppercased()
        return "\(o) → \(d)"
    }

    var effectiveCallsign: String {
        let c = callsign.trimmingCharacters(in: .whitespaces).uppercased()
        if !c.isEmpty { return c }
        return flightNumber.trimmingCharacters(in: .whitespaces).uppercased()
    }

    /// Basit, şeffaf gecikme tahmini: kayıtlı gecikme + gelen uçak geç geliyorsa
    /// dönüş süresi (45 dk) altına düşen tampon kadar ek risk.
    var predictedDelayMinutes: Int {
        var prediction = max(0, delayMinutes)
        if let inboundArrival {
            let turnaroundMinutes = departure.timeIntervalSince(inboundArrival) / 60
            if turnaroundMinutes < 45 {
                prediction = max(prediction, Int(45 - turnaroundMinutes))
            }
        }
        return prediction
    }

    var progress: Double {
        let total = arrival.timeIntervalSince(departure)
        guard total > 0 else { return 0 }
        return min(1, max(0, Date().timeIntervalSince(departure) / total))
    }
}

struct LivePosition: Codable, Hashable {
    var callsign: String
    var latitude: Double
    var longitude: Double
    var altitudeFeet: Double?
    var groundSpeedKnots: Double?
    var headingDegrees: Double?
    var registration: String?
    var aircraftType: String?
    var source: String
    var fetchedAt: Date = Date()

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct Airport: Identifiable, Codable, Hashable {
    var code: String
    var name: String
    var city: String
    var country: String
    var latitude: Double
    var longitude: Double
    var timeZone: String

    var id: String { code }
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var displayName: String { "\(code) · \(city)" }
}

enum AirportCatalog {
    /// Gömülü çevrimdışı liste: airportsdata açık veri kümesinden üretilen airports.json.
    /// Kaynak ve lisans notu README'dedir. Varsayılan rota ESB -> STR'dir.
    static let defaultOrigin = "ESB"
    static let defaultDestination = "STR"

    static let all: [Airport] = {
        guard let url = Bundle.main.url(forResource: "airports", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Airport].self, from: data) else {
            return fallback
        }
        return decoded
    }()

    private static let byCode: [String: Airport] = {
        Dictionary(all.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    static func airport(for code: String) -> Airport? {
        byCode[code.trimmingCharacters(in: .whitespaces).uppercased()]
    }

    static func coordinate(for code: String) -> CLLocationCoordinate2D? {
        airport(for: code)?.coordinate
    }

    static func search(_ query: String) -> [Airport] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else {
            // Önce varsayılanlar ve sık kullanılanlar
            let preferred = ["ESB", "STR", "IST", "SAW", "FRA", "MUC", "BER", "ADB", "AYT"]
            let head = preferred.compactMap { airport(for: $0) }
            return head + all.filter { !preferred.contains($0.code) }.prefix(200)
        }
        return all.filter {
            $0.code.lowercased().contains(q)
                || $0.city.lowercased().contains(q)
                || $0.name.lowercased().contains(q)
                || $0.country.lowercased() == q
        }
        .sorted { a, b in
            let aExact = a.code.lowercased() == q
            let bExact = b.code.lowercased() == q
            if aExact != bExact { return aExact }
            return a.city < b.city
        }
        .prefix(300)
        .map { $0 }
    }

    static func distanceKm(from origin: String, to destination: String) -> Double? {
        guard let a = coordinate(for: origin), let b = coordinate(for: destination) else { return nil }
        let la = CLLocation(latitude: a.latitude, longitude: a.longitude)
        let lb = CLLocation(latitude: b.latitude, longitude: b.longitude)
        return la.distance(from: lb) / 1000
    }

    private static let fallback: [Airport] = [
        Airport(code: "ESB", name: "Esenboğa International Airport", city: "Ankara", country: "TR",
                latitude: 40.1281, longitude: 32.9951, timeZone: "Europe/Istanbul"),
        Airport(code: "STR", name: "Stuttgart Airport", city: "Stuttgart", country: "DE",
                latitude: 48.6899, longitude: 9.22196, timeZone: "Europe/Berlin"),
        Airport(code: "IST", name: "Istanbul Airport", city: "Istanbul", country: "TR",
                latitude: 41.2753, longitude: 28.7519, timeZone: "Europe/Istanbul"),
        Airport(code: "FRA", name: "Frankfurt Airport", city: "Frankfurt", country: "DE",
                latitude: 50.0379, longitude: 8.5622, timeZone: "Europe/Berlin")
    ]
}

extension Date {
    var shortTime: String {
        formatted(date: .omitted, time: .shortened)
    }
    var shortDateTime: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}
