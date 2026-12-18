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
        NavigationStack {
            if onboardingDone {
                SettingsHomeView(onShowOnboarding: { onboardingDone = false })
            } else {
                OnboardingView(onContinue: { onboardingDone = true })
            }
        }
    }
}
