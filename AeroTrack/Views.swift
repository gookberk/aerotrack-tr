import MapKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: FlightStore
    @State private var showingAdd = false
    @State private var searchText = ""
    @AppStorage("aerotrack.searchHistory") private var searchHistoryRaw = ""

    private var filteredUpcoming: [FlightRecord] {
        filter(store.upcoming)
    }
    private var filteredPast: [FlightRecord] {
        filter(store.past)
    }
    private func filter(_ flights: [FlightRecord]) -> [FlightRecord] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return flights }
        return flights.filter {
            $0.flightNumber.lowercased().contains(q)
                || $0.origin.lowercased().contains(q)
                || $0.destination.lowercased().contains(q)
        }
    }

    var body: some View {
        TabView {
            NavigationStack {
                ZStack {
                    AppBackground()
                    List {
                        if let error = store.lastError {
                            Section {
                                Label(error, systemImage: "exclamationmark.triangle")
                                    .font(.footnote)
                                    .foregroundStyle(.orange)
                            }
                        }
                        if filteredUpcoming.isEmpty && filteredPast.isEmpty {
                            Section {
                                ContentUnavailableView(
                                    "Henüz uçuş yok",
                                    systemImage: "airplane",
                                    description: Text("Sağ üstten uçuş ekle. Varsayılan rota ESB → STR hazır gelir."))
                            }
                        }
                        if !filteredUpcoming.filter({ $0.isFavorite }).isEmpty {
                            Section("Favoriler") {
                                ForEach(filteredUpcoming.filter { $0.isFavorite }) { flight in
                                    FlightRow(flight: flight)
                                }
                            }
                        }
                        if !filteredUpcoming.isEmpty {
                            Section("Yaklaşan uçuşlar") {
                                ForEach(filteredUpcoming) { flight in
                                    FlightRow(flight: flight)
                                }
                                .onDelete { store.delete(at: $0, from: filteredUpcoming) }
                            }
                        }
                        if !filteredPast.isEmpty {
                            Section("Geçmiş uçuşlar") {
                                ForEach(filteredPast) { flight in
                                    FlightRow(flight: flight)
                                }
                                .onDelete { store.delete(at: $0, from: filteredPast) }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
                .navigationTitle("AeroTrack TR")
                .searchable(text: $searchText, prompt: "Uçuş no veya havalimanı ara")
                .onSubmit(of: .search) { rememberSearch() }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingAdd = true
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .accessibilityLabel("Uçuş ekle")
                    }
                }
                .sheet(isPresented: $showingAdd) {
                    FlightFormView(flight: defaultFlight()) { newFlight in
                        store.add(newFlight)
                        NotificationManager.scheduleReminders(for: newFlight)
                    }
                }
            }
            .tabItem { Label("Uçuşlar", systemImage: "airplane") }

            StatsView()
                .tabItem { Label("Özet", systemImage: "chart.bar.fill") }

            SettingsView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
        }
        .tint(.cyan)
    }

    private func defaultFlight() -> FlightRecord {
        var flight = FlightRecord()
        flight.origin = AirportCatalog.defaultOrigin
        flight.destination = AirportCatalog.defaultDestination
        flight.departure = Date().addingTimeInterval(24 * 3600)
        flight.arrival = flight.departure.addingTimeInterval(3.5 * 3600)
        flight.date = flight.departure
        return flight
    }

    private func rememberSearch() {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        var history = searchHistoryRaw.split(separator: "|").map(String.init)
        history.removeAll { $0.lowercased() == q.lowercased() }
        history.insert(q, at: 0)
        searchHistoryRaw = history.prefix(10).joined(separator: "|")
    }
}

struct AppBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.02, green: 0.05, blue: 0.12), Color(red: 0.05, green: 0.10, blue: 0.22), .black],
            startPoint: .topLeading,
            endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}

