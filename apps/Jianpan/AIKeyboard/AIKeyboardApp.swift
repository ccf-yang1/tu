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
            TabView {
                NavigationStack { WorkbenchView() }
                    .tabItem { Label("工作台", systemImage: "wand.and.stars") }
                NavigationStack {
                    SettingsHomeView(onShowOnboarding: { onboardingDone = false })
                }
                .tabItem { Label("设置", systemImage: "gearshape") }
            }
        } else {
            OnboardingView(onContinue: { onboardingDone = true })
        }
    }
}
