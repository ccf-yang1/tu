import SwiftUI

struct LifecycleView: View {
    @State private var fullscreen = false
    @StateObject private var model = LifecycleModel()

    private var steps: [LifecycleStep] { model.steps }
    private var current: LifecycleStep? {
        guard model.step >= 0, model.step < steps.count else { return steps.first }
        return steps[model.step]
    }

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            Group {
                if landscape {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: 0) {
                            scene
                            Color.clear.frame(height: 84)
                        }
                        landscapeBar
                            .padding(.horizontal, 12)
                            .padding(.bottom, 8)
                    }
                } else {
                    VStack(spacing: 0) {
                        scene
                            .overlay(alignment: .topLeading) { stepBadge.padding(12) }
                            .layoutPriority(1)
                            .frame(minHeight: 240)
                        bottomPanel
                    }
                }
            }
            .background(DS.bg)
        }
        .navigationTitle("请求生命周期")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            try? await Task.sleep(nanoseconds: 420_000_000)
            guard !Task.isCancelled else { return }
            Orientation.lock(to: .landscape)
        }
        .onDisappear {
            Orientation.lock(to: .portrait)
        }
        .fullScreenCover(isPresented: $fullscreen) {
            FullscreenScene(title: "请求生命周期") {
                LifecycleCanvasView(model: model, mode: model.viewMode)
            }
        }
    }

    // MARK: 场景

    private var scene: some View {
        LifecycleCanvasView(model: model, mode: model.viewMode)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 8) {
                    ViewModeSwitch(mode: $model.viewMode, compact: true)
                    FullscreenButton { fullscreen = true }
                    Button {
                        model.resetToken += 1
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.text2)
                            .padding(8)
                            .background(Circle().fill(DS.panel.opacity(0.75)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
            }
            .overlay(alignment: .bottomLeading) {
                if Probe.hud { SceneHUDBadge().padding(12) }
            }
    }

    private var stepBadge: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(min(model.step + 1, steps.count)) / \(steps.count)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text3)
            Text(current?.name ?? "")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DS.panel.opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(DS.line, lineWidth: 1)
        )
    }

    // MARK: 说明面板

    // MARK: 横屏底条

    private var landscapeBar: some View {
        SceneBar(index: "\(min(model.step + 1, steps.count)) / \(steps.count)",
                 name: current?.name ?? "",
                 detail: current?.detail ?? "") {
            HStack(spacing: 14) {
                Text(model.viewMode == .planar2D
                     ? "拖动平移 · 双指缩放 · 双击复位"
                     : "拖动旋转 · 双指缩放 · 双击复位")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.text3)

                Spacer(minLength: 0)

                SceneNavControls(
                    playing: model.playing,
                    canPrev: model.step > 0,
                    canNext: model.step < steps.count - 1,
                    onPrev: { if model.step > 0 { model.step -= 1 } },
                    onPlay: {
                        if !model.playing && model.step >= steps.count - 1 { model.step = 0 }
                        model.playing.toggle()
                    },
                    onNext: { if model.step < steps.count - 1 { model.step += 1 } }
                )
            }
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            Text(current?.detail ?? "")
                .font(.system(size: 12))
                .foregroundStyle(DS.text2)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 12)

            legend
                .padding(.horizontal, 16)

            controls
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
        }
        .background(DS.panel)
        .overlay(alignment: .top) {
            Rectangle().fill(DS.line).frame(height: 0.7)
        }
    }

    private func sidePanel(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(current?.detail ?? "")
                        .font(.system(size: 12.5))
                        .foregroundStyle(DS.text2)
                        .lineSpacing(3.5)
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().overlay(DS.line)

                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("图例")
                        legendRow(0x4ea1ff, "token")
                        legendRow(0xc678dd, "Attention")
                        legendRow(0x57d977, "MoE / 专家")
                        legendRow(0x8f7fd8, "KV Cache")
                        legendRow(0x39c5cf, "层输出")
                        legendRow(0xe0b341, "请求 / DP")
                        legendRow(0xe5484d, "投机解码")
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        sectionLabel("怎么读")
                        Text("上面一层是 Prefill：一次把整段 prompt 并行算完。下面一层是 Decode：每次只走一个 token，却要读全部历史 KV。右侧紫塔就是随上下文增长的缓存。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.text3)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }

            controls
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(DS.panel)
                .overlay(alignment: .top) {
                    Rectangle().fill(DS.line).frame(height: 0.7)
                }
        }
        .frame(width: width)
        .background(DS.panel)
        .overlay(alignment: .leading) {
            Rectangle().fill(DS.line).frame(width: 0.7)
        }
    }

    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8)],
                  alignment: .leading, spacing: 6) {
            legendRow(0x4ea1ff, "token")
            legendRow(0xc678dd, "Attention")
            legendRow(0x57d977, "MoE")
            legendRow(0x8f7fd8, "KV")
            legendRow(0x39c5cf, "输出")
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(DS.text3)
            .textCase(.uppercase)
            .tracking(0.6)
    }

    private func legendRow(_ hex: UInt32, _ text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(Color(hex: hex))
                .frame(width: 9, height: 9)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(DS.text2)
                .lineLimit(1)
        }
    }

    // MARK: 控制

    private var controls: some View {
        HStack(spacing: 8) {
            navButton("chevron.left", enabled: model.step > 0) {
                if model.step > 0 { model.step -= 1 }
            }

            Button {
                if !model.playing && model.step >= steps.count - 1 { model.step = 0 }
                model.playing.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(model.playing ? "暂停" : "播放")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundStyle(DS.bg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DS.accent)
                )
            }
            .buttonStyle(PressableButtonStyle())

            navButton("chevron.right", enabled: model.step < steps.count - 1) {
                if model.step < steps.count - 1 { model.step += 1 }
            }
        }
    }

    private func navButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(enabled ? DS.text2 : DS.text3.opacity(0.5))
                .frame(width: 46, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DS.panel2)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
