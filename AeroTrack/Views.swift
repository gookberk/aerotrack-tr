import MapKit
import SwiftUI

// MARK: - Kök

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            SearchHomeView()
                .tabItem { Label("Uçuşlar", systemImage: "airplane") }
                .tag(0)
            TrackedView { selectedTab = 0 }
                .tabItem { Label("Takip", systemImage: "bookmark.fill") }
                .tag(1)
            SettingsView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(.cyan)
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.015, green: 0.04, blue: 0.10),
                    Color(red: 0.04, green: 0.09, blue: 0.20),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing)
            RadialGradient(
                colors: [Color.cyan.opacity(0.16), .clear],
                center: .topTrailing, startRadius: 0, endRadius: 420)
            RadialGradient(
                colors: [Color.blue.opacity(0.12), .clear],
                center: .bottomLeading, startRadius: 0, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

extension View {
    func cardStyle(cornerRadius: CGFloat = 24) -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.18), .white.opacity(0.04)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
    }
}

// MARK: - Biçimlendirme yardımcıları

enum FlightFormat {
    static func time(_ date: Date, airportCode: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "HH.mm"
        if let airport = AirportCatalog.airport(for: airportCode),
           let timeZone = TimeZone(identifier: airport.timeZone) {
            formatter.timeZone = timeZone
        }
        return formatter.string(from: date)
    }

    static func dayTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMMM EEEE"
        return formatter.string(from: date)
    }

    static func duration(from departure: Date, to arrival: Date) -> String {
        let minutes = max(0, Int(arrival.timeIntervalSince(departure) / 60))
        return "\(minutes / 60) sa \(minutes % 60) dk"
    }

    static func statusColor(_ flight: FlightRecord) -> Color {
        switch flight.status {
        case .cancelled: return .red
        case .delayed: return .orange
        case .enRoute, .departed: return .green
        case .landed: return .gray
        case .boarding: return .yellow
        default: return .cyan
        }
    }
}

struct StatusPill: View {
    var flight: FlightRecord

    var body: some View {
        Text(flight.statusText ?? flight.status.rawValue)
            .font(.caption.bold())
            .foregroundStyle(FlightFormat.statusColor(flight))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(FlightFormat.statusColor(flight).opacity(0.16), in: Capsule())
    }
}

// MARK: - Ana akış: rota seç, gün seç, uçuşlar gelsin, takip et

enum DayChoice: Equatable {
    case today
    case tomorrow
    case custom
}

enum AirportTarget: Identifiable {
    case origin
    case destination
    var id: String { self == .origin ? "origin" : "destination" }
}

struct SearchHomeView: View {
    @State private var origin = AirportCatalog.defaultOrigin
    @State private var destination = AirportCatalog.defaultDestination
    @State private var dayChoice: DayChoice = .today
    @State private var selectedDate = Date()
    @State private var pickerTarget: AirportTarget?
    @State private var showingCalendar = false
    @State private var swapRotation = 0.0

    @State private var results: [FlightRecord] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var reloadToken = 0

    private var searchDay: Date {
        let calendar = Calendar.current
        switch dayChoice {
        case .today: return calendar.startOfDay(for: Date())
        case .tomorrow:
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        case .custom: return calendar.startOfDay(for: selectedDate)
        }
    }