struct FlightRow: View {
    @EnvironmentObject private var store: FlightStore
    var flight: FlightRecord

    var body: some View {
        NavigationLink {
            FlightDetailView(flightID: flight.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(flight.flightNumber.isEmpty ? "Uçuş" : flight.flightNumber)
                        .font(.headline)
                    if flight.isFavorite {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                    }
                    Spacer()
                    Text(flight.status.rawValue)
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.cyan.opacity(0.2), in: Capsule())
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        Text(flight.origin).font(.title2.bold())
                        Text(flight.departure.shortTime).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Image(systemName: "airplane").foregroundStyle(.cyan)
                        Text(flight.countdownText).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(flight.destination).font(.title2.bold())
                        Text(flight.arrival.shortTime).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 12) {
                    Text(flight.departure.formatted(date: .abbreviated, time: .omitted))
                    if !flight.gate.isEmpty { Label("Kapı \(flight.gate)", systemImage: "door.left.hand.open") }
                    if !flight.terminal.isEmpty { Label("Terminal \(flight.terminal)", systemImage: "building.2") }
                    if flight.predictedDelayMinutes > 0 {
                        Label("+\(flight.predictedDelayMinutes) dk", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                ProgressView(value: flight.progress)
                    .tint(.cyan)
            }
            .padding(.vertical, 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(flight.flightNumber) \(flight.routeText), \(flight.countdownText)")
        .swipeActions {
            Button {
                var updated = flight
                updated.isFavorite.toggle()
                store.update(updated)
            } label: {
                Label("Favori", systemImage: flight.isFavorite ? "star.slash" : "star")
            }
            .tint(.yellow)
        }
    }
}

struct FlightDetailView: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("aerotrack.metricUnits") private var metricUnits = true
    var flightID: UUID
    @State private var showingEdit = false
    @State private var isRefreshing = false
    @State private var originWeather: String?
    @State private var destinationWeather: String?
    @State private var message: String?

    private var flight: FlightRecord? {
        store.flights.first { $0.id == flightID }
    }

    var body: some View {
        ZStack {
            AppBackground()
            if let flight {
                ScrollView {
                    VStack(spacing: 16) {
                        headerCard(flight)
                        mapCard(flight)
                        liveCard(flight)
                        detailsCard(flight)
                        connectionCard(flight)
                        weatherCard(flight)
                        actionsCard(flight)
                        if let message {
                            Text(message).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                }
            } else {
                ContentUnavailableView("Uçuş bulunamadı", systemImage: "airplane")
            }
        }
        .navigationTitle(flight?.flightNumber ?? "Uçuş")
        .toolbar {
            if let flight {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: flight.shareText) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Uçuşu paylaş")
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Düzenle") { showingEdit = true }
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            if let flight {
                FlightFormView(flight: flight) { updated in
                    store.update(updated)
                    NotificationManager.scheduleReminders(for: updated)
                }
            }
        }
        .task {
            await loadWeather()
        }
    }

    private func headerCard(_ flight: FlightRecord) -> some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text(flight.origin).font(.largeTitle.bold())
                    Text(AirportCatalog.airport(for: flight.origin)?.city ?? "")
                        .foregroundStyle(.secondary)
                    Text(flight.departure.shortDateTime).font(.headline)
                }
                Spacer()
                Image(systemName: "airplane").font(.title).foregroundStyle(.cyan)
                Spacer()
                VStack(alignment: .trailing) {
                    Text(flight.destination).font(.largeTitle.bold())
                    Text(AirportCatalog.airport(for: flight.destination)?.city ?? "")
                        .foregroundStyle(.secondary)
                    Text(flight.arrival.shortDateTime).font(.headline)
                }
            }
            ProgressView(value: flight.progress).tint(.cyan)
            HStack {
                Text(flight.countdownText)
                Spacer()
                Text(flight.status.rawValue).bold()
            }
            .font(.subheadline)
        }
        .cardStyle()
    }

