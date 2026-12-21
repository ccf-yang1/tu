import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            DS.background.ignoresSafeArea()
            switch model.screen {
            case .title:
                TitleView()
            case .game:
                GameView()
            case .settings:
                SettingsView()
            }
        }
        .overlay(alignment: .top) {
            if let toast = model.toast {
                Text(toast)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(.top, 50)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { model.toast = nil }
                        }
                    }
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.screen)
    }
}
