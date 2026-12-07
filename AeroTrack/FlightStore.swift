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

    func add(_ flight: FlightRecord) {
        flights.append(flight)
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

    /// Kullanıcının kendi ücretsiz AviationStack anahtarı varsa kapı/terminal/gecikme
    /// bilgilerini dener. Anahtar yoksa sessizce atlanır; sahte veri yazılmaz.
    func refreshGateInfo(for flight: FlightRecord) async {
        let key = UserDefaults.standard.string(forKey: "aerotrack.aviationStackKey") ?? ""
        guard !key.isEmpty else { return }
        do {
            if let info = try await AviationStackService.fetch(flightIATA: flight.flightNumber, apiKey: key) {
                var updated = flight
                if !info.departureGate.isEmpty { updated.gate = info.departureGate }
                if !info.departureTerminal.isEmpty { updated.terminal = info.departureTerminal }
                if !info.arrivalGate.isEmpty { updated.arrivalGate = info.arrivalGate }
                if !info.arrivalTerminal.isEmpty { updated.arrivalTerminal = info.arrivalTerminal }
                if !info.baggage.isEmpty { updated.baggage = info.baggage }
                if let delay = info.delayMinutes { updated.delayMinutes = delay }
                if let status = info.status { updated.status = status }
                update(updated)
            }
        } catch {
            lastError = "Kapı bilgisi alınamadı: \(error.localizedDescription)"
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