    @ViewBuilder
    private func mapCard(_ flight: FlightRecord) -> some View {
        let origin = AirportCatalog.coordinate(for: flight.origin)
        let destination = AirportCatalog.coordinate(for: flight.destination)
        let live = store.livePositions[flight.id]
        VStack(alignment: .leading, spacing: 8) {
            Text("Harita").font(.headline)
            if origin == nil && destination == nil && live == nil {
                Text("Bu havalimanları için koordinat bulunamadı; harita gösterilemiyor.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Map(initialPosition: .automatic) {
                    if let origin {
                        Marker(flight.origin, systemImage: "airplane.departure", coordinate: origin)
                    }
                    if let destination {
                        Marker(flight.destination, systemImage: "airplane.arrival", coordinate: destination)
                    }
                    if let origin, let destination {
                        MapPolyline(coordinates: [origin, destination])
                            .stroke(.cyan, lineWidth: 3)
                    }
                    if let live {
                        Marker("Uçak", systemImage: "airplane", coordinate: live.coordinate)
                            .tint(.orange)
                    }
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            if let distance = AirportCatalog.distanceKm(from: flight.origin, to: flight.destination) {
                Text("Mesafe: \(Units.distanceText(km: distance, metric: metricUnits))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private func liveCard(_ flight: FlightRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Canlı uçak konumu").font(.headline)
                Spacer()
                Button {
                    Task { await refresh(flight) }
                } label: {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Label("Yenile", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(isRefreshing)
            }
            if let live = store.livePositions[flight.id] {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow { Text("Kaynak"); Text(live.source) }
                    GridRow { Text("Konum"); Text(String(format: "%.3f, %.3f", live.latitude, live.longitude)) }
                    GridRow { Text("Hız"); Text(Units.speedText(knots: live.groundSpeedKnots, metric: metricUnits)) }
                    GridRow { Text("İrtifa"); Text(Units.altitudeText(feet: live.altitudeFeet, metric: metricUnits)) }
                    GridRow {
                        Text("Heading")
                        Text(live.headingDegrees.map { "\(Int($0.rounded()))°" } ?? "—")
                    }
                    if let registration = live.registration, !registration.isEmpty {
                        GridRow { Text("Tescil"); Text(registration) }
                    }
                    if let type = live.aircraftType, !type.isEmpty {
                        GridRow { Text("Tip"); Text(type) }
                    }
                    GridRow { Text("Güncelleme"); Text(live.fetchedAt.shortTime) }
                }
                .font(.subheadline)
            } else {
                Text("Henüz canlı konum yok. Uçak havadayken Yenile'ye bas; ücretsiz ADS-B ağlarında görünürse burada çıkar. Veri yoksa sahte konum gösterilmez.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private func detailsCard(_ flight: FlightRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Detaylar").font(.headline)
            detailRow("Terminal / Kapı", value: "\(flight.terminal.isEmpty ? "—" : flight.terminal) / \(flight.gate.isEmpty ? "—" : flight.gate)")
            detailRow("Varış terminal / kapı", value: "\(flight.arrivalTerminal.isEmpty ? "—" : flight.arrivalTerminal) / \(flight.arrivalGate.isEmpty ? "—" : flight.arrivalGate)")
            detailRow("Bagaj bandı", value: flight.baggage.isEmpty ? "—" : flight.baggage)
            detailRow("Koltuk", value: flight.seat.isEmpty ? "—" : flight.seat)
            detailRow("PNR notu", value: flight.pnrNote.isEmpty ? "—" : flight.pnrNote)
            detailRow("Gelen uçak", value: flight.inboundFlightNumber.isEmpty ? "—" : flight.inboundFlightNumber)
            detailRow("Kayıtlı gecikme", value: "\(flight.delayMinutes) dk")
            detailRow("Tahmini gecikme", value: "\(flight.predictedDelayMinutes) dk")
            if !flight.aircraftType.isEmpty { detailRow("Uçak tipi", value: flight.aircraftType) }
            if !flight.registration.isEmpty { detailRow("Tescil", value: flight.registration) }
            if !flight.notes.isEmpty { detailRow("Not", value: flight.notes) }
            Text("Kapı/terminal bilgisi ücretsiz kaynaklarda her zaman bulunmayabilir. Ayarlar'dan kendi ücretsiz AviationStack anahtarını girersen uygulama denemeye çalışır; bilgi gelmezse alan boş kalır.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    @ViewBuilder
    private func connectionCard(_ flight: FlightRecord) -> some View {
        let next = store.flights
            .filter { $0.id != flight.id && $0.departure > flight.arrival && $0.origin == flight.destination }
            .sorted { $0.departure < $1.departure }
            .first
        if let next {
            let minutes = Int(next.departure.timeIntervalSince(flight.arrival) / 60)
            VStack(alignment: .leading, spacing: 6) {
                Label("Aktarma", systemImage: "arrow.triangle.swap").font(.headline)
                Text("Sonraki uçuş \(next.flightNumber) \(next.routeText), aktarma süresi \(minutes) dk.")
                if minutes < 90 {
                    Text("Aktarma dar görünüyor; gecikme olursa risk artar.")
                        .foregroundStyle(.orange)
                } else {
                    Text("Aktarma süresi rahat görünüyor.")
                        .foregroundStyle(.green)
                }
            }
            .font(.subheadline)
            .cardStyle()
        }
    }

    private func weatherCard(_ flight: FlightRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Havalimanı hava durumu").font(.headline)
            detailRow(flight.origin, value: originWeather ?? "Yükleniyor veya veri yok")
            detailRow(flight.destination, value: destinationWeather ?? "Yükleniyor veya veri yok")
            Text("Kaynak: Open-Meteo (ücretsiz, anahtarsız).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .cardStyle()
    }

    private func actionsCard(_ flight: FlightRecord) -> some View {
        VStack(spacing: 10) {
            Button {
                Task {
                    _ = await NotificationManager.requestPermission()
                    NotificationManager.scheduleReminders(for: flight)
                    message = "Hatırlatmalar planlandı."
                }
            } label: {
                Label("Bildirimleri ayarla", systemImage: "bell.badge")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                do {
                    try LiveActivityManager.start(for: flight)
                    message = "Live Activity başlatıldı. Dynamic Island ve kilit ekranında görünecek."
                } catch {
                    message = error.localizedDescription
                }
            } label: {
                Label("Live Activity başlat", systemImage: "waveform.path.ecg")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            HStack {
                Button("Live Activity güncelle") {
                    Task { await LiveActivityManager.update(for: flight) }
                }
                .buttonStyle(.bordered)
                Button("Bitir", role: .destructive) {
                    Task { await LiveActivityManager.end(for: flight) }
                }
                .buttonStyle(.bordered)
            }
        }
        .cardStyle()
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }

    private func refresh(_ flight: FlightRecord) async {
        isRefreshing = true
        await store.refreshLivePosition(for: flight)
        await store.refreshGateInfo(for: flight)
        if let updated = store.flights.first(where: { $0.id == flight.id }) {
            await LiveActivityManager.update(for: updated)
        }
        isRefreshing = false
    }

    private func loadWeather() async {
        guard let flight else { return }
        originWeather = (try? await WeatherService.fetch(airportCode: flight.origin))?.summary
        destinationWeather = (try? await WeatherService.fetch(airportCode: flight.destination))?.summary
    }
}

extension View {
    func cardStyle() -> some View {
        self
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(.white.opacity(0.10), lineWidth: 1))
    }
}

// MARK: - Uçuş formu + havalimanı seçici

struct FlightFormView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FlightRecord
    var onSave: (FlightRecord) -> Void

    init(flight: FlightRecord, onSave: @escaping (FlightRecord) -> Void) {
        _draft = State(initialValue: flight)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Uçuş") {
                    TextField("Uçuş no (örn. TK1587)", text: $draft.flightNumber)
                        .textInputAutocapitalization(.characters)
                    TextField("ADS-B callsign (örn. THY1587, isteğe bağlı)", text: $draft.callsign)
                        .textInputAutocapitalization(.characters)
                    DatePicker("Kalkış", selection: $draft.departure)
                    DatePicker("Varış", selection: $draft.arrival)
                    Picker("Durum", selection: $draft.status) {
                        ForEach(FlightStatus.allCases, id: \.self) { status in
                            Text(status.rawValue).tag(status)
                        }
                    }
                }

                Section("Rota") {
                    NavigationLink {
                        AirportPickerView(title: "Kalkış havalimanı", selection: $draft.origin)
                    } label: {
                        LabeledContent("Kalkış", value: airportLabel(draft.origin))
                    }
                    Button {
                        let origin = draft.origin
                        draft.origin = draft.destination
                        draft.destination = origin
                        let terminal = draft.terminal
                        draft.terminal = draft.arrivalTerminal
                        draft.arrivalTerminal = terminal
                        let gate = draft.gate
                        draft.gate = draft.arrivalGate
                        draft.arrivalGate = gate
                    } label: {
                        Label("Rotayı ters çevir", systemImage: "arrow.up.arrow.down")
                    }
                    NavigationLink {
                        AirportPickerView(title: "Varış havalimanı", selection: $draft.destination)
                    } label: {
                        LabeledContent("Varış", value: airportLabel(draft.destination))
                    }
                }

                Section("Kapı ve koltuk") {
                    TextField("Kalkış terminali", text: $draft.terminal)
                    TextField("Kalkış kapısı", text: $draft.gate)
                    TextField("Varış terminali", text: $draft.arrivalTerminal)
                    TextField("Varış kapısı", text: $draft.arrivalGate)
                    TextField("Bagaj bandı", text: $draft.baggage)
                    TextField("Koltuk", text: $draft.seat)
                    TextField("PNR notu", text: $draft.pnrNote)
                }

                Section("Gelen uçak ve gecikme") {
                    TextField("Gelen uçuş no", text: $draft.inboundFlightNumber)
                        .textInputAutocapitalization(.characters)
                    Stepper("Kayıtlı gecikme: \(draft.delayMinutes) dk", value: $draft.delayMinutes, in: 0...1440, step: 5)
                    TextField("Uçak tipi", text: $draft.aircraftType)
                    TextField("Tescil", text: $draft.registration)
                }

                Section("Diğer") {
                    Toggle("Favori", isOn: $draft.isFavorite)
                    TextField("Not", text: $draft.notes, axis: .vertical)
                }
            }
            .navigationTitle("Uçuş")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        draft.date = draft.departure
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.flightNumber.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func airportLabel(_ code: String) -> String {
        if let airport = AirportCatalog.airport(for: code) {
            return "\(airport.code) · \(airport.city)"
        }
        return code.isEmpty ? "Seç" : code
    }
}

struct AirportPickerView: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    @Binding var selection: String
    @State private var query = ""

    var body: some View {
        List(AirportCatalog.search(query)) { airport in
            Button {
                selection = airport.code
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(airport.code) · \(airport.city)")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("\(airport.name) · \(airport.country) · \(airport.timeZone)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if selection == airport.code {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.cyan)
                    }
                }
            }
            .accessibilityLabel("\(airport.code) \(airport.city) \(airport.country)")
        }
        .navigationTitle(title)
        .searchable(text: $query, prompt: "Kod, şehir, ülke veya havalimanı ara")
    }
}

// MARK: - Özet / istatistik

struct StatsView: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("aerotrack.metricUnits") private var metricUnits = true

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        let flights = store.flights
                        let airports = Set(flights.flatMap { [$0.origin, $0.destination] }.filter { !$0.isEmpty })
                        let totalKm = flights.compactMap {
                            AirportCatalog.distanceKm(from: $0.origin, to: $0.destination)
                        }.reduce(0, +)
                        let delayed = flights.filter { $0.delayMinutes > 0 }.count

                        statCard("Toplam uçuş", value: "\(flights.count)", icon: "airplane")
                        statCard("Ziyaret edilen havalimanı", value: "\(airports.count)", icon: "mappin.and.ellipse")
                        statCard("Toplam mesafe", value: Units.distanceText(km: totalKm, metric: metricUnits), icon: "point.topleft.down.to.point.bottomright.curvepath")
                        statCard("Gecikmeli uçuş", value: "\(delayed)", icon: "clock.badge.exclamationmark")
                        statCard("Favori uçuş", value: "\(flights.filter { $0.isFavorite }.count)", icon: "star.fill")

                        if flights.isEmpty {
                            Text("Uçuş ekledikçe özetin burada oluşur.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Özet")
        }
    }

    private func statCard(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).font(.title2).foregroundStyle(.cyan)
            Text(title)
            Spacer()
            Text(value).font(.title3.bold())
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Ayarlar

struct SettingsView: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("aerotrack.aviationStackKey") private var aviationStackKey = ""
    @AppStorage("aerotrack.metricUnits") private var metricUnits = true
    @AppStorage("aerotrack.searchHistory") private var searchHistoryRaw = ""
    @State private var calendarMessage: String?
    @State private var candidates: [FlightRecord] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Birimler") {
                    Toggle("Metrik birimler (km, m, km/sa)", isOn: $metricUnits)
                }

