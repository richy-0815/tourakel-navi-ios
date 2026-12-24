import SwiftUI

@main
struct RigNaviApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, Locale(identifier: "de_DE"))
                .tint(Rig.green)
        }
    }
}
