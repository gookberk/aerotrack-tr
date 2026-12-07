import Foundation

enum ServiceError: LocalizedError {
    case invalidURL
    case notFound(String)
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Geçersiz adres"
        case .notFound(let message): return message
        case .http(let code): return "Sunucu cevabı: \(code)"
        }
    }
}

// MARK: - Ücretsiz ADS-B (anahtar gerekmez)

enum ADSBService {
    /// Sırayla adsb.lol ve airplanes.live denenir. İkisi de topluluk ADS-B ağıdır;
    /// kapsama ve tazelik garanti edilmez, sonuç bulunamazsa hata gösterilir.
    static func fetch(callsign: String) async throws -> LivePosition {
        let clean = callsign.trimmingCharacters(in: .whitespaces).uppercased()
        guard !clean.isEmpty else { throw ServiceError.notFound("Callsign boş") }

        let endpoints: [(name: String, url: String)] = [
            ("adsb.lol", "https://api.adsb.lol/v2/callsign/\(clean)"),
            ("airplanes.live", "https://api.airplanes.live/v2/callsign/\(clean)")
        ]

        var lastError: Error = ServiceError.notFound("Uçak şu an ADS-B ağında görünmüyor")
        for endpoint in endpoints {
            do {
                return try await fetchFrom(urlString: endpoint.url, source: endpoint.name)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    /// OpenSky: ICAO24 (hex) biliniyorsa anonim sorgu. Kredi sınırları vardır.
    static func fetchOpenSky(icao24: String) async throws -> LivePosition {
        let hex = icao24.lowercased()
        guard let url = URL(string: "https://opensky-network.org/api/states/all?icao24=\(hex)") else {
            throw ServiceError.invalidURL
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ServiceError.http(http.statusCode)
        }
        struct OpenSkyResponse: Decodable {
            var states: [[JSONValue]]?
        }
        let decoded = try JSONDecoder().decode(OpenSkyResponse.self, from: data)
        guard let state = decoded.states?.first, state.count > 10,
              let lon = state[5].doubleValue, let lat = state[6].doubleValue else {
            throw ServiceError.notFound("OpenSky'da konum bulunamadı")
        }
        return LivePosition(
            callsign: state[1].stringValue?.trimmingCharacters(in: .whitespaces) ?? hex,
            latitude: lat,
            longitude: lon,
            altitudeFeet: state[7].doubleValue.map { $0 * 3.28084 },
            groundSpeedKnots: state[9].doubleValue.map { $0 * 1.94384 },
            headingDegrees: state[10].doubleValue,
            registration: nil,
            aircraftType: nil,
            source: "OpenSky"
        )
    }

    private static func fetchFrom(urlString: String, source: String) async throws -> LivePosition {
        guard let url = URL(string: urlString) else { throw ServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("AeroTrackTR/1.0 (personal use)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ServiceError.http(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(ADSBResponse.self, from: data)
        guard let aircraft = decoded.ac?.first(where: { $0.lat != nil && $0.lon != nil }),
              let lat = aircraft.lat, let lon = aircraft.lon else {
            throw ServiceError.notFound("Uçak şu an \(source) ağında görünmüyor")
        }
        return LivePosition(
            callsign: (aircraft.flight ?? "").trimmingCharacters(in: .whitespaces),
            latitude: lat,
            longitude: lon,
            altitudeFeet: aircraft.altBaro?.doubleValue,
            groundSpeedKnots: aircraft.gs,
            headingDegrees: aircraft.track,
            registration: aircraft.r,
            aircraftType: aircraft.t,
            source: source
        )
    }

    private struct ADSBResponse: Decodable {
        var ac: [Aircraft]?
        struct Aircraft: Decodable {
            var flight: String?
            var lat: Double?
            var lon: Double?
            var altBaro: FlexibleNumber?
            var gs: Double?
            var track: Double?
            var r: String?
            var t: String?
            enum CodingKeys: String, CodingKey {
                case flight, lat, lon, gs, track, r, t
                case altBaro = "alt_baro"
            }
        }
    }
}

/// alt_baro bazen sayı, bazen "ground" metni olur.
struct FlexibleNumber: Decodable {
    var doubleValue: Double?
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Double.self) {
            doubleValue = value
        } else {
            doubleValue = nil
        }
    }
}

enum JSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else {
            self = .null
        }
    }

    var doubleValue: Double? {
        if case .number(let value) = self { return value }
        return nil
    }
    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }
}

// MARK: - İsteğe bağlı AviationStack (kullanıcının kendi ücretsiz anahtarı)

struct GateInfo {
    var departureGate = ""
    var departureTerminal = ""
    var arrivalGate = ""
    var arrivalTerminal = ""
    var baggage = ""
    var delayMinutes: Int?
    var status: FlightStatus?
}

enum AviationStackService {
    static func fetch(flightIATA: String, apiKey: String) async throws -> GateInfo? {
        let flight = flightIATA.trimmingCharacters(in: .whitespaces).uppercased()
        guard !flight.isEmpty else { return nil }
        var components = URLComponents(string: "https://api.aviationstack.com/v1/flights")
        components?.queryItems = [
            URLQueryItem(name: "access_key", value: apiKey),
            URLQueryItem(name: "flight_iata", value: flight),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = components?.url else { throw ServiceError.invalidURL }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ServiceError.http(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let item = decoded.data?.first else { return nil }
        var info = GateInfo()
        info.departureGate = item.departure?.gate ?? ""
        info.departureTerminal = item.departure?.terminal ?? ""
        info.arrivalGate = item.arrival?.gate ?? ""
        info.arrivalTerminal = item.arrival?.terminal ?? ""
        info.baggage = item.arrival?.baggage ?? ""
        info.delayMinutes = item.departure?.delay
        switch item.flightStatus {
        case "active": info.status = .enRoute
        case "landed": info.status = .landed
        case "cancelled": info.status = .cancelled
        case "scheduled": info.status = .scheduled
        default: break
        }
        return info
    }

    private struct Response: Decodable {
        var data: [Item]?
        struct Item: Decodable {
            var flightStatus: String?
            var departure: Endpoint?
            var arrival: Endpoint?
            enum CodingKeys: String, CodingKey {
                case departure, arrival
                case flightStatus = "flight_status"
            }
        }
        struct Endpoint: Decodable {
            var terminal: String?
            var gate: String?
            var baggage: String?
            var delay: Int?
        }
    }
}
