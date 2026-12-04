import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var path: [String] = []

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()

            switch model.phase {
            case .launching:
                ProgressView().tint(DS.accent)
            case .ready:
                NavigationStack(path: $path) {
                    HomeView()
                        .navigationDestination(for: String.self) { id in
                            destination(id)
                        }
                }
                .tint(DS.accent)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await model.bootstrap()
            if let target = Probe.target {
                path = [target]
            }
        }
    }

    @ViewBuilder
    private func destination(_ id: String) -> some View {
        switch id {
        case "calc-input":
            CalculatorInputView()
        case "calc-output":
            CalculatorOutputView()
        case "collective":
            CollectiveView()
        case "attention":
            AttentionView()
        case "transformer":
            LifecycleView()
        case "structure":
            StructureView()
        default:
            if let f = Feature.all.first(where: { $0.id == id }) {
                ComingSoonView(feature: f)
            } else {
                Text("页面不存在").foregroundStyle(DS.text2)
            }
        }
    }
}

/// 尚未实现的页面：说清这张卡未来会做什么，不做假交互。
struct ComingSoonView: View {
    let feature: Feature

    var body: some View {
        ZStack {
            DS.bg.ignoresSafeArea()
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(hex: feature.tint).opacity(0.14))
                    Image(systemName: feature.symbol)
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(Color(hex: feature.tint))
                }
                .frame(width: 76, height: 76)

                Text(feature.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DS.text)

                Text("正在用原生重建，下一版上线。")
                    .font(.system(size: 13))
                    .foregroundStyle(DS.text2)

                Text(feature.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(DS.text3)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 32)
                    .padding(.top, 4)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
