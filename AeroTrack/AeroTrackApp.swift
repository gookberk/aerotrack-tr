import SwiftUI

@main
struct AeroTrackApp: App {
    @StateObject private var store = FlightStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
