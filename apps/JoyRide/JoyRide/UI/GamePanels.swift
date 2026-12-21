import SwiftUI

/// 暂停面板：模糊背景 + 本次统计 + 四个操作。
struct PausePanel: View {
    let distance: String
    let crashes: Int
    let onResume: () -> Void
    let onRestart: () -> Void
    let onSettings: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: onResume)

            VStack(spacing: 16) {
                Text("歇会儿").font(.system(size: 22, weight: .bold)).foregroundColor(DS.text)
                Text("本次已开 \(distance) km · 碰撞 \(crashes) 次")
                    .font(.system(size: 13))
                    .foregroundColor(DS.textSecondary)

                VStack(spacing: 10) {
                    Button(action: onResume) { label("继续兜风", primary: true) }
                    Button(action: onRestart) { label("重新出发", primary: false) }
                    Button(action: onSettings) { label("设置", primary: false) }
                    Button(action: onExit) { label("退出", primary: false, danger: true) }
                }
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(DS.panel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(DS.line, lineWidth: 1)
            )
            .padding(.horizontal, 24)
        }
    }

    private func label(_ text: String, primary: Bool, danger: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(danger ? DS.danger : (primary ? Color(red: 0.13, green: 0.09, blue: 0.03) : DS.text))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                danger ? Color.clear :
                    (primary ? DS.accent : Color.white.opacity(0.06)),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(danger ? DS.danger.opacity(0.5) : Color.clear, lineWidth: 1)
            )
    }
}

/// 退出二次确认：默认焦点在「继续开一会儿」。
struct ExitConfirmPanel: View {
    let distance: String
    let onStay: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("要结束这次兜风吗？")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(DS.text)
                Text("本次 \(distance) km 会计入累计里程，最高里程已自动保存。")
                    .font(.system(size: 13))
                    .foregroundColor(DS.textSecondary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    Button(action: onExit) {
                        Text("结束并回标题")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(DS.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Button(action: onStay) {
                        Text("继续开一会儿")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color(red: 0.13, green: 0.09, blue: 0.03))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(DS.accent, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(DS.panel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(DS.line, lineWidth: 1))
            .padding(.horizontal, 24)
        }
    }
}

