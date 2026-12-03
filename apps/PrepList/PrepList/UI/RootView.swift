import SwiftUI

enum Route: Hashable {
    case settings
    case categories(Side)
    case backups
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = 0

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()

            if app.ready {
                TabView(selection: $tab) {
                    NavigationStack {
                        ListScreen(side: .mom, tab: $tab)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: Route.self) { RouteView(route: $0) }
                    }
                    .tabItem { Label("妈妈", systemImage: "checklist") }
                    .tag(0)

                    NavigationStack {
                        ListScreen(side: .baby, tab: $tab)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: Route.self) { RouteView(route: $0) }
                    }
                    .tabItem { Label("宝宝", systemImage: "teddybear.fill") }
                    .tag(1)

                    NavigationStack {
                        OverviewScreen(tab: $tab)
                            .toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: Route.self) { RouteView(route: $0) }
                    }
                    .tabItem { Label("概览", systemImage: "chart.pie.fill") }
                    .tag(2)
                }
                .tint(PV.accent)
            } else {
                ProgressView().tint(PV.accent)
            }
        }
        .task { await app.bootstrap() }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                Task { await app.flush() }
            }
        }
        .sheet(isPresented: $app.showWelcome) {
            WelcomeSheet()
        }
        .pvToast($app.toast)
    }
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .settings:
            SettingsView()
        case .categories(let side):
            CategoriesView(side: side)
        case .backups:
            BackupsView()
        }
    }
}

// MARK: - 首次启动

struct WelcomeSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var due = Date().adding(days: 90)
    @State private var birth = Date()
    @State private var hasBirth = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("先把时间线定下来")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(PV.text)
                        Text("填了预产期，每条物资会自动换算成日期和孕周。之后随时能在设置里改，已买状态不会丢。")
                            .font(.system(size: 13.5))
                            .foregroundColor(PV.text2)
                            .lineSpacing(3)
                    }

                    PVCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("预产期")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PV.text3)
                            DatePicker("", selection: $due, displayedComponents: .date)
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .environment(\.locale, Locale(identifier: "zh_CN"))
                            Text("按 40 周算，现在是孕 \(Age.mom(due: due).week) 周")
                                .font(.system(size: 11.5))
                                .foregroundColor(PV.text3)
                        }
                    }

                    PVCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle(isOn: $hasBirth) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("宝宝已经出生")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(PV.text)
                                    Text("填了生日才会按月龄提醒")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(PV.text3)
                                }
                            }
                            .tint(PV.ok)

                            if hasBirth {
                                DatePicker("", selection: $birth, in: ...Date(), displayedComponents: .date)
                                    .datePickerStyle(.compact)
                                    .labelsHidden()
                                    .environment(\.locale, Locale(identifier: "zh_CN"))
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundColor(PV.text3)
                        Text("清单只存在这台手机上，不联网、不上传，也不需要注册。")
                            .font(.system(size: 11.5))
                            .foregroundColor(PV.text3)
                    }
                    .padding(.horizontal, 4)

                    PVButton(title: "保存并开始") {
                        app.setDueDate(due)
                        app.setBirthDate(hasBirth ? birth : nil)
                        app.showWelcome = false
                    }
                    .padding(.top, 4)

                    Button {
                        app.showWelcome = false
                    } label: {
                        Text("先随便看看")
                            .font(.system(size: 14))
                            .foregroundColor(PV.text2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 30)
            }
            .background(PV.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .interactiveDismissDisabled(false)
    }
}
