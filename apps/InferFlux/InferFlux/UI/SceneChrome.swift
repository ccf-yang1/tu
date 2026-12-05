import SwiftUI

/// 横屏时的底条：3D 铺满整屏，操作与说明压在底部的半透明卡片上。
/// 分栏会把画面宽度切掉三分之一，超宽的流水线根本放不下。
struct SceneBar<Content: View>: View {
    let index: String
    let name: String
    let detail: String
    let content: Content

    init(index: String, name: String, detail: String, @ViewBuilder content: () -> Content) {
        self.index = index
        self.name = name
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(index)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DS.text3)
                Text(name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(DS.text)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.text2)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) { content }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DS.panel.opacity(0.94))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DS.line, lineWidth: 1)
        )
    }
}

/// 2D 平面 / 3D 透视切换：一段分段控件，当前模式高亮。可放右上角或底条。
struct ViewModeSwitch: View {
    @Binding var mode: FluxViewMode
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 2) {
            modeChip(compact ? "2D" : "2D 平面", icon: "square.grid.2x2",
                     active: mode == .planar2D) { mode = .planar2D }
            modeChip(compact ? "3D" : "3D 立体", icon: "cube",
                     active: mode == .perspective3D) { mode = .perspective3D }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DS.panel.opacity(0.85))
        )
    }

    private func modeChip(_ title: String, icon: String, active: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: {
            action()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: active ? .semibold : .regular))
            }
            .foregroundStyle(active ? DS.bg : DS.text2)
            .lineLimit(1)
            .padding(.horizontal, compact ? 7 : 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? DS.accent : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

/// 底条上的小胶囊按钮
struct SceneChip: View {
    let title: String
    var active: Bool = false
    var tint: Color = DS.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? tint : DS.text2)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? tint.opacity(0.14) : DS.panel2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(active ? tint.opacity(0.55) : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

/// 底条上的上一步 / 播放 / 下一步
struct SceneNavControls: View {
    let playing: Bool
    let canPrev: Bool
    let canNext: Bool
    let onPrev: () -> Void
    let onPlay: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            arrow("chevron.left", enabled: canPrev, action: onPrev)

            Button(action: onPlay) {
                HStack(spacing: 5) {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 9, weight: .bold))
                    Text(playing ? "暂停" : "播放")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(DS.bg)
                .frame(width: 72)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.accent)
                )
            }
            .buttonStyle(PressableButtonStyle())

            arrow("chevron.right", enabled: canNext, action: onNext)
        }
    }

    private func arrow(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(enabled ? DS.text2 : DS.text3.opacity(0.45))
                .frame(width: 34, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.panel2)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
