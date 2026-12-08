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

// MARK: - Gerçek uçuş arama (Flightradar24 havalimanı programı, anahtarsız)
//
// Rota + gün uçuş listesi, kalkış havalimanının Flightradar24 program
// endpoint'inden alınır (api.flightradar24.com/common/v1/airport.json).
// API anahtarı gerekmez. Cevap ~36 saatlik pencere döndürür; seçilen günün
// başına çapalanır, sayfalar gezilir ve varış + yerel kalkış günü süzülür.
// Veri yoksa boş liste döner; uydurma uçuş üretilmez.

enum FlightSearchService {
    static func flights(origin: String, destination: String, day: Date) async throws -> [FlightRecord] {
        let originCode = origin.uppercased()
        let destinationCode = destination.uppercased()
        let timeZone = AirportCatalog.airport(for: originCode)
            .flatMap { TimeZone(identifier: $0.timeZone) } ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            throw ServiceError.notFound("Tarih hesaplanamadı")
        }

        var results: [FlightRecord] = []
        var seen = Set<String>()
        var page = 1
        var totalPages = 1
        while page <= min(totalPages, 8) {
            let schedule = try await fetchDeparturesPage(
                airport: originCode, anchor: dayStart, page: page)
            totalPages = max(1, schedule.page.total)
            var pageMaxDeparture: Date?
            for item in schedule.data {
                guard let record = makeRecord(
                    from: item.flight, origin: originCode, destination: destinationCode)
                else { continue }
                if pageMaxDeparture == nil || record.departure > pageMaxDeparture! {
                    pageMaxDeparture = record.departure
                }
                guard record.destination == destinationCode,
                      record.departure >= dayStart, record.departure < dayEnd
                else { continue }
                let key = "\(record.flightNumber)|\(Int(record.departure.timeIntervalSince1970))"
                if seen.insert(key).inserted {
                    results.append(record)
                }
            }
            // Sayfalar kalkış saatine göre sıralı; gün bittiyse devam etme.
            if let pageMaxDeparture, pageMaxDeparture >= dayEnd { break }
            if schedule.data.isEmpty { break }
            page += 1
        }
        return results.sorted { $0.departure < $1.departure }
    }

    private static func fetchDeparturesPage(
        airport: String, anchor: Date, page: Int
    ) async throws -> FR24Schedule {
        var components = URLComponents(string: "https://api.flightradar24.com/common/v1/airport.json")
        components?.queryItems = [
            URLQueryItem(name: "code", value: airport),
            URLQueryItem(name: "plugin[]", value: "schedule"),
            URLQueryItem(name: "plugin-setting[schedule][mode]", value: "departures"),
            URLQueryItem(
                name: "plugin-setting[schedule][timestamp]",
                value: String(Int(anchor.timeIntervalSince1970))),
            URLQueryItem(name: "limit", value: "100"),
            URLQueryItem(name: "page", value: String(page))
        ]
        guard let url = components?.url else { throw ServiceError.invalidURL }

        var lastError: Error = ServiceError.notFound("Uçuş programı alınamadı")
        // İki deneme: farklı istemci kimliğiyle. Bazı ağlarda ilk istek
        // bot korumasına takılabiliyor.
        for userAgent in [
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        ] {
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
                request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
                request.setValue("tr-TR,tr;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
                request.setValue("https://www.flightradar24.com", forHTTPHeaderField: "Origin")
                request.setValue(
                    "https://www.flightradar24.com/data/airports/\(airport.lowercased())",
                    forHTTPHeaderField: "Referer")
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    throw ServiceError.http(http.statusCode)
                }
                let decoded = try JSONDecoder().decode(FR24Response.self, from: data)
                guard let departures = decoded.result.response.airport.pluginData.schedule?.departures else {
                    throw ServiceError.notFound("Bu havalimanı için program bulunamadı")
                }
                return departures
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private static func makeRecord(
        from flight: FR24Flight, origin: String, destination: String
    ) -> FlightRecord? {
        guard let number = flight.identification.number?.default,
              !number.trimmingCharacters(in: .whitespaces).isEmpty,
              let departureTS = flight.time.scheduled.departure,
              let arrivalTS = flight.time.scheduled.arrival
        else { return nil }

        var record = FlightRecord()
        record.flightNumber = number.uppercased()
        record.callsign = flight.identification.callsign?.uppercased()
            ?? AirlineCodes.callsign(forFlightNumber: record.flightNumber)
        record.origin = flight.airport.origin?.code?.iata?.uppercased() ?? origin
        guard let destinationCode = flight.airport.destination?.code?.iata?.uppercased() else {
            return nil
        }
        record.destination = destinationCode
        _ = destination
        record.departure = Date(timeIntervalSince1970: TimeInterval(departureTS))
        record.arrival = Date(timeIntervalSince1970: TimeInterval(arrivalTS))
        record.date = record.departure
        record.terminal = flight.airport.origin?.info?.terminal ?? ""
        record.gate = flight.airport.origin?.info?.gate ?? ""
        record.arrivalTerminal = flight.airport.destination?.info?.terminal ?? ""
        record.arrivalGate = flight.airport.destination?.info?.gate ?? ""
        record.baggage = flight.airport.destination?.info?.baggage ?? ""
        record.aircraftType = flight.aircraft?.model?.text ?? flight.aircraft?.model?.code ?? ""
        record.registration = flight.aircraft?.registration ?? ""
        record.airlineName = flight.airline?.name
        record.sourceName = "Flightradar24"

        let estimatedDeparture = flight.time.estimated?.departure ?? flight.time.real?.departure
        let estimatedArrival = flight.time.estimated?.arrival ?? flight.time.real?.arrival
        record.estimatedDeparture = estimatedDeparture.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        record.estimatedArrival = estimatedArrival.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        if let estimatedDeparture, estimatedDeparture > departureTS {
            record.delayMinutes = (estimatedDeparture - departureTS) / 60
        }

        let generic = flight.status?.generic?.status?.text?.lowercased() ?? ""
        record.statusText = StatusText.turkish(generic: generic, raw: flight.status?.text)
        switch generic {
        case "canceled", "cancelled": record.status = .cancelled
        case "landed": record.status = .landed
        case "en-route", "enroute", "airborne": record.status = .enRoute
        case "departed": record.status = .departed
        case "boarding": record.status = .boarding
        default:
            record.status = record.delayMinutes >= 15 ? .delayed : .scheduled
        }
        return record
    }
}

enum StatusText {
    static func turkish(generic: String, raw: String?) -> String {
        switch generic {
        case "scheduled": return "Planlandı"
        case "estimated": return "Tahmini saat"
        case "departed": return "Kalktı"
        case "en-route", "enroute", "airborne": return "Havada"
        case "landed": return "İndi"
        case "canceled", "cancelled": return "İptal"
        case "delayed": return "Gecikti"
        case "boarding": return "Boarding"
        case "diverted": return "Yönlendirildi"
        default:
            if let raw, !raw.isEmpty { return raw }
            return "Planlandı"
        }
    }
}

/// IATA uçuş numarasından ADS-B (ICAO) callsign türetme.
/// Flightradar24 callsign vermezse canlı konum sorgusu için kullanılır.
enum AirlineCodes {
    private static let icaoByIATA: [String: String] = [
        "VF": "TKJ", "TK": "THY", "PC": "PGT", "XQ": "SXS", "LH": "DLH",
        "EW": "EWG", "DE": "CFG", "BA": "BAW", "AF": "AFR", "KL": "KLM",
        "LX": "SWR", "OS": "AUA", "SN": "BEL", "IB": "IBE", "VY": "VLG",
        "FR": "RYR", "U2": "EZY", "W6": "WZZ", "A3": "AEE", "QR": "QTR",
        "EK": "UAE", "EY": "ETD", "SV": "SVA", "MS": "MSR", "RJ": "RJA",
        "LO": "LOT", "OK": "CSA", "SK": "SAS", "AY": "FIN", "BT": "BTI",
        "SU": "AFL", "HY": "UZB", "KC": "KZR", "J2": "AHY", "PS": "AUI",
        "UA": "UAL", "AA": "AAL", "DL": "DAL", "AC": "ACA"
    ]

    static func callsign(forFlightNumber flightNumber: String) -> String {
        let clean = flightNumber.uppercased().replacingOccurrences(of: " ", with: "")
        guard clean.count > 2 else { return clean }
        let prefix = String(clean.prefix(2))
        let digits = String(clean.dropFirst(2))
        if let icao = icaoByIATA[prefix] {
            return icao + digits
        }
        return clean
    }
}

// MARK: - Flightradar24 cevap modeli (yalnızca kullanılan alanlar)

private struct FR24Response: Decodable {
    var result: ResultBody
    struct ResultBody: Decodable {
        var response: ResponseBody
    }
    struct ResponseBody: Decodable {
        var airport: AirportBody
    }
    struct AirportBody: Decodable {
        var pluginData: PluginData
    }
    struct PluginData: Decodable {
        var schedule: ScheduleBody?
    }
    struct ScheduleBody: Decodable {
        var departures: FR24Schedule?
    }
}

private struct FR24Schedule: Decodable {
    var page: PageInfo
    var data: [Item]
    struct PageInfo: Decodable {
        var current: Int
        var total: Int
    }
    struct Item: Decodable {
        var flight: FR24Flight
    }
}

private struct FR24Flight: Decodable {
    var identification: Identification
    var status: Status?
    var aircraft: Aircraft?
    var airline: Airline?
    var airport: Airports
    var time: Times

    struct Identification: Decodable {
        var number: Number?
        var callsign: String?
        struct Number: Decodable {
            var `default`: String?
        }
    }
    struct Status: Decodable {
        var text: String?
        var generic: Generic?
        struct Generic: Decodable {
            var status: GenericStatus?
            struct GenericStatus: Decodable {
                var text: String?
            }
        }
    }
    struct Aircraft: Decodable {
        var model: Model?
        var registration: String?
        struct Model: Decodable {
            var code: String?
            var text: String?
        }
    }
    struct Airline: Decodable {
        var name: String?
    }
    struct Airports: Decodable {
        var origin: Endpoint?
        var destination: Endpoint?
        struct Endpoint: Decodable {
            var code: Code?
            var info: Info?
            struct Code: Decodable {
                var iata: String?
            }
            struct Info: Decodable {
                var terminal: String?
                var baggage: String?
                var gate: String?
            }
        }
    }
    struct Times: Decodable {
        var scheduled: Moment
        var real: Moment?
        var estimated: Moment?
        struct Moment: Decodable {
            var departure: Int?
            var arrival: Int?
        }
    }
}