    private var searchKey: String {
        "\(origin)|\(destination)|\(Int(searchDay.timeIntervalSince1970))|\(reloadToken)"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        routeCard
                        dayPicker
                        resultsSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
                .refreshable { reloadToken += 1 }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Image(systemName: "airplane").foregroundStyle(.cyan)
                        Text("AeroTrack TR").font(.headline)
                    }
                }
            }
            .sheet(item: $pickerTarget) { target in
                AirportPickerView(
                    title: target == .origin ? "Kalkış" : "Varış",
                    selection: target == .origin ? $origin : $destination)
            }
            .sheet(isPresented: $showingCalendar) {
                calendarSheet
            }
            .task(id: searchKey) {
                await search()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nereye uçuyorsun?")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("Rotanı ve günü seç, gerçek uçuşlar önüne gelsin.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    private var routeCard: some View {
        HStack(spacing: 0) {
            airportButton(code: origin, label: "Kalkış") { pickerTarget = .origin }
            Button {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                    swap(&origin, &destination)
                    swapRotation += 180
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.headline.bold())
                    .foregroundStyle(.black)
                    .frame(width: 46, height: 46)
                    .background(.cyan, in: Circle())
                    .rotationEffect(.degrees(swapRotation))
                    .shadow(color: .cyan.opacity(0.45), radius: 12, y: 4)
            }
            .accessibilityLabel("Rotayı ters çevir")
            airportButton(code: destination, label: "Varış") { pickerTarget = .destination }
        }
        .cardStyle(cornerRadius: 28)
    }

    private func airportButton(code: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(label.uppercased())
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .tracking(1.2)
                Text(code)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                Text(AirportCatalog.airport(for: code)?.city ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) havalimanı \(code), değiştirmek için dokun")
    }

    private var dayPicker: some View {
        HStack(spacing: 10) {
            dayButton(title: "Bugün", choice: .today)
            dayButton(title: "Yarın", choice: .tomorrow)
            Button {
                showingCalendar = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    if dayChoice == .custom {
                        Text(selectedDate.formatted(.dateTime.day().month(.abbreviated)))
                            .font(.subheadline.bold())
                    }
                }
                .frame(minWidth: 52, minHeight: 48)
                .foregroundStyle(dayChoice == .custom ? .black : .primary)
                .background(
                    dayChoice == .custom ? Color.cyan : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityLabel("Takvimden gün seç")
        }
    }

    private func dayButton(title: String, choice: DayChoice) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                dayChoice = choice
            }
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(dayChoice == choice ? .black : .primary)
                .background(
                    dayChoice == choice ? Color.cyan : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityAddTraits(dayChoice == choice ? .isSelected : [])
    }

    private var calendarSheet: some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "Gün seç",
                    selection: $selectedDate,
                    in: Date().addingTimeInterval(-7 * 24 * 3600)...Date().addingTimeInterval(180 * 24 * 3600),
                    displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()
                Spacer()
            }
            .navigationTitle("Gün seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") {
                        dayChoice = .custom
                        showingCalendar = false
                    }
                    .bold()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(origin) → \(destination)")
                        .font(.title3.bold())
                    Text(FlightFormat.dayTitle(searchDay))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !isLoading && errorMessage == nil {
                    Text("\(results.count) uçuş")
                        .font(.subheadline.bold())
                        .foregroundStyle(.cyan)
                }
            }

            if isLoading {
                loadingView
            } else if let errorMessage {
                errorView(errorMessage)
            } else if results.isEmpty {
                emptyView
            } else {
                ForEach(results) { flight in
                    NavigationLink {
                        FlightDetailView(record: flight)
                    } label: {
                        FlightResultCard(flight: flight)
                    }
                    .buttonStyle(.plain)
                }
                Text("Kaynak: Flightradar24 havalimanı programı. Saatler havalimanı yerel saatidir.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: results.map(\.id))
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ForEach(0..<2, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.white.opacity(0.06))
                    .frame(height: 132)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(.white.opacity(0.08), lineWidth: 1))
            }
            HStack(spacing: 10) {
                ProgressView().tint(.cyan)
                Text("Gerçek uçuşlar aranıyor…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .accessibilityLabel("Uçuşlar yükleniyor")
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundStyle(.orange)
            Text("Uçuş programına ulaşılamadı")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                reloadToken += 1
            } label: {
                Label("Tekrar dene", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .padding(.horizontal, 22).padding(.vertical, 12)
                    .background(.cyan, in: Capsule())
                    .foregroundStyle(.black)
            }
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: "airplane.circle")
                .font(.system(size: 40))
                .foregroundStyle(.cyan)
            Text("Bu rota ve gün için uçuş bulunamadı")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("Başka bir gün seçmeyi ya da rotayı ters çevirmeyi dene.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .cardStyle()
    }

    private func search() async {
        isLoading = true
        errorMessage = nil
        do {
            let found = try await FlightSearchService.flights(
                origin: origin, destination: destination, day: searchDay)
            guard !Task.isCancelled else { return }
            if dayChoice == .today {
                // Bugün listesinde çoktan bitmiş uçuşları gösterme.
                let cutoff = Date().addingTimeInterval(-2 * 3600)
                results = found.filter { $0.departure >= cutoff || $0.arrival >= Date() }
            } else {
                results = found
            }
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            errorMessage = "Bağlantını kontrol edip tekrar dene. (\(error.localizedDescription))"
        }
        isLoading = false
    }
}

