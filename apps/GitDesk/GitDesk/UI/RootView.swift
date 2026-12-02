import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    @State private var privacyMask = false

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()

            switch model.phase {
            case .launching:
                ProgressView().tint(DS.accent)
            case .welcome:
                WelcomeView()
            case .ready:
                MainTabs()
            }

            if model.locked {
                LockCover()
                    .transition(.opacity)
            }

            if privacyMask {
                PrivacyMask()
            }

            ToastView()
        }
        .task { await model.bootstrap() }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .inactive, .background:
                privacyMask = model.data.settings.blurInBackground
                if phase == .background, model.data.settings.requireUnlock {
                    model.locked = true
                }
            case .active:
                privacyMask = false
            @unknown default:
                break
            }
        }
    }
}

// MARK: - 主结构

enum MainTab: Hashable {
    case repos
    case tokens
    case settings
}

struct MainTabs: View {
    @EnvironmentObject private var model: AppModel
    @State private var tab: MainTab = .repos

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                RepoListView()
            }
            .tabItem { Label("仓库", systemImage: "square.grid.2x2") }
            .tag(MainTab.repos)

            NavigationStack {
                TokenListView()
            }
            .tabItem { Label("令牌", systemImage: "key") }
            .tag(MainTab.tokens)

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
            .tag(MainTab.settings)
        }
        .tint(DS.accent)
    }
}

// MARK: - 遮罩

private struct PrivacyMask: View {
    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 34, weight: .light))
                    .foregroundColor(DS.text3)
                Text("GitDesk")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(DS.text3)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct LockCover: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "faceid")
                    .font(.system(size: 40, weight: .light))
                    .foregroundColor(DS.accent)
                Text("GitDesk 已锁定")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(DS.text)
                Text("验证身份后继续")
                    .font(.system(size: 13))
                    .foregroundColor(DS.text2)
                Button("解锁") {
                    Task { await model.unlock() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 220)
                .padding(.top, 8)
            }
        }
        .task { await model.unlock() }
    }
}

// MARK: - Toast

private struct ToastView: View {
    @EnvironmentObject private var model: AppModel
    @State private var visible: String?

    var body: some View {
        VStack {
            Spacer()
            if let visible {
                Text(visible)
                    .font(.system(size: 13))
                    .foregroundColor(DS.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(hex: 0x232B39))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DS.line, lineWidth: 1))
                    )
                    .padding(.horizontal, 28)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: visible)
        .onChange(of: model.toast) { value in
            guard let value, !value.isEmpty else { return }
            visible = value
            model.toast = nil
            Task {
                try? await Task.sleep(nanoseconds: 2_600_000_000)
                if visible == value { visible = nil }
            }
        }
    }
}
