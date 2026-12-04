import SwiftUI

/// 全屏看 3D：手机上竖着拿的时候，竖屏那点高度根本装不下一条 28 单位的流水线，
/// 与其让用户歪着头看一小条，不如给一个明确的全屏入口。
struct FullscreenScene<Content: View>: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color(red: 0.078, green: 0.106, blue: 0.149)
                .ignoresSafeArea()

            content
                .ignoresSafeArea()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DS.text2)
                    .padding(10)
                    .background(Circle().fill(DS.panel.opacity(0.85)))
            }
            .buttonStyle(.plain)
            .padding(16)

            VStack {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.text3)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(DS.panel.opacity(0.8))
                    )
                    .padding(.top, 12)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
        }
        .task {
            try? await Task.sleep(nanoseconds: 260_000_000)
            guard !Task.isCancelled else { return }
            Orientation.lock(to: .landscape)
        }
    }
}

/// 3D 页右上角那颗「全屏」按钮
struct FullscreenButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.text2)
                .padding(8)
                .background(Circle().fill(DS.panel.opacity(0.75)))
        }
        .buttonStyle(.plain)
    }
}
