import SwiftUI
import WebKit

// MARK: - 页面清单

enum WebRoute: String, CaseIterable, Identifiable {
    case home
    case collective
    case attention
    case transformer
    case structure
    case pd
    case input
    case output

    var id: String { rawValue }

    var file: String {
        switch self {
        case .home: return "index.html"
        case .collective: return "collective-3d.html"
        case .attention: return "attention-3d.html"
        case .transformer: return "transformer-3d.html"
        case .structure: return "model-structure-3d.html"
        case .pd: return "pd-disagg.html"
        case .input: return "calc-input.html"
        case .output: return "calc-output.html"
        }
    }

    var title: String {
        switch self {
        case .home: return "首页"
        case .collective: return "集合通信"
        case .attention: return "Attention"
        case .transformer: return "Transformer"
        case .structure: return "模型结构"
        case .pd: return "PD 模拟"
        case .input: return "输入吞吐"
        case .output: return "输出吞吐"
        }
    }

    var short: String {
        switch self {
        case .home: return "首页"
        case .collective: return "集合通信"
        case .attention: return "Attention"
        case .transformer: return "生命周期"
        case .structure: return "模型结构"
        case .pd: return "PD 模拟"
        case .input: return "输入"
        case .output: return "输出"
        }
    }

    var url: URL {
        URL(string: "inferflux://local/\(file)")!
    }

    init?(probe: String?) {
        guard let probe else { return nil }
        switch probe {
        case "collective": self = .collective
        case "attention": self = .attention
        case "transformer": self = .transformer
        case "structure": self = .structure
        case "pd": self = .pd
        case "calc-input": self = .input
        case "calc-output": self = .output
        default: self = .home
        }
    }
}

// MARK: - 本地资源加载器

/// 用自定义 scheme 而不是 file://：ES module 在 file:// 下会被 WebKit 的
/// 同源策略拦截，inferflux:// 可以正常加载 three.js 模块，且完全离线。
final class LocalAssetSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        let decodedPath = url.path.removingPercentEncoding ?? url.path
        var relative = decodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if relative.isEmpty { relative = "index.html" }

        let base = Bundle.main.bundleURL.appendingPathComponent("Web", isDirectory: true)
        let file = base.appendingPathComponent(relative).standardizedFileURL
        guard file.path.hasPrefix(base.path),
              let data = try? Data(contentsOf: file) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        let mime = Self.mimeType(for: file.pathExtension)
        let response = HTTPURLResponse(url: url,
                                       statusCode: 200,
                                       httpVersion: "HTTP/1.1",
                                       headerFields: [
                                        "Content-Type": mime,
                                        "Content-Length": String(data.count),
                                        "Cache-Control": "no-store",
                                       ])!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html"
        case "js", "mjs": return "text/javascript"
        case "css": return "text/css"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        default: return "text/plain"
        }
    }
}

// MARK: - WebView

struct InferFluxWebView: UIViewRepresentable {
    @Binding var route: WebRoute
    @Binding var reloadToken: Int
    let schemeHandler: LocalAssetSchemeHandler

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(schemeHandler, forURLScheme: "inferflux")
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.055, green: 0.075, blue: 0.105, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.allowsBackForwardNavigationGestures = true
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.load(URLRequest(url: route.url))
        context.coordinator.loadedRoute = route
        return web
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.loadedRoute != route {
            webView.load(URLRequest(url: route.url))
            context.coordinator.loadedRoute = route
        } else if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            webView.reload()
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(route: $route)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var route: WebRoute
        var loadedRoute: WebRoute?
        var lastReloadToken = 0

        init(route: Binding<WebRoute>) {
            _route = route
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if url.scheme == "http" || url.scheme == "https" {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
                return
            }
            if url.scheme == "inferflux",
               let name = url.path.split(separator: "/").last,
               let hit = WebRoute.allCases.first(where: { $0.file == name }) {
                if navigationAction.navigationType != .other {
                    loadedRoute = hit
                    DispatchQueue.main.async { self.route = hit }
                }
            }
            decisionHandler(.allow)
        }
    }
}

// MARK: - 原生外壳

struct WebShellView: View {
    @State private var route = WebRoute(probe: Probe.target) ?? .home
    @State private var reloadToken = 0
    @State private var showAbout = false
    @State private var schemeHandler = LocalAssetSchemeHandler()

    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.075, blue: 0.105)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                InferFluxWebView(route: $route,
                                 reloadToken: $reloadToken,
                                 schemeHandler: schemeHandler)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                shortcutBar
            }
        }
        .sheet(isPresented: $showAbout) { aboutSheet }
        .preferredColorScheme(.dark)
    }

    private var shortcutBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(WebRoute.allCases) { item in
                    Button {
                        route = item
                    } label: {
                        Text(item.short)
                            .font(.system(size: 11.5, weight: item == route ? .semibold : .regular))
                            .foregroundStyle(item == route ? Color.white : Color(white: 0.68))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(item == route ? Color.blue.opacity(0.85) : Color.white.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Divider().frame(height: 18)

                Button {
                    reloadToken += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(white: 0.72))
                        .frame(width: 30, height: 28)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    showAbout = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(white: 0.72))
                        .frame(width: 30, height: 28)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .frame(height: 46)
        .background(Color(red: 0.075, green: 0.095, blue: 0.13))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.5)
        }
    }

    private var aboutSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("关于 InferFlux")
                        .font(.title2.weight(.semibold))

                    Text("本 App 内嵌 Abatom 的 InferFlux 原网页，完整保留原始可视化、计算逻辑与交互，并增加本地快捷导航。")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("许可与署名")
                            .font(.headline)
                        Text("InferFlux visualizations, design, animations and source © 2026 Abatom. Licensed under Creative Commons Attribution-NonCommercial 4.0 International (CC BY-NC 4.0).")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Link("GitHub: Abatom/inferflux", destination: URL(string: "https://github.com/Abatom/inferflux")!)
                            .font(.system(size: 13))
                        Link("CC BY-NC 4.0 许可全文", destination: URL(string: "https://creativecommons.org/licenses/by-nc/4.0/legalcode")!)
                            .font(.system(size: 13))
                    }
                    .padding()
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))

                    Text("本项目仅供个人学习和非商业使用。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("关于")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { showAbout = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