                Section("Kapı bilgisi (isteğe bağlı)") {
                    SecureField("AviationStack ücretsiz API anahtarı", text: $aviationStackKey)
                    Text("Anahtar girmezsen uygulama yine çalışır; kapı/terminal alanlarını elle doldurursun. Ücretsiz anahtar kotaları sınırlıdır ve kapı bilgisi her uçuşta bulunmayabilir.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Takvim") {
                    Button("Takvimde uçuş ara") {
                        Task {
                            do {
                                candidates = try await CalendarImport.findFlightCandidates()
                                calendarMessage = candidates.isEmpty
                                    ? "Takvimde uçuş adayı bulunamadı."
                                    : "\(candidates.count) aday bulundu; eklemek istediklerini seç."
                            } catch {
                                calendarMessage = error.localizedDescription
                            }
                        }
                    }
                    if let calendarMessage {
                        Text(calendarMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(candidates) { candidate in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(candidate.flightNumber).bold()
                                Text(candidate.departure.shortDateTime)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Ekle") {
                                var flight = candidate
                                if flight.origin.isEmpty { flight.origin = AirportCatalog.defaultOrigin }
                                if flight.destination.isEmpty { flight.destination = AirportCatalog.defaultDestination }
                                store.add(flight)
                                candidates.removeAll { $0.id == candidate.id }
                            }
                        }
                    }
                }

                Section("Arama geçmişi") {
                    let history = searchHistoryRaw.split(separator: "|").map(String.init)
                    if history.isEmpty {
                        Text("Henüz arama yok.").foregroundStyle(.secondary)
                    } else {
                        ForEach(history, id: \.self) { item in
                            Text(item)
                        }
                        Button("Geçmişi temizle", role: .destructive) {
                            searchHistoryRaw = ""
                        }
                    }
                }

                Section("Veri kaynakları") {
                    Text("Canlı konum: adsb.lol / airplanes.live (ücretsiz ADS-B). Hava durumu: Open-Meteo. Havalimanları: gömülü çevrimdışı açık veri listesi. Hiçbir ücretli servis zorunlu değildir.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ayarlar")
        }
    }
}
