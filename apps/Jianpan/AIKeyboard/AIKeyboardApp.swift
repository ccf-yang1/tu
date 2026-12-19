import SwiftUI

@main
struct AIKeyboardApp: App {
    @StateObject private var store = ConfigStore.shared
    @AppStorage("jianpan.onboardingDone") private var onboardingDone = false

    var body: some Scene {
        WindowGroup {
            RootView(onboardingDone: $onboardingDone)
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @Binding var onboardingDone: Bool
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        if onboardingDone {
            NavigationStack {
                SettingsHomeView(onShowOnboarding: { onboardingDone = false })
            }
        } else {
            OnboardingView(onContinue: { onboardingDone = true })
        }
    }
}
