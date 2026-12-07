import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Ana ekran / kilit ekranı widget'ı
//
// App Group kullanılmaz (ücretsiz imzalama kısıtı). Bu yüzden widget, ana
// uygulamanın verisini otomatik okuyamaz; kullanıcı widget'ı düzenleyip
// uçuş bilgilerini parametre olarak girer. Bu sınır README'de belirtilir.
// Live Activity ise veriyi ActivityKit ile aldığı için otomatiktir.

struct FlightWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Uçuş Widget'ı"
    static var description = IntentDescription("Sıradaki uçuşunu ana ekranda göster.")

    @Parameter(title: "Uçuş No", default: "TK1587")
    var flightNumber: String

    @Parameter(title: "Kalkış", default: "ESB")
    var origin: String

    @Parameter(title: "Varış", default: "STR")
    var destination: String

    @Parameter(title: "Kapı", default: "—")
    var gate: String

    @Parameter(title: "Terminal", default: "—")
    var terminal: String

    @Parameter(title: "Durum", default: "Planlandı")
    var status: String

    @Parameter(title: "Kalkış Saati", default: "")
    var departureText: String
}

struct FlightWidgetEntry: TimelineEntry {
    var date: Date
    var flightNumber: String
    var origin: String
    var destination: String
    var gate: String
    var terminal: String
    var status: String
    var departureText: String
}

struct FlightWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FlightWidgetEntry {
        FlightWidgetEntry(
            date: Date(), flightNumber: "TK1587", origin: "ESB", destination: "STR",
            gate: "—", terminal: "—", status: "Planlandı", departureText: "")
    }

    func snapshot(for configuration: FlightWidgetIntent, in context: Context) async -> FlightWidgetEntry {
        entry(from: configuration)
    }

    func timeline(for configuration: FlightWidgetIntent, in context: Context) async -> Timeline<FlightWidgetEntry> {
        let now = Date()
        let entries = (0..<6).map { offset in
            var item = entry(from: configuration)
            item.date = now.addingTimeInterval(TimeInterval(offset * 15 * 60))
            return item
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600)))
    }

    private func entry(from configuration: FlightWidgetIntent) -> FlightWidgetEntry {
        FlightWidgetEntry(
            date: Date(),
            flightNumber: configuration.flightNumber,
            origin: configuration.origin,
            destination: configuration.destination,
            gate: configuration.gate,
            terminal: configuration.terminal,
            status: configuration.status,
            departureText: configuration.departureText)
    }
}

struct FlightWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: FlightWidgetEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "airplane")
                    Text(entry.destination).font(.caption2.bold())
                }
            }
        case .accessoryInline:
            Text("\(entry.flightNumber) \(entry.origin)→\(entry.destination) Kapı \(entry.gate)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.flightNumber) \(entry.origin) → \(entry.destination)")
                    .font(.headline)
                Text("Kapı \(entry.gate) · Terminal \(entry.terminal)")
                    .font(.caption)
                Text(entry.status).font(.caption)
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "airplane").foregroundStyle(.cyan)
                    Text(entry.flightNumber).font(.headline)
                }
                Text("\(entry.origin) → \(entry.destination)")
                    .font(.title3.bold())
                Text("Kapı \(entry.gate) · T\(entry.terminal)")
                    .font(.caption)
                Text(entry.departureText.isEmpty ? entry.status : entry.departureText)
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default: // systemMedium ve diğerleri
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "airplane").foregroundStyle(.cyan)
                    Text(entry.flightNumber).font(.headline)
                    Spacer()
                    Text(entry.status)
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.cyan.opacity(0.25), in: Capsule())
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.origin).font(.largeTitle.bold())
                    Spacer()
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    Spacer()
                    Text(entry.destination).font(.largeTitle.bold())
                }
                HStack {
                    Label("Kapı \(entry.gate)", systemImage: "door.left.hand.open")
                    Label("Terminal \(entry.terminal)", systemImage: "building.2")
                    if !entry.departureText.isEmpty {
                        Label(entry.departureText, systemImage: "clock")
                    }
                }
                .font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct FlightHomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "FlightHomeWidget",
            intent: FlightWidgetIntent.self,
            provider: FlightWidgetProvider()
        ) { entry in
            FlightWidgetView(entry: entry)
                .containerBackground(
                    LinearGradient(
                        colors: [Color(red: 0.02, green: 0.05, blue: 0.12), Color(red: 0.06, green: 0.12, blue: 0.25)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    for: .widget)
        }
        .configurationDisplayName("Sıradaki Uçuş")
        .description("Uçuş, kapı ve terminal bilgisini göster. Widget'ı düzenleyip bilgilerini gir.")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

// MARK: - Live Activity + Dynamic Island

struct FlightLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            // Kilit ekranı sunumu
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "airplane").foregroundStyle(.cyan)
                    Text(context.attributes.flightNumber).font(.headline)
                    Spacer()
                    Text(context.state.status)
                        .font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.cyan.opacity(0.25), in: Capsule())
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text(context.attributes.origin).font(.title2.bold())
                        Text(context.attributes.departureText).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(context.attributes.destination).font(.title2.bold())
                        Text(context.attributes.arrivalText).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ProgressView(value: context.state.progress).tint(.cyan)
                HStack {
                    Text(context.state.detail).font(.caption)
                    Spacer()
                    if !context.state.gate.isEmpty {
                        Text("Kapı \(context.state.gate)").font(.caption.bold())
                    }
                    if !context.state.terminal.isEmpty {
                        Text("Terminal \(context.state.terminal)").font(.caption)
                    }
                }
            }
            .padding()
            .activityBackgroundTint(Color(red: 0.03, green: 0.06, blue: 0.14))
            .activitySystemActionForegroundColor(.cyan)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading) {
                        Text(context.attributes.origin).font(.headline)
                        Text(context.attributes.departureText).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing) {
                        Text(context.attributes.destination).font(.headline)
                        Text(context.attributes.arrivalText).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.flightNumber).font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        ProgressView(value: context.state.progress).tint(.cyan)
                        HStack {
                            Text(context.state.detail).font(.caption)
                            Spacer()
                            if !context.state.gate.isEmpty {
                                Text("Kapı \(context.state.gate)").font(.caption.bold())
                            }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "airplane").foregroundStyle(.cyan)
            } compactTrailing: {
                Text(context.state.gate.isEmpty ? context.attributes.destination : context.state.gate)
                    .font(.caption.bold())
            } minimal: {
                Image(systemName: "airplane").foregroundStyle(.cyan)
            }
            .keylineTint(.cyan)
        }
    }
}

@main
struct AeroTrackWidgetsBundle: WidgetBundle {
    var body: some Widget {
        FlightHomeWidget()
        FlightLiveActivity()
    }
}
