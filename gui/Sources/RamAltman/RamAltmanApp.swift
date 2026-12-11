import SwiftUI

@main
struct RamAltmanApp: App {
    var body: some Scene {
        WindowGroup("Ram-Altman") {
            ContentView()
                .frame(minWidth: 420, minHeight: 520)
        }
        .windowResizability(.contentSize)
    }
}
