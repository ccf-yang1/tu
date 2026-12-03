import SwiftUI

@main
struct PrepListApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(PV.accent)
        }
    }
}
