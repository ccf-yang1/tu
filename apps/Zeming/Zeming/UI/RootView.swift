import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var homePath = NavigationPath()
    @State private var libraryPath = NavigationPath()
    @State private var favoritesPath = NavigationPath()

    var body: some View {
        Group {
            if let error = model.loadError {
                LoadErrorView(message: error)
            } else {
                TabView(selection: $model.tab) {
                    NavigationStack(path: $homePath) {
                        HomeView()
                            .appRoutes()
                    }
                    .tabItem { Label("排盘", systemImage: "sun.max") }
                    .tag(0)

                    NavigationStack(path: $libraryPath) {
                        LibraryView()
                            .appRoutes()
                    }
                    .tabItem { Label("名字库", systemImage: "book.closed") }
                    .tag(1)

                    NavigationStack(path: $favoritesPath) {
                        FavoritesView()
                            .appRoutes()
                    }
                    .tabItem { Label("收藏", systemImage: "heart") }
                    .tag(2)
                }
                .tint(DS.accent)
                .onChange(of: model.homePathReset) { _ in
                    homePath = NavigationPath()
                }
            }
        }
        .pageBackground()
        .onAppear(perform: applyProbe)
    }

    /// CI 截图用：把栈直接推到指定页面。
    private func applyProbe() {
        guard let target = Probe.target else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            runProbe(target)
        }
    }

    private func runProbe(_ target: String) {
        switch target {
        case "library":
            model.tab = 1
        case "favorites":
            model.tab = 2
        case "result":
            model.tab = 0
            if let row = model.currentRow { homePath.append(Route.result(row)) }
        case "elements":
            model.tab = 0
            if let row = model.currentRow { homePath.append(Route.elements(row)) }
        case "candidates":
            model.tab = 0
            if let row = model.currentRow { homePath.append(Route.candidates(row)) }
        case "detail":
            model.tab = 1
            if let name = model.names.first(where: { $0.id == "J01" }) {
                libraryPath.append(Route.detail(name))
            }
        case "spans":
            model.tab = 1
            if let name = model.names.first(where: { $0.id == "J01" }) {
                libraryPath.append(Route.detail(name))
                libraryPath.append(Route.spans(name))
            }
        case "pick":
            model.tab = 1
            libraryPath.append(Route.elementPick("金"))
        case "search":
            model.tab = 1
            libraryPath.append(Route.search("清"))
        case "settings":
            model.tab = 0
            homePath.append(Route.settings)
        case "about":
            model.tab = 0
            homePath.append(Route.settings)
            homePath.append(Route.about)
        case "aiconfig":
            model.tab = 0
            homePath.append(Route.settings)
            homePath.append(Route.aiConfig)
        case "aiprompt":
            model.tab = 0
            homePath.append(Route.settings)
            homePath.append(Route.aiPrompt)
        case "aimodels":
            model.tab = 0
            homePath.append(Route.settings)
            homePath.append(Route.aiConfig)
        case "ailog", "airun":
            model.tab = 0
            let now = Date()
            model.aiTap = now
            model.aiRow = model.momentRow(at: now)
            model.showAIFlow = true
        case "aitime", "aitimefixed":
            model.tab = 0
            if Probe.target == "aitimefixed" {
                model.aiMomentKind = .fixed
                model.aiFixedDate = BaziCalc.stamp.date(from: "2027-03-01 10:00") ?? Date()
            } else {
                model.aiMomentKind = .now
            }
            model.showAITimeSheet = true
        case "bazi":
            BaziCalc.selfTest()
        case "aipanel":
            model.tab = 0
            model.aiSheet = Probe.mockAI
        case "aifav":
            model.tab = 2
            let mock = Probe.mockAI
            if !model.isAIFavorite(mock) { model.toggleAI(mock) }
        default:
            break
        }
    }
}

private struct LoadErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(DS.ink3)
            Text("数据没能载入")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(DS.ink)
            Text(message + "\n试试覆盖安装，不要先卸载（会丢收藏）。")
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 30)
        }
    }
}