struct FlightResultCard: View {
    @EnvironmentObject private var store: FlightStore
    var flight: FlightRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(flight.flightNumber)
                    .font(.headline.bold())
                if let airline = flight.airlineName, !airline.isEmpty {
                    Text(airline)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if store.isTracked(flight) {
                    Label("Takipte", systemImage: "bookmark.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                }
                StatusPill(flight: flight)
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FlightFormat.time(flight.departure, airportCode: flight.origin))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(flight.origin).font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Rectangle().fill(.white.opacity(0.18)).frame(height: 1)
                        Image(systemName: "airplane").font(.caption).foregroundStyle(.cyan)
                        Rectangle().fill(.white.opacity(0.18)).frame(height: 1)
                    }
                    Text(FlightFormat.duration(from: flight.departure, to: flight.arrival))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(FlightFormat.time(flight.arrival, airportCode: flight.destination))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(flight.destination).font(.subheadline.bold()).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 14) {
                if !flight.gate.isEmpty {
                    Label("Kapı \(flight.gate)", systemImage: "door.left.hand.open")
                }
                if !flight.terminal.isEmpty {
                    Label("Terminal \(flight.terminal)", systemImage: "building.2")
                }
                if flight.delayMinutes >= 15 {
                    Label("+\(flight.delayMinutes) dk", systemImage: "clock.badge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .cardStyle()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(flight.flightNumber) \(flight.origin) \(FlightFormat.time(flight.departure, airportCode: flight.origin)) \(flight.destination) \(FlightFormat.time(flight.arrival, airportCode: flight.destination))")
    }
}

// MARK: - Uçuş detayı + takip et

struct FlightDetailView: View {
    @EnvironmentObject private var store: FlightStore
    @AppStorage("aerotrack.metricUnits") private var metricUnits = true
    @State private var flight: FlightRecord
    @State private var live: LivePosition?
    @State private var isRefreshingLive = false
    @State private var originWeather: String?
    @State private var destinationWeather: String?
    @State private var message: String?
    @State private var trackFeedback = 0

    init(record: FlightRecord) {
        _flight = State(initialValue: record)
    }

