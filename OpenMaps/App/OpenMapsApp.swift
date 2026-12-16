import SwiftUI

@main
struct OpenMapsApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .environment(\.layoutDirection, .rightToLeft)
                .tint(.teal)
        }
    }
}
