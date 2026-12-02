import SwiftUI

@main
struct PrivateVaultApp: App {
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
                .statusBarHidden(false)
                .task {
                    await app.bootstrap()
                }
                .onChange(of: scenePhase) { phase in
                    app.handleScenePhase(phase)
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()

            switch app.phase {
            case .booting:
                ProgressView().tint(PV.gold)

            case .needsSetup:
                SetupFlow()

            case .locked:
                LockView()

            case .unlocked:
                MainView()
            }

            // 切后台瞬间遮住内容，避免任务切换器截图泄漏
            if app.privacyMask {
                ZStack {
                    PV.bg.ignoresSafeArea()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 40, weight: .medium))
                        .foregroundColor(PV.gold.opacity(0.5))
                }
                .transition(.opacity)
            }

            if let toast = app.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(PV.fg)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(PV.s2)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(PV.line2, lineWidth: 1))
                        .padding(.bottom, 110)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: toast) {
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    withAnimation { app.clearToast() }
                }
            }
        }
        .animation(.easeOut(duration: 0.18), value: app.privacyMask)
        .animation(.easeOut(duration: 0.2), value: app.toast)
        .alert("提示", isPresented: Binding(
            get: { app.errorMessage != nil },
            set: { if !$0 { app.clearError() } }
        )) {
            Button("好") { app.clearError() }
        } message: {
            Text(app.errorMessage ?? "")
        }
    }
}