    private var tracked: Bool { store.isTracked(flight) }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    trackButton
                    RouteMapView(flight: flight, live: live, metricUnits: metricUnits)
                    liveCard
                    detailsCard
                    weatherCard
                    if let message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
        }
        .navigationTitle(flight.flightNumber)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: flight.shareText) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Uçuşu paylaş")
            }
        }
        .sensoryFeedback(.success, trigger: trackFeedback)
        .task {
            if let stored = store.flights.first(where: {
                $0.flightNumber == flight.flightNumber
                    && abs($0.departure.timeIntervalSince(flight.departure)) < 60
            }) {
                flight = stored
            }
            live = store.livePositions[flight.id]
            await loadWeather()
        }
    }

    private var headerCard: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(flight.flightNumber).font(.headline.bold())
                    if let airline = flight.airlineName, !airline.isEmpty {
                        Text(airline).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                StatusPill(flight: flight)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(flight.origin)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                    Text(AirportCatalog.airport(for: flight.origin)?.city ?? "")
                        .foregroundStyle(.secondary)
                    Text(FlightFormat.time(flight.departure, airportCode: flight.origin))
                        .font(.title3.bold())
                    if let estimated = flight.estimatedDeparture,
                       abs(estimated.timeIntervalSince(flight.departure)) >= 60 {
                        Text("Tahmini \(FlightFormat.time(estimated, airportCode: flight.origin))")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                    }
                }
                Spacer()
                VStack(spacing: 6) {
                    Image(systemName: "airplane")
                        .font(.title2)
                        .foregroundStyle(.cyan)
                    Text(FlightFormat.duration(from: flight.departure, to: flight.arrival))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 14)
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(flight.destination)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                    Text(AirportCatalog.airport(for: flight.destination)?.city ?? "")
                        .foregroundStyle(.secondary)
                    Text(FlightFormat.time(flight.arrival, airportCode: flight.destination))
                        .font(.title3.bold())
                    if let estimated = flight.estimatedArrival,
                       abs(estimated.timeIntervalSince(flight.arrival)) >= 60 {
                        Text("Tahmini \(FlightFormat.time(estimated, airportCode: flight.destination))")
                            .font(.caption.bold())
                            .foregroundStyle(.orange)
                    }
                }
            }
            ProgressView(value: flight.progress).tint(.cyan)
            HStack {
                Text(flight.countdownText)
                Spacer()
                Text(FlightFormat.dayTitle(flight.departure))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .cardStyle(cornerRadius: 28)
    }

    @ViewBuilder
    private var trackButton: some View {
        if tracked {
            VStack(spacing: 10) {
                Label("Bu uçuşu takip ediyorsun", systemImage: "bookmark.fill")
                    .font(.headline)
                    .foregroundStyle(.cyan)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(.cyan.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                HStack(spacing: 10) {
                    Button {
                        startLiveActivity()
                    } label: {
                        Label("Live Activity", systemImage: "waveform.path.ecg")
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.bordered)
                    Button(role: .destructive) {
                        store.remove(flight)
                        Task { await LiveActivityManager.end(for: flight) }
                        message = "Takip bırakıldı."
                    } label: {
                        Label("Takibi bırak", systemImage: "bookmark.slash")
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.bordered)
                }
            }
        } else {
            Button {
                track()
            } label: {
                Label("Takip et", systemImage: "bookmark.fill")
                    .font(.headline.bold())
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(
                        LinearGradient(colors: [.cyan, Color(red: 0.3, green: 0.75, blue: 1)],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .cyan.opacity(0.4), radius: 16, y: 6)
            }
            .accessibilityHint("Uçuşu kaydeder, hatırlatma ve Live Activity başlatır")
        }
    }

    private func track() {
        store.add(flight)
        trackFeedback += 1
        Task {
            _ = await NotificationManager.requestPermission()
            NotificationManager.scheduleReminders(for: flight)
        }
        startLiveActivity()
    }

    private func startLiveActivity() {
        do {
            try LiveActivityManager.start(for: flight)
            message = "Takipte. Live Activity Dynamic Island ve kilit ekranında."
        } catch {
            message = "Takipte. Live Activity başlatılamadı: \(error.localizedDescription)"
        }
    }

    private var liveCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Canlı uçak konumu").font(.headline)
                Spacer()
                Button {
                    Task { await refreshLive() }
                } label: {
                    if isRefreshingLive {
                        ProgressView().tint(.cyan)
                    } else {
                        Label("Yenile", systemImage: "arrow.clockwise")
                    }
                }
                .disabled(isRefreshingLive)
            }
            if let live {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 7) {
                    GridRow {
                        Text("Kaynak").foregroundStyle(.secondary)
                        Text(live.source)
                    }
                    GridRow {
                        Text("Hız").foregroundStyle(.secondary)
                        Text(Units.speedText(knots: live.groundSpeedKnots, metric: metricUnits))
                    }
                    GridRow {
                        Text("İrtifa").foregroundStyle(.secondary)
                        Text(Units.altitudeText(feet: live.altitudeFeet, metric: metricUnits))
                    }
                    if let registration = live.registration, !registration.isEmpty {
                        GridRow {
                            Text("Tescil").foregroundStyle(.secondary)
                            Text(registration)
                        }
                    }
                    if let type = live.aircraftType, !type.isEmpty {
                        GridRow {
                            Text("Tip").foregroundStyle(.secondary)
                            Text(type)
                        }
                    }
                    GridRow {
                        Text("Güncelleme").foregroundStyle(.secondary)
                        Text(live.fetchedAt.shortTime)
                    }
                }
                .font(.subheadline)
            } else {
                Text("Uçak havadayken Yenile'ye bas; ücretsiz ADS-B ağlarında görünürse konumu haritada çıkar. Veri yoksa sahte konum gösterilmez.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .cardStyle()
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Detaylar").font(.headline)
            detailRow("Kalkış terminal / kapı",
                      value: "\(flight.terminal.isEmpty ? "—" : flight.terminal) / \(flight.gate.isEmpty ? "—" : flight.gate)")
            detailRow("Varış terminal / kapı",
                      value: "\(flight.arrivalTerminal.isEmpty ? "—" : flight.arrivalTerminal) / \(flight.arrivalGate.isEmpty ? "—" : flight.arrivalGate)")
            detailRow("Bagaj bandı", value: flight.baggage.isEmpty ? "—" : flight.baggage)
            if flight.delayMinutes > 0 {
                detailRow("Gecikme", value: "\(flight.delayMinutes) dk")
            }
            if !flight.aircraftType.isEmpty {
                detailRow("Uçak tipi", value: flight.aircraftType)
            }
            if !flight.registration.isEmpty {
                detailRow("Tescil", value: flight.registration)
            }
            if let source = flight.sourceName {
                detailRow("Kaynak", value: source)
            }
        }
        .cardStyle()
    }

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Havalimanı hava durumu").font(.headline)
            detailRow(flight.origin, value: originWeather ?? "Veri yok")
            detailRow(flight.destination, value: destinationWeather ?? "Veri yok")
            Text("Kaynak: Open-Meteo (ücretsiz, anahtarsız).")
                .font(.caption)
                .foregroundStyle(.tertiary)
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

    private func refreshLive() async {
        isRefreshingLive = true
        do {
            let position = try await ADSBService.fetch(callsign: flight.effectiveCallsign)
            live = position
            store.livePositions[flight.id] = position
            message = nil
        } catch {
            message = "Canlı konum alınamadı: \(error.localizedDescription)"
        }
        isRefreshingLive = false
    }

    private func loadWeather() async {
        originWeather = (try? await WeatherService.fetch(airportCode: flight.origin))?.summary
        destinationWeather = (try? await WeatherService.fetch(airportCode: flight.destination))?.summary
    }
}

