import Foundation

// MARK: - Ücretsiz hava durumu (Open-Meteo, anahtar gerekmez)

struct AirportWeather: Decodable {
    var temperature: Double
    var windKmh: Double
    var weatherCode: Int

    var summary: String {
        let condition: String
        switch weatherCode {
        case 0: condition = "Açık"
        case 1, 2: condition = "Az bulutlu"
        case 3: condition = "Bulutlu"
        case 45, 48: condition = "Sisli"
        case 51, 53, 55, 61, 63, 65, 80, 81, 82: condition = "Yağmurlu"
        case 71, 73, 75, 77, 85, 86: condition = "Karlı"
        case 95, 96, 99: condition = "Gök gürültülü"
        default: condition = "Kod \(weatherCode)"
        }
        return "\(condition), \(Int(temperature.rounded()))°C, rüzgâr \(Int(windKmh.rounded())) km/sa"
    }
}

enum WeatherService {
    static func fetch(airportCode: String) async throws -> AirportWeather {
        guard let coordinate = AirportCatalog.coordinate(for: airportCode) else {
            throw ServiceError.notFound("Bu havalimanı için koordinat yok")
        }
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,wind_speed_10m")
        ]
        guard let url = components?.url else { throw ServiceError.invalidURL }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ServiceError.http(http.statusCode)
        }
        struct Response: Decodable {
            struct Current: Decodable {
                var temperature2m: Double
                var weatherCode: Int
                var windSpeed10m: Double
                enum CodingKeys: String, CodingKey {
                    case temperature2m = "temperature_2m"
                    case weatherCode = "weather_code"
                    case windSpeed10m = "wind_speed_10m"
                }
            }
            var current: Current
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return AirportWeather(
            temperature: decoded.current.temperature2m,
            windKmh: decoded.current.windSpeed10m,
            weatherCode: decoded.current.weatherCode)
    }
}

// MARK: - Birim dönüşümleri

enum Units {
    static func speedText(knots: Double?, metric: Bool) -> String {
        guard let knots else { return "—" }
        if metric {
            return "\(Int((knots * 1.852).rounded())) km/sa"
        }
        return "\(Int(knots.rounded())) kt"
    }

    static func altitudeText(feet: Double?, metric: Bool) -> String {
        guard let feet else { return "—" }
        if metric {
            return "\(Int((feet * 0.3048).rounded())) m"
        }
        return "\(Int(feet.rounded())) ft"
    }

    static func distanceText(km: Double?, metric: Bool) -> String {
        guard let km else { return "—" }
        if metric {
            return "\(Int(km.rounded())) km"
        }
        return "\(Int((km * 0.621371).rounded())) mi"
    }
}

extension FlightRecord {
    var shareText: String {
        var lines = [
            "✈️ \(flightNumber) \(routeText)",
            "Kalkış: \(departure.shortDateTime)",
            "Varış: \(arrival.shortDateTime)",
            "Durum: \(status.rawValue)"
        ]
        if !terminal.isEmpty || !gate.isEmpty {
            lines.append("Terminal/Kapı: \(terminal.isEmpty ? "—" : terminal) / \(gate.isEmpty ? "—" : gate)")
        }
        if predictedDelayMinutes > 0 {
            lines.append("Tahmini gecikme: \(predictedDelayMinutes) dk")
        }
        lines.append("AeroTrack TR ile takip ediliyor")
        return lines.joined(separator: "\n")
    }

    var countdownText: String {
        let interval = departure.timeIntervalSinceNow
        if interval <= 0 {
            return arrival > Date() ? "Uçuş sürüyor" : "Tamamlandı"
        }
        let totalMinutes = Int(interval / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 { return "\(days) gün \(hours) sa kaldı" }
        if hours > 0 { return "\(hours) sa \(minutes) dk kaldı" }
        return "\(minutes) dk kaldı"
    }
}
