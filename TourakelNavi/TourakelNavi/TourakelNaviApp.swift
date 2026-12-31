import SwiftUI

@main
struct TourakelNaviApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, Locale(identifier: "de_DE"))
                .tint(Look.green)
        }
    }
}