// MARK: - Rota haritası

struct RouteMapView: View {
    var flight: FlightRecord
    var live: LivePosition?
    var metricUnits: Bool
    @State private var cameraPosition: MapCameraPosition = .automatic

    private var originCoordinate: CLLocationCoordinate2D? {
        AirportCatalog.coordinate(for: flight.origin)
    }
    private var destinationCoordinate: CLLocationCoordinate2D? {
        AirportCatalog.coordinate(for: flight.destination)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let origin = originCoordinate, let destination = destinationCoordinate {
                ZStack(alignment: .bottomLeading) {
                    Map(position: $cameraPosition) {
                        MapPolyline(coordinates: arcPoints(from: origin, to: destination))
                            .stroke(
                                LinearGradient(colors: [.cyan, .blue],
                                               startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [1, 7]))
                        Annotation(flight.origin, coordinate: origin) {
                            airportPin(code: flight.origin, color: .cyan)
                        }
                        Annotation(flight.destination, coordinate: destination) {
                            airportPin(code: flight.destination, color: .orange)
                        }
                        if let live {
                            Annotation("Uçak", coordinate: live.coordinate) {
                                ZStack {
                                    Circle().fill(.orange).frame(width: 38, height: 38)
                                        .shadow(color: .orange.opacity(0.6), radius: 10)
                                    Image(systemName: "airplane")
                                        .font(.headline.bold())
                                        .foregroundStyle(.black)
                                        .rotationEffect(.degrees((live.headingDegrees ?? 90) - 90))
                                }
                            }
                        }
                    }
                    .mapStyle(.standard(elevation: .realistic, emphasis: .muted,
                                        pointsOfInterest: .excludingAll, showsTraffic: false))
                    .mapControls {
                        MapCompass()
                        MapScaleView()
                    }
                    .frame(height: 330)

                    HStack(spacing: 8) {
                        if let distance = AirportCatalog.distanceKm(
                            from: flight.origin, to: flight.destination) {
                            chip(icon: "point.topleft.down.to.point.bottomright.curvepath",
                                 text: Units.distanceText(km: distance, metric: metricUnits))
                        }
                        chip(icon: "clock",
                             text: FlightFormat.duration(from: flight.departure, to: flight.arrival))
                        if live != nil {
                            chip(icon: "dot.radiowaves.left.and.right", text: "Canlı")
                        }
                    }
                    .padding(14)
                }
            } else {
                Text("Bu havalimanları için koordinat bulunamadı; harita gösterilemiyor.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 12)
        .onAppear { fitCamera() }
        .onChange(of: live?.fetchedAt) { _, _ in fitCamera() }
        .accessibilityLabel("Rota haritası \(flight.routeText)")
    }

    private func airportPin(code: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(code)
                .font(.caption.bold())
                .foregroundStyle(.black)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(color, in: Capsule())
                .shadow(color: color.opacity(0.55), radius: 8, y: 3)
            Circle().fill(color).frame(width: 9, height: 9)
                .overlay(Circle().stroke(.black.opacity(0.35), lineWidth: 1))
        }
    }

    private func chip(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.bold())
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
    }

