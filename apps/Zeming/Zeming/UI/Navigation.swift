import SwiftUI

/// 全 App 统一的导航目的地。用 value-based 跳转，返回栈才可控。
enum Route: Hashable {
    case result(BaziRow)
    case elements(BaziRow)
    case candidates(BaziRow)
    case detail(NameEntry)
    case spans(NameEntry)
    case elementPick(String)
    case search(String)
    case settings
    case about
    case aiConfig
    case aiPrompt
}

struct AppRoutesModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: Route.self) { route in
            switch route {
            case .result(let row):
                ResultView(row: row)
            case .elements(let row):
                ElementView(row: row)
            case .candidates(let row):
                CandidatesView(row: row)
            case .detail(let entry):
                NameDetailView(entry: entry)
            case .spans(let entry):
                NameSpansView(entry: entry)
            case .elementPick(let element):
                ElementPickView(initial: element)
            case .search(let query):
                SearchView(initialQuery: query)
            case .settings:
                SettingsView()
            case .about:
                AboutView()
            case .aiConfig:
                AIConfigView()
            case .aiPrompt:
                AIPromptView()
            }
        }
    }
}

extension View {
    func appRoutes() -> some View { modifier(AppRoutesModifier()) }
}
