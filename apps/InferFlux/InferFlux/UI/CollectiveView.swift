import SwiftUI

struct CollectiveView: View {
    @State private var fullscreen = false
    @StateObject private var model = CollectiveModel()

    private var frames: [CollectiveFrame] {
        CollectiveData.frames(model.op, n: model.n)
    }

    private var current: CollectiveFrame? {
        let list = frames
        guard model.step >= 0, model.step < list.count else { return list.first }
        return list[model.step]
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
        .navigationTitle(model.op.short)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            model.frameCount = frames.count
        }
        .task {
            // 等 push 转场结束再请求转向：转场进行中请求几何更新会被系统拒绝。
            try? await Task.sleep(nanoseconds: 420_000_000)
            guard !Task.isCancelled else { return }
            Orientation.lock(to: .landscape)
        }
        .onDisappear {
            Orientation.lock(to: .portrait)
        }
        .fullScreenCover(isPresented: $fullscreen) {
            FullscreenScene(title: "GPU 集合通信") {
                CollectiveCanvasView(model: model, mode: model.viewMode)
            }
        }
    }

    private var scene: some View {
        CollectiveCanvasView(model: model, mode: model.viewMode)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                stepBadge
                    .padding(12)
            }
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
                if Probe.hud {
                    SceneHUDBadge().padding(12)
                }
            }
    }

    private var stepBadge: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(min(model.step + 1, frames.count)) / \(frames.count)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(DS.text3)
            Text(current?.name ?? "")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DS.text)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DS.panel.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(DS.line, lineWidth: 1)
        )
    }

    // MARK: 竖屏底部

    // MARK: 横屏底条

    private var landscapeBar: some View {
        SceneBar(index: "\(min(model.step + 1, frames.count)) / \(frames.count)",
                 name: current?.name ?? "",
                 detail: current?.detail ?? "") {
            HStack(spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(CollectiveOp.allCases) { op in
                            SceneChip(title: op.short, active: op == model.op) {
                                model.op = op
                                model.step = 0
                                model.playing = false
                                model.frameCount = CollectiveData.frames(op, n: model.n).count
                            }
                        }
                        Divider().frame(height: 16)
                        ForEach([2, 4, 8], id: \.self) { n in
                            SceneChip(title: "\(n) 卡", active: model.n == n) {
                                model.n = n
                                model.step = 0
                                model.playing = false
                                model.frameCount = CollectiveData.frames(model.op, n: n).count
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }

                Spacer(minLength: 0)

                SceneNavControls(
                    playing: model.playing,
                    canPrev: model.step > 0,
                    canNext: model.step < frames.count - 1,
                    onPrev: { if model.step > 0 { model.step -= 1 } },
                    onPlay: {
                        if !model.playing && model.step >= frames.count - 1 { model.step = 0 }
                        model.playing.toggle()
                    },
                    onNext: { if model.step < frames.count - 1 { model.step += 1 } }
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
                .multilineTextAlignment(.leading)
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

    // MARK: 横屏侧栏

    private func sidePanel(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(current?.detail ?? "")
                        .font(.system(size: 12.5))
                        .foregroundStyle(DS.text2)
                        .lineSpacing(3.5)
                        .fixedSize(horizontal: false, vertical: true)

                    legend

                    Divider().overlay(DS.line)

                    opPicker
                    nPicker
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

    // MARK: 图例

    private var legend: some View {
        VStack(alignment: .leading, spacing: 8) {
            let items: [(Color, String)] = legendItems
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)],
                      alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(item.0)
                            .frame(width: 9, height: 9)
                        Text(item.1)
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.text2)
                            .lineLimit(1)
                    }
                }
            }
            Text("行 = 数据块，列 = GPU")
                .font(.system(size: 10))
                .foregroundStyle(DS.text3)
        }
    }

    private var legendItems: [(Color, String)] {
        var out: [(Color, String)] = []
        for g in 0..<model.n {
            out.append((Color(hex: Self.gpuColors[g % Self.gpuColors.count]), "GPU \(g)"))
        }
        if model.op.usesReduction {
            out.append((Color(hex: 0xe0a341), "部分求和"))
            out.append((Color(hex: 0x39c5cf), "完整求和"))
        }
        return out
    }

    private static let gpuColors: [UInt32] = [
        0x4ea1ff, 0xf0a44a, 0x57d977, 0xc678dd,
        0xe5484d, 0x39c5cf, 0xe0b341, 0xff8fab,
    ]

    // MARK: 操作

    private var opPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("操作")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DS.text3)
                .textCase(.uppercase)
                .tracking(0.6)
            VStack(spacing: 5) {
                ForEach(CollectiveOp.allCases) { op in
                    Button {
                        model.op = op
                        model.step = 0
                        model.playing = false
                        model.frameCount = CollectiveData.frames(op, n: model.n).count
                    } label: {
                        HStack {
                            Text(op.short)
                                .font(.system(size: 12.5, weight: op == model.op ? .semibold : .regular))
                                .foregroundStyle(op == model.op ? DS.text : DS.text2)
                            Spacer()
                            if op == model.op {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(DS.accent)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(op == model.op ? DS.panel3 : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var nPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("GPU 数")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DS.text3)
                .textCase(.uppercase)
                .tracking(0.6)
            HStack(spacing: 6) {
                ForEach([2, 4, 8], id: \.self) { n in
                    Button {
                        model.n = n
                        model.step = 0
                        model.playing = false
                        model.frameCount = CollectiveData.frames(model.op, n: n).count
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 12.5, weight: model.n == n ? .semibold : .regular))
                            .foregroundStyle(model.n == n ? DS.text : DS.text2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(model.n == n ? DS.panel3 : DS.panel2)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 播放控制

    private var controls: some View {
        HStack(spacing: 8) {
            navButton("chevron.left", enabled: model.step > 0) {
                if model.step > 0 { model.step -= 1 }
            }

            Button {
                if !model.playing && model.step >= frames.count - 1 {
                    model.step = 0
                }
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
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(DS.accent)
                )
            }
            .buttonStyle(PressableButtonStyle())

            navButton("chevron.right", enabled: model.step < frames.count - 1) {
                if model.step < frames.count - 1 { model.step += 1 }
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
