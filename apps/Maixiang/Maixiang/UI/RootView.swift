import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab = 1

    var body: some View {
        ZStack {
            DS.paper.ignoresSafeArea()
            switch model.phase {
            case .launching:
                ProgressView().tint(DS.cinnabar)
            case .failed(let message):
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(DS.cinnabar)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(DS.ink2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }
            case .ready:
                mainTabs
            }
        }
        .task { await model.bootstrap() }
        .fullScreenCover(isPresented: $model.showDisclaimer) {
            DisclaimerView()
        }
    }

    private var mainTabs: some View {
        TabView(selection: $tab) {
            NavigationStack {
                BasicsView()
            }
            .tabItem {
                Label("把脉基础", systemImage: "waveform.path.ecg")
            }
            .tag(0)

            NavigationStack {
                PulseBookView()
            }
            .tabItem {
                Label("脉象大全", systemImage: "list.bullet")
            }
            .tag(1)
        }
        .tint(DS.cinnabar)
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(DS.card)
            appearance.shadowColor = UIColor(DS.line)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}