    private func fitCamera() {
        guard let origin = originCoordinate, let destination = destinationCoordinate else { return }
        var points = [origin, destination]
        if let live { points.append(live.coordinate) }
        let latitudes = points.map(\.latitude)
        let longitudes = points.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude: (latitudes.min()! + latitudes.max()!) / 2,
            longitude: (longitudes.min()! + longitudes.max()!) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max(3.5, (latitudes.max()! - latitudes.min()!) * 1.7),
            longitudeDelta: max(3.5, (longitudes.max()! - longitudes.min()!) * 1.7))
        withAnimation(.easeInOut(duration: 0.7)) {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
        }
    }

    /// Büyük daire yayı: iki nokta arasında küre üzerinde ara noktalar.
    private func arcPoints(
        from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D
    ) -> [CLLocationCoordinate2D] {
        func vector(_ coordinate: CLLocationCoordinate2D) -> (x: Double, y: Double, z: Double) {
            let lat = coordinate.latitude * .pi / 180
            let lon = coordinate.longitude * .pi / 180
            return (cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat))
        }
        let a = vector(start)
        let b = vector(end)
        let dot = min(1, max(-1, a.x * b.x + a.y * b.y + a.z * b.z))
        let angle = acos(dot)
        guard angle > 0.0001 else { return [start, end] }
        let steps = 72
        return (0...steps).map { step in
            let t = Double(step) / Double(steps)
            let scaleA = sin((1 - t) * angle) / sin(angle)
            let scaleB = sin(t * angle) / sin(angle)
            let x = scaleA * a.x + scaleB * b.x
            let y = scaleA * a.y + scaleB * b.y
            let z = scaleA * a.z + scaleB * b.z
            return CLLocationCoordinate2D(
                latitude: atan2(z, sqrt(x * x + y * y)) * 180 / .pi,
                longitude: atan2(y, x) * 180 / .pi)
        }
    }
}

// MARK: - Takip edilen uçuşlar

struct TrackedView: View {
    @EnvironmentObject private var store: FlightStore
    var onFindFlights: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if store.flights.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "bookmark")
                            .font(.system(size: 42))
                            .foregroundStyle(.cyan)
                        Text("Henüz takip ettiğin uçuş yok")
                            .font(.headline)
                        Text("Uçuşlar sekmesinden rota ve gün seçip bir uçuşu takip et.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            onFindFlights()
                        } label: {
                            Label("Uçuş bul", systemImage: "airplane")
                                .font(.headline.bold())
                                .foregroundStyle(.black)
                                .padding(.horizontal, 24).padding(.vertical, 13)
                                .background(.cyan, in: Capsule())
                        }
                    }
                    .padding(28)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if !store.upcoming.isEmpty {
                                Text("Yaklaşan").font(.title3.bold())
                                ForEach(store.upcoming) { flight in
                                    trackedRow(flight)
                                }
                            }
                            if !store.past.isEmpty {
                                Text("Geçmiş").font(.title3.bold()).padding(.top, 8)
                                ForEach(store.past) { flight in
                                    trackedRow(flight)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                    }
                }
            }
            .navigationTitle("Takip")
        }
    }

    private func trackedRow(_ flight: FlightRecord) -> some View {
        NavigationLink {
            FlightDetailView(record: flight)
        } label: {
            FlightResultCard(flight: flight)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                store.remove(flight)
            } label: {
                Label("Takibi bırak", systemImage: "bookmark.slash")
            }
        }
    }
}

// MARK: - Havalimanı seçici

struct AirportPickerView: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    @Binding var selection: String
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                List(AirportCatalog.search(query)) { airport in
                    Button {
                        selection = airport.code
                        dismiss()
                    } label: {
                        HStack(spacing: 14) {
                            Text(airport.code)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .frame(width: 72, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(airport.city).font(.headline)
                                Text("\(airport.name) · \(airport.country)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if selection == airport.code {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.cyan)
                                    .font(.title3)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.white.opacity(0.04))
                    .accessibilityLabel("\(airport.code) \(airport.city) \(airport.country)")
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Kod, şehir veya havalimanı ara")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Ayarlar

struct SettingsView: View {
    @AppStorage("aerotrack.metricUnits") private var metricUnits = true

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                Form {
                    Section("Birimler") {
                        Toggle("Metrik birimler (km, m, km/sa)", isOn: $metricUnits)
                    }
                    Section("Veri kaynakları") {
                        Label("Uçuş programı: Flightradar24 havalimanı panosu", systemImage: "list.bullet.rectangle")
                        Label("Canlı konum: adsb.lol / airplanes.live (ADS-B)", systemImage: "dot.radiowaves.left.and.right")
                        Label("Hava durumu: Open-Meteo", systemImage: "cloud.sun")
                        Text("Hepsi ücretsiz ve anahtarsızdır. Veri yoksa uygulama sahte bilgi göstermez; boş durumu açıkça yazar.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Section("Widget") {
                        Text("Ana ekran widget'ı, ücretsiz imzalama kısıtı nedeniyle uygulama verisini otomatik okuyamaz; widget'ı düzenleyip uçuş bilgilerini girersin. Live Activity ve Dynamic Island otomatik çalışır.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Ayarlar")
        }
    }
}
