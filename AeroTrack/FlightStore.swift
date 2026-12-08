import Foundation

@MainActor
final class FlightStore: ObservableObject {
    @Published var flights: [FlightRecord] = [] {
        didSet { save() }
    }
    @Published var livePositions: [UUID: LivePosition] = [:]
    @Published var lastError: String?

    private let storageKey = "aerotrack.flights.v1"
    private var isLoading = false

    init() {
        load()
    }

    var upcoming: [FlightRecord] {
        flights.filter { $0.arrival >= Date().addingTimeInterval(-6 * 3600) }
            .sorted { $0.departure < $1.departure }
    }

    var past: [FlightRecord] {
        flights.filter { $0.arrival < Date().addingTimeInterval(-6 * 3600) }
            .sorted { $0.departure > $1.departure }
    }

    /// Yalnızca gerçek uçuş kaynağından gelen uçuşlar takip edilir.
    /// Aynı uçuş iki kez eklenmez; mevcut kayıt güncellenir.
    func add(_ flight: FlightRecord) {
        if let index = flights.firstIndex(where: { isSameFlight($0, flight) }) {
            var updated = flight
            updated.id = flights[index].id
            updated.isFavorite = flights[index].isFavorite
            flights[index] = updated
        } else {
            flights.append(flight)
        }
    }

    func isTracked(_ flight: FlightRecord) -> Bool {
        flights.contains { isSameFlight($0, flight) }
    }

    func remove(_ flight: FlightRecord) {
        flights.removeAll { isSameFlight($0, flight) }
    }

    private func isSameFlight(_ a: FlightRecord, _ b: FlightRecord) -> Bool {
        a.flightNumber.uppercased() == b.flightNumber.uppercased()
            && abs(a.departure.timeIntervalSince(b.departure)) < 60
    }

    func update(_ flight: FlightRecord) {
        guard let index = flights.firstIndex(where: { $0.id == flight.id }) else { return }
        flights[index] = flight
    }

    func delete(at offsets: IndexSet, from list: [FlightRecord]) {
        let ids = offsets.map { list[$0].id }
        flights.removeAll { ids.contains($0.id) }
    }

    func refreshLivePosition(for flight: FlightRecord) async {
        do {
            let position = try await ADSBService.fetch(callsign: flight.effectiveCallsign)
            livePositions[flight.id] = position
            lastError = nil
        } catch {
            lastError = "Canlı konum alınamadı: \(error.localizedDescription)"
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([FlightRecord].self, from: data) else {
            flights = []
            return
        }
        flights = decoded
    }

    private func save() {
        guard !isLoading else { return }
        if let data = try? JSONEncoder().encode(flights) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
